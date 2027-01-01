from __future__ import annotations

import json
import re
import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import HTMLResponse, Response, StreamingResponse
from pydantic import BaseModel, Field

from ..app_launcher import resolve_device_action
from ..arabic_fluency import polish_msa_reply
from ..arabic_pdf import render_structured_pdf_bytes
from ..auth import current_user
from ..config import settings
from ..database import connect
from ..emotions import evaluate_user_sentiment
from ..feedback_card import load_feedback_card_png, verify_card_token
from ..feedback_notifier import (
    deliver_feedback_notifications,
    load_brand_logo_bytes,
    resolve_feedback_kind,
)
from ..ollama import generate_chat, requests_web_search, stream_chat
from ..personas import resolve_persona_instructions
from ..telemetry import maybe_send_admin_alert, record_usage
from ..web_search import search_duckduckgo
from .features import format_memory_prompt

router = APIRouter(tags=["chat"])


class ChatHistoryMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=10_000)


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=10_000)
    history: list[ChatHistoryMessage] = Field(default_factory=list, max_length=30)
    translationLanguage: str | None = Field(default=None, max_length=50)
    characterId: str | None = Field(default=None, max_length=60)
    characterName: str | None = Field(default=None, max_length=80)
    characterPrompt: str | None = Field(default=None, max_length=1500)
    affectionScore: int = Field(default=70, ge=0, le=100)
    mode: Literal["fast", "deep"] = "fast"


class CreateChatRequest(BaseModel):
    title: str = Field(default="New chat", min_length=1, max_length=200)


class UpdateChatRequest(BaseModel):
    title: str | None = Field(default=None, min_length=1, max_length=200)
    pinned: bool | None = None


class ExportPdfSection(BaseModel):
    heading: str = Field(default="", max_length=300)
    expression: str = Field(default="", max_length=1500)
    body: str = Field(default="", max_length=12_000)


class ExportPdfRequest(BaseModel):
    title: str = Field(default="مذكرة توبي", min_length=1, max_length=200)
    subtitle: str = Field(default="", max_length=400)
    filename: str = Field(default="tobi_notes", max_length=80)
    sections: list[ExportPdfSection] = Field(default_factory=list, max_length=120)
    body_fallback: str = Field(default="", max_length=50_000)


class UserFeedbackRequest(BaseModel):
    comment: str = Field(default="", max_length=2000)
    rating: int | None = Field(default=None, ge=1, le=5)
    category: Literal["feedback", "rating", "complaint"] | None = None
    card_image_b64: str | None = Field(default=None, max_length=3_000_000)


def _utcnow() -> str:
    return datetime.now(timezone.utc).isoformat()


def _utcnow_after(timestamp: str) -> str:
    minimum = datetime.fromisoformat(timestamp) + timedelta(microseconds=1)
    return max(datetime.now(timezone.utc), minimum).isoformat()


def _chat_response(row: Any) -> dict[str, Any]:
    try:
        pinned_val = bool(row["pinned"])
    except (KeyError, IndexError):
        pinned_val = False
    return {
        "id": row["id"],
        "title": row["title"],
        "pinned": pinned_val,
        "created_at": row["created_at"],
        "updated_at": row["updated_at"],
    }


def _maybe_device_action_reply(
    message: str, affection_score: int
) -> dict[str, Any] | None:
    intent = resolve_device_action(message)
    if intent is None:
        return None
    kind = intent.get("type")
    if kind == "set_alarm":
        reply = f"بكل سرور! تم إعداد وضبط {intent['label']} الآن."
    elif kind == "set_timer":
        reply = f"تم ذلك بنجاح! شغّلت لك {intent['label']}."
    elif kind == "device_control":
        reply = f"حاضر! أنفّذ لك الآن: {intent['label']}."
    elif intent.get("id") == "whatsapp_chat":
        cname = intent.get("contact_name") or intent.get("target") or "جهة الاتصال"
        reply = (
            f"بكل سرور! أفتح لك واتساب الآن للتواصل مع «{cname}»."
            if intent.get("phone")
            else f"بكل سرور! أفتح لك واتساب الآن لاختيار «{cname}» وإرسال رسالتك."
        )
    else:
        reply = f"بكل سرور! تم تجهيز فتح {intent['label']} مباشرة."
    return {
        "translation": reply,
        "emotion": "helpful",
        "action": intent,
        "affectionScore": affection_score,
        "sentiment": "helpful",
    }


def _apply_emotional_post_processing(
    answer: dict[str, Any], emotional: Any
) -> dict[str, Any]:
    out = dict(answer)
    if emotional.emotion_override is not None:
        out["emotion"] = emotional.emotion_override
    out["affectionScore"] = emotional.affection_score
    out["sentiment"] = emotional.sentiment
    return out


async def _run_chat_generation(
    request: ChatRequest,
    history: list[dict[str, str]],
    *,
    user_id: str | None = None,
) -> dict[str, Any]:
    emotional = evaluate_user_sentiment(
        request.message, current_affection=request.affectionScore
    )
    direct_action = _maybe_device_action_reply(
        request.message, emotional.affection_score
    )
    if direct_action is not None:
        return direct_action
    context = (
        await search_duckduckgo(request.message)
        if requests_web_search(request.message)
        else ""
    )
    persona = resolve_persona_instructions(
        request.characterId, request.characterName, request.characterPrompt
    )
    mem_block = format_memory_prompt(user_id)
    mode_block = (
        "Response mode: DEEP REASONING. Think carefully through edge cases, present structured reasoning steps, verify conclusions, and give thorough actionable detail."
        if request.mode == "deep"
        else ""
    )
    extras = [p for p in [persona, emotional.prompt_guidance, mem_block, mode_block] if p]
    if extras:
        combined_persona = "\n\n".join(extras)
        raw = await generate_chat(
            request.message,
            history,
            request.translationLanguage,
            context,
            persona_instructions=combined_persona,
        )
    else:
        raw = await generate_chat(
            request.message, history, request.translationLanguage, context
        )
    record_usage(
        user_id=user_id,
        requests=1,
        tokens_est=max(20, (len(request.message) + len(str(raw.get("translation", "")))) // 3),
    )
    return _apply_emotional_post_processing(raw, emotional)


def _sse_event(event: str, payload: dict[str, Any]) -> str:
    return f"event: {event}\ndata: {json.dumps(payload, ensure_ascii=False)}\n\n"


async def _stream_chat_events(
    request: ChatRequest,
    history: list[dict[str, str]],
    *,
    chat_id: str | None = None,
    user_id: str | None = None,
):
    emotional = evaluate_user_sentiment(
        request.message, current_affection=request.affectionScore
    )
    yield _sse_event(
        "start",
        {
            "chat_id": chat_id,
            "affectionScore": emotional.affection_score,
            "sentiment": emotional.sentiment,
        },
    )

    direct_action = _maybe_device_action_reply(
        request.message, emotional.affection_score
    )
    if direct_action is not None:
        text = str(direct_action["translation"])
        for word in text.split(" "):
            yield _sse_event("delta", {"token": f"{word} "})
        final_payload = dict(direct_action)
        if chat_id is not None:
            final_payload["chat_id"] = chat_id
        if chat_id is not None and user_id is not None:
            ts = _utcnow()
            with connect() as connection:
                connection.execute(
                    "INSERT INTO messages(id, chat_id, user_id, role, content, created_at) "
                    "VALUES (?, ?, ?, 'user', ?, ?)",
                    (str(uuid.uuid4()), chat_id, user_id, request.message, ts),
                )
                connection.execute(
                    "INSERT INTO messages(id, chat_id, user_id, role, content, emotion, created_at) "
                    "VALUES (?, ?, ?, 'assistant', ?, ?, ?)",
                    (
                        str(uuid.uuid4()),
                        chat_id,
                        user_id,
                        text,
                        final_payload["emotion"],
                        _utcnow_after(ts),
                    ),
                )
                connection.execute(
                    "UPDATE chats SET updated_at = ?, title = CASE WHEN title = 'New chat' "
                    "THEN ? ELSE title END WHERE id = ? AND user_id = ?",
                    (_utcnow(), request.message[:80], chat_id, user_id),
                )
        yield _sse_event("done", final_payload)
        return

    try:
        context = (
            await search_duckduckgo(request.message)
            if requests_web_search(request.message)
            else ""
        )
        persona = resolve_persona_instructions(
            request.characterId, request.characterName, request.characterPrompt
        )
        mem_block = format_memory_prompt(user_id)
        mode_block = (
            "Response mode: DEEP REASONING. Think carefully through edge cases, present structured reasoning steps, verify conclusions, and give thorough actionable detail."
            if request.mode == "deep"
            else ""
        )
        stream_parts = [
            p
            for p in [
                persona,
                (
                    emotional.prompt_guidance
                    if emotional.prompt_guidance
                    else None
                ),
                mem_block,
                mode_block,
            ]
            if p
        ]
        combined_persona = "\n\n".join(stream_parts) if stream_parts else None
        if request.mode == "deep":
            yield _sse_event("thinking", {"step": "تحليل معمّق للسؤال وتفكيك الخطوات..."})

        chunks: list[str] = []
        async for token in stream_chat(
            request.message,
            history,
            request.translationLanguage,
            context,
            persona_instructions=combined_persona,
            mode=request.mode,
        ):
            chunks.append(token)
            yield _sse_event("delta", {"token": token})

        full_text = polish_msa_reply(
            "".join(chunks).strip(), request.translationLanguage
        )
        if not full_text:
            raise HTTPException(status_code=502, detail="Empty streaming response from AI.")
        record_usage(
            user_id=user_id,
            requests=1,
            tokens_est=max(20, (len(request.message) + len(full_text)) // 3),
        )
        emotion = emotional.emotion_override or emotional.sentiment or "helpful"
        final_payload: dict[str, Any] = {
            "translation": full_text,
            "emotion": emotion,
            "affectionScore": emotional.affection_score,
            "sentiment": emotional.sentiment,
        }
        if chat_id is not None:
            final_payload["chat_id"] = chat_id
        if chat_id is not None and user_id is not None:
            ts = _utcnow()
            with connect() as connection:
                connection.execute(
                    "INSERT INTO messages(id, chat_id, user_id, role, content, created_at) "
                    "VALUES (?, ?, ?, 'user', ?, ?)",
                    (str(uuid.uuid4()), chat_id, user_id, request.message, ts),
                )
                connection.execute(
                    "INSERT INTO messages(id, chat_id, user_id, role, content, emotion, created_at) "
                    "VALUES (?, ?, ?, 'assistant', ?, ?, ?)",
                    (
                        str(uuid.uuid4()),
                        chat_id,
                        user_id,
                        full_text,
                        emotion,
                        _utcnow_after(ts),
                    ),
                )
                connection.execute(
                    "UPDATE chats SET updated_at = ?, title = CASE WHEN title = 'New chat' "
                    "THEN ? ELSE title END WHERE id = ? AND user_id = ?",
                    (_utcnow(), request.message[:80], chat_id, user_id),
                )
        yield _sse_event("done", final_payload)
    except HTTPException as exc:
        detail = exc.detail
        message = (
            detail.get("message")
            if isinstance(detail, dict)
            else str(detail)
        )
        yield _sse_event("error", {"status": exc.status_code, "message": message})
    except Exception as exc:
        yield _sse_event("error", {"status": 502, "message": f"Streaming error: {exc}"})


@router.post("/chat")
async def chat(
    request: ChatRequest, user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    history = [entry.model_dump() for entry in request.history]
    return await _run_chat_generation(request, history, user_id=str(user.get("id") or ""))


@router.post("/chat/stream")
async def chat_stream(
    request: ChatRequest, user: dict[str, Any] = Depends(current_user)
) -> StreamingResponse:
    history = [entry.model_dump() for entry in request.history]
    return StreamingResponse(
        _stream_chat_events(request, history, user_id=str(user.get("id") or "")),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.get("/chats")
def list_chats(
    user: dict[str, Any] = Depends(current_user),
    q: str | None = Query(default=None, max_length=120),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    search = (q or "").strip().lower()
    with connect() as connection:
        if search:
            pattern = f"%{search}%"
            rows = connection.execute(
                """
                SELECT * FROM chats
                WHERE user_id = ?
                  AND (
                    LOWER(title) LIKE ?
                    OR EXISTS (
                        SELECT 1 FROM messages m
                        WHERE m.chat_id = chats.id
                          AND m.user_id = chats.user_id
                          AND LOWER(m.content) LIKE ?
                    )
                  )
                ORDER BY pinned DESC, updated_at DESC, id DESC LIMIT ? OFFSET ?
                """,
                (user["id"], pattern, pattern, limit, offset),
            ).fetchall()
        else:
            rows = connection.execute(
                """
                SELECT * FROM chats WHERE user_id = ?
                ORDER BY pinned DESC, updated_at DESC, id DESC LIMIT ? OFFSET ?
                """,
                (user["id"], limit, offset),
            ).fetchall()
    return {"chats": [_chat_response(row) for row in rows], "limit": limit, "offset": offset}


@router.post("/chats", status_code=201)
def create_chat(
    request: CreateChatRequest, user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    chat_id, timestamp = str(uuid.uuid4()), _utcnow()
    clean_title = request.title.strip()
    with connect() as connection:
        connection.execute(
            "INSERT INTO chats(id, user_id, title, pinned, created_at, updated_at) VALUES (?, ?, ?, 0, ?, ?)",
            (chat_id, user["id"], clean_title, timestamp, timestamp),
        )
    return {
        "chat": {
            "id": chat_id,
            "title": clean_title,
            "pinned": False,
            "created_at": timestamp,
            "updated_at": timestamp,
        }
    }


@router.patch("/chats/{chat_id}")
def update_chat(
    chat_id: str,
    request: UpdateChatRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Chat not found")
        next_title = (
            request.title.strip()
            if request.title is not None and request.title.strip()
            else row["title"]
        )
        try:
            current_pinned = bool(row["pinned"])
        except (KeyError, IndexError):
            current_pinned = False
        next_pinned = (
            int(request.pinned) if request.pinned is not None else int(current_pinned)
        )
        updated_at = _utcnow()
        connection.execute(
            "UPDATE chats SET title = ?, pinned = ?, updated_at = ? WHERE id = ? AND user_id = ?",
            (next_title, next_pinned, updated_at, chat_id, user["id"]),
        )
        updated_row = connection.execute(
            "SELECT * FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
    return {"chat": _chat_response(updated_row)}


@router.delete("/chats/{chat_id}")
def delete_chat(
    chat_id: str, user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT id FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Chat not found")
        connection.execute(
            "DELETE FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        )
    return {"deleted": True, "id": chat_id}


@router.post("/chats/{chat_id}/messages/stream")
async def send_message_stream(
    chat_id: str, request: ChatRequest, user: dict[str, Any] = Depends(current_user)
) -> StreamingResponse:
    with connect() as connection:
        chat_row = connection.execute(
            "SELECT * FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
        if chat_row is None:
            raise HTTPException(status_code=404, detail="Chat not found")
        previous = connection.execute(
            "SELECT role, content FROM messages WHERE chat_id = ? AND user_id = ? "
            "ORDER BY created_at DESC LIMIT 30",
            (chat_id, user["id"]),
        ).fetchall()
    history = [{"role": row["role"], "content": row["content"]} for row in reversed(previous)]
    return StreamingResponse(
        _stream_chat_events(request, history, chat_id=chat_id, user_id=user["id"]),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.post("/export/pdf")
def export_structured_pdf(
    request: ExportPdfRequest, _user: dict[str, Any] = Depends(current_user)
) -> Response:
    pdf_bytes = render_structured_pdf_bytes(
        title=request.title,
        subtitle=request.subtitle,
        sections=[section.model_dump() for section in request.sections],
        body_fallback=request.body_fallback,
    )
    safe_stem = re.sub(r"[^A-Za-z0-9_-]+", "_", request.filename).strip("_") or "tobi_notes"
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="{safe_stem}.pdf"',
        },
    )


@router.get("/chats/{chat_id}/messages")
def list_messages(
    chat_id: str, user: dict[str, Any] = Depends(current_user),
    limit: int = Query(default=100, ge=1, le=500),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    with connect() as connection:
        chat_row = connection.execute(
            "SELECT id FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
        if chat_row is None:
            raise HTTPException(status_code=404, detail="Chat not found")
        rows = connection.execute(
            """
            SELECT id, role, content, emotion, created_at FROM messages
            WHERE chat_id = ? AND user_id = ?
            ORDER BY created_at, id LIMIT ? OFFSET ?
            """,
            (chat_id, user["id"], limit, offset),
        ).fetchall()
    return {"messages": [dict(row) for row in rows]}


@router.post("/chats/{chat_id}/messages", status_code=201)
async def send_message(
    chat_id: str, request: ChatRequest, user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    timestamp = _utcnow()
    with connect() as connection:
        chat_row = connection.execute(
            "SELECT * FROM chats WHERE id = ? AND user_id = ?", (chat_id, user["id"])
        ).fetchone()
        if chat_row is None:
            raise HTTPException(status_code=404, detail="Chat not found")
        previous = connection.execute(
            "SELECT role, content FROM messages WHERE chat_id = ? AND user_id = ? "
            "ORDER BY created_at DESC LIMIT 30",
            (chat_id, user["id"]),
        ).fetchall()
    history = [{"role": row["role"], "content": row["content"]} for row in reversed(previous)]
    answer = await _run_chat_generation(request, history, user_id=str(user.get("id") or ""))
    with connect() as connection:
        connection.execute(
            "INSERT INTO messages(id, chat_id, user_id, role, content, created_at) "
            "VALUES (?, ?, ?, 'user', ?, ?)",
            (str(uuid.uuid4()), chat_id, user["id"], request.message, timestamp),
        )
        connection.execute(
            "INSERT INTO messages(id, chat_id, user_id, role, content, emotion, created_at) "
            "VALUES (?, ?, ?, 'assistant', ?, ?, ?)",
            (
                str(uuid.uuid4()), chat_id, user["id"], answer["translation"],
                answer["emotion"], _utcnow_after(timestamp),
            ),
        )
        connection.execute(
            "UPDATE chats SET updated_at = ?, title = CASE WHEN title = 'New chat' "
            "THEN ? ELSE title END WHERE id = ? AND user_id = ?",
            (_utcnow(), request.message[:80], chat_id, user["id"]),
        )
    return answer


@router.get("/brand/logo")
def get_brand_logo() -> Response:
    logo_bytes = load_brand_logo_bytes()
    if logo_bytes is None:
        raise HTTPException(status_code=404, detail="Brand logo not found")
    return Response(content=logo_bytes, media_type="image/png")


@router.get("/brand/share", response_class=HTMLResponse)
def get_brand_share_preview(http_request: Request) -> HTMLResponse:
    base = str(http_request.base_url).rstrip("/")
    logo_url = f"{base}/brand/logo"
    return HTMLResponse(
        f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta property="og:title" content="تطبيق توبي الرسمي • TOBI AI" />
  <meta property="og:description" content="خطاب رسمي للشكوى والتقييم من تطبيق توبي" />
  <meta property="og:image" content="{logo_url}" />
  <meta property="og:image:type" content="image/png" />
  <title>تطبيق توبي الرسمي • TOBI AI</title>
</head>
<body style="background:#042B3E;color:#fff;font-family:sans-serif;text-align:center;padding:36px;">
  <img src="{logo_url}" alt="Tobi Logo" style="width:120px;height:120px;border-radius:24px;" />
  <h1>تطبيق توبي الرسمي • TOBI AI</h1>
</body>
</html>"""
    )


def _public_base_from_request(http_request: Request) -> str | None:
    if settings.public_base_url:
        return settings.public_base_url
    host = (http_request.url.hostname or "").lower()
    if (
        http_request.url.scheme == "https"
        and host
        and host not in {"localhost", "127.0.0.1"}
    ):
        return str(http_request.base_url).rstrip("/")
    return None


def _public_logo_from_request(http_request: Request) -> str | None:
    if settings.public_logo_url:
        return settings.public_logo_url
    base = _public_base_from_request(http_request)
    return f"{base}/brand/logo" if base else None


@router.get("/feedback/card/{feedback_id}.png")
def get_signed_feedback_card(
    feedback_id: str,
    sig: str = Query(min_length=8, max_length=64),
) -> Response:
    if not verify_card_token(settings.data_dir, feedback_id, sig):
        raise HTTPException(status_code=403, detail="Invalid feedback card signature")
    card_bytes = load_feedback_card_png(settings.data_dir, feedback_id)
    if card_bytes is None:
        raise HTTPException(status_code=404, detail="Feedback card not found")
    return Response(content=card_bytes, media_type="image/png")


@router.get("/feedback/share/{feedback_id}", response_class=HTMLResponse)
def get_signed_feedback_share_page(
    feedback_id: str,
    http_request: Request,
    sig: str = Query(min_length=8, max_length=64),
) -> HTMLResponse:
    if not verify_card_token(settings.data_dir, feedback_id, sig):
        raise HTTPException(status_code=403, detail="Invalid feedback share signature")
    card_bytes = load_feedback_card_png(settings.data_dir, feedback_id)
    if card_bytes is None:
        raise HTTPException(status_code=404, detail="Feedback card not found")
    base = str(http_request.base_url).rstrip("/")
    card_url = f"{base}/feedback/card/{feedback_id}.png?sig={sig}"
    return HTMLResponse(
        f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta property="og:title" content="خطاب رسمي • تطبيق توبي (TOBI AI)" />
  <meta property="og:description" content="الشكوى والتقييم الرسمي بشعار تطبيق توبي" />
  <meta property="og:image" content="{card_url}" />
  <meta property="og:image:type" content="image/png" />
  <meta property="og:image:width" content="900" />
  <title>خطاب رسمي • تطبيق توبي</title>
</head>
<body style="margin:0;padding:24px;background:#070E1A;text-align:center;font-family:sans-serif;color:#fff;">
  <img src="{card_url}" alt="الخطاب الرسمي وشعار توبي" style="max-width:720px;width:100%;border-radius:18px;box-shadow:0 16px 40px rgba(0,0,0,0.45);" />
</body>
</html>"""
    )


@router.post("/feedback", status_code=201)
async def create_feedback(
    request: UserFeedbackRequest,
    http_request: Request,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    cleaned = request.comment.strip()
    if not cleaned and request.rating is None:
        raise HTTPException(
            status_code=422, detail="Feedback comment or rating must not be empty"
        )
    if not cleaned and request.rating is not None:
        cleaned = f"تقييم التطبيق بـ {request.rating} من 5 نجمات"
    resolved_kind = resolve_feedback_kind(
        comment=cleaned,
        rating=request.rating,
        category=request.category,
    )
    feedback_id = str(uuid.uuid4())
    timestamp = _utcnow()
    with connect() as connection:
        connection.execute(
            "INSERT INTO user_feedback(id, user_id, comment, rating, category, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?)",
            (feedback_id, user["id"], cleaned, request.rating, resolved_kind, timestamp),
        )
    delivery = await deliver_feedback_notifications(
        config=settings,
        comment=cleaned,
        user=user,
        created_at=timestamp,
        feedback_id=feedback_id,
        rating=request.rating,
        category=resolved_kind,
        card_image_b64=request.card_image_b64,
        public_base_url=_public_base_from_request(http_request),
        public_logo_url=_public_logo_from_request(http_request),
    )
    if resolved_kind == "complaint" or (request.rating is not None and request.rating <= 2):
        try:
            await maybe_send_admin_alert(
                alert_key=f"fb:{resolved_kind}",
                subject=f"New {resolved_kind} ({request.rating or '-'}★)",
                body=f"User: {user.get('display_name') or user.get('email') or 'Guest'}\nRating: {request.rating}\nComment: {cleaned}",
            )
        except Exception:
            pass
    return {
        "feedback": {
            "id": feedback_id,
            "comment": cleaned,
            "rating": request.rating,
            "category": resolved_kind,
            "created_at": timestamp,
        },
        "delivery": delivery,
    }


@router.get("/feedback")
def list_feedback(
    user: dict[str, Any] = Depends(current_user),
    limit: int = Query(default=20, ge=1, le=100),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            "SELECT id, comment, rating, category, created_at FROM user_feedback "
            "WHERE user_id = ? ORDER BY created_at DESC LIMIT ?",
            (user["id"], limit),
        ).fetchall()
    return {"feedback": [dict(row) for row in rows]}
