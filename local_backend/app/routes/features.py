from __future__ import annotations

import asyncio
import html
import json
import secrets
import shutil
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Literal

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, Request, UploadFile
from fastapi.responses import HTMLResponse, Response, StreamingResponse
from pydantic import BaseModel, Field

from .. import config as app_config
from .. import rag_store
from ..arabic_fluency import polish_msa_reply
from ..auth import current_user
from ..database import connect
from ..ollama import _structured_llm_json, generate_chat, requests_web_search, stream_chat
from ..qr_svg import encode_qr_matrix, render_qr_png, render_qr_svg
from ..shared_room_html import render_shared_room_html
from ..telemetry import record_usage
from ..web_search import search_duckduckgo

router = APIRouter(tags=["features"])

_MAX_CHUNK_UPLOAD_BYTES = 100 * 1024 * 1024


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _utcnow_iso() -> str:
    return _utcnow().isoformat()


def _row_val(row: Any, key: str, default: Any = None) -> Any:
    try:
        v = row[key]
        return default if v is None else v
    except (KeyError, IndexError):
        return default


# =====================================================================
# 1. SMART LONG-TERM MEMORY (#1)
# =====================================================================
class MemoryCreateRequest(BaseModel):
    content: str = Field(min_length=2, max_length=600)
    category: Literal["profile", "study", "preference", "project", "general"] = "general"
    pinned: bool = False


class MemoryUpdateRequest(BaseModel):
    content: str | None = Field(default=None, min_length=2, max_length=600)
    category: Literal["profile", "study", "preference", "project", "general"] | None = None
    pinned: bool | None = None


def format_memory_prompt(user_id: str | None, limit: int = 12) -> str:
    if not user_id:
        return ""
    try:
        with connect() as connection:
            rows = connection.execute(
                """
                SELECT content, category FROM user_memories
                WHERE user_id = ?
                ORDER BY pinned DESC, updated_at DESC
                LIMIT ?
                """,
                (user_id, limit),
            ).fetchall()
    except Exception:
        return ""
    if not rows:
        return ""
    lines = [f"- ({_row_val(r, 'category', 'general')}) {_row_val(r, 'content', '')}" for r in rows]
    return (
        "Long-term user memory (apply naturally when relevant; never recite awkwardly):\n"
        + "\n".join(lines)
    )


@router.get("/memory")
def list_memories(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT id, content, category, pinned, created_at, updated_at
            FROM user_memories
            WHERE user_id = ?
            ORDER BY pinned DESC, updated_at DESC
            """,
            (user["id"],),
        ).fetchall()
    return {
        "memories": [
            {
                "id": str(r["id"]),
                "content": str(r["content"]),
                "category": str(_row_val(r, "category", "general")),
                "pinned": bool(_row_val(r, "pinned", 0)),
                "created_at": str(_row_val(r, "created_at", "")),
                "updated_at": str(_row_val(r, "updated_at", "")),
            }
            for r in rows
        ]
    }


@router.post("/memory", status_code=201)
def create_memory(
    payload: MemoryCreateRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    mid = str(uuid.uuid4())
    ts = _utcnow_iso()
    cleaned = payload.content.strip()
    with connect() as connection:
        connection.execute(
            """
            INSERT INTO user_memories(id, user_id, content, category, pinned, created_at, updated_at)
            VALUES (?, ?, ?, ?, ?, ?, ?)
            """,
            (mid, user["id"], cleaned, payload.category, 1 if payload.pinned else 0, ts, ts),
        )
    return {
        "memory": {
            "id": mid,
            "content": cleaned,
            "category": payload.category,
            "pinned": payload.pinned,
            "created_at": ts,
            "updated_at": ts,
        }
    }


@router.patch("/memory/{memory_id}")
def update_memory(
    memory_id: str,
    payload: MemoryUpdateRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT * FROM user_memories WHERE id = ? AND user_id = ?",
            (memory_id, user["id"]),
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="Memory not found")
        next_content = payload.content.strip() if payload.content is not None else str(existing["content"])
        next_cat = payload.category or str(_row_val(existing, "category", "general"))
        next_pinned = (1 if payload.pinned else 0) if payload.pinned is not None else int(_row_val(existing, "pinned", 0))
        ts = _utcnow_iso()
        connection.execute(
            "UPDATE user_memories SET content = ?, category = ?, pinned = ?, updated_at = ? WHERE id = ? AND user_id = ?",
            (next_content, next_cat, next_pinned, ts, memory_id, user["id"]),
        )
    return {
        "memory": {
            "id": memory_id,
            "content": next_content,
            "category": next_cat,
            "pinned": bool(next_pinned),
            "updated_at": ts,
        }
    }


@router.delete("/memory/{memory_id}")
def delete_memory(
    memory_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute(
            "DELETE FROM user_memories WHERE id = ? AND user_id = ?",
            (memory_id, user["id"]),
        )
    if int(getattr(cur, "rowcount", 0) or 0) == 0:
        raise HTTPException(status_code=404, detail="Memory not found")
    return {"deleted": True, "id": memory_id}


# =====================================================================
# 2. STUDY STATS (STREAK & XP) (#6) + MISTAKE VAULT (#8)
# =====================================================================
class StudyActivityRequest(BaseModel):
    xp_gain: int = Field(default=10, ge=0, le=500)
    cards_reviewed: int = Field(default=0, ge=0, le=100)
    quizzes_taken: int = Field(default=0, ge=0, le=10)


class MistakeCreateRequest(BaseModel):
    subject: str = Field(default="general", max_length=120)
    skill_tag: str = Field(default="", max_length=120)
    question_text: str = Field(min_length=2, max_length=1500)
    options: list[str] = Field(default_factory=list, max_length=6)
    correct_index: int = Field(default=0, ge=0, le=5)
    selected_index: int = Field(default=-1, ge=-1, le=5)
    explanation_text: str = Field(default="", max_length=1500)


class MistakePatchRequest(BaseModel):
    resolved: bool


def record_study_progress(
    user_id: str, *, xp_gain: int = 10, cards_reviewed: int = 0, quizzes_taken: int = 0
) -> dict[str, Any]:
    today = _utcnow().strftime("%Y-%m-%d")
    yesterday = (_utcnow() - timedelta(days=1)).strftime("%Y-%m-%d")
    ts = _utcnow_iso()
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM study_stats WHERE user_id = ?", (user_id,)
        ).fetchone()
        if row is None:
            streak = 1
            xp = xp_gain
            longest = 1
            cards = cards_reviewed
            quizzes = quizzes_taken
            connection.execute(
                """
                INSERT INTO study_stats(user_id, xp, streak_days, longest_streak, last_study_date, cards_reviewed, quizzes_taken, updated_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                """,
                (user_id, xp, streak, longest, today, cards, quizzes, ts),
            )
        else:
            last_date = str(_row_val(row, "last_study_date", ""))
            streak = int(_row_val(row, "streak_days", 0) or 0)
            if last_date == today:
                streak = max(1, streak)
            elif last_date == yesterday:
                streak += 1
            else:
                streak = 1
            longest = max(int(_row_val(row, "longest_streak", 0) or 0), streak)
            xp = int(_row_val(row, "xp", 0) or 0) + xp_gain
            cards = int(_row_val(row, "cards_reviewed", 0) or 0) + cards_reviewed
            quizzes = int(_row_val(row, "quizzes_taken", 0) or 0) + quizzes_taken
            connection.execute(
                """
                UPDATE study_stats
                SET xp = ?, streak_days = ?, longest_streak = ?, last_study_date = ?,
                    cards_reviewed = ?, quizzes_taken = ?, updated_at = ?
                WHERE user_id = ?
                """,
                (xp, streak, longest, today, cards, quizzes, ts, user_id),
            )
    return {
        "xp": xp,
        "level": 1 + (xp // 150),
        "streak_days": streak,
        "longest_streak": longest,
        "last_study_date": today,
        "cards_reviewed": cards,
        "quizzes_taken": quizzes,
    }


def save_mistake_entry(
    user_id: str,
    *,
    subject: str,
    skill_tag: str,
    question_text: str,
    options: list[str],
    correct_index: int,
    selected_index: int,
    explanation_text: str,
) -> str:
    clean_q = question_text.strip()
    if not clean_q:
        return ""
    mid = str(uuid.uuid4())
    ts = _utcnow_iso()
    with connect() as connection:
        existing = connection.execute(
            "SELECT id, times_missed FROM mistake_vault WHERE user_id = ? AND question_text = ?",
            (user_id, clean_q),
        ).fetchone()
        if existing is not None:
            eid = str(existing["id"])
            connection.execute(
                """
                UPDATE mistake_vault
                SET times_missed = times_missed + 1,
                    selected_index = ?,
                    resolved = 0,
                    created_at = ?
                WHERE id = ?
                """,
                (selected_index, ts, eid),
            )
            return eid
        connection.execute(
            """
            INSERT INTO mistake_vault(
                id, user_id, subject, skill_tag, question_text, options_json,
                correct_index, selected_index, explanation_text, times_missed, resolved, created_at
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, ?)
            """,
            (
                mid,
                user_id,
                subject[:120],
                skill_tag[:120],
                clean_q[:1500],
                json.dumps(options[:6], ensure_ascii=False),
                correct_index,
                selected_index,
                explanation_text[:1500],
                ts,
            ),
        )
    return mid


@router.get("/study/stats")
def get_study_stats(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM study_stats WHERE user_id = ?", (user["id"],)
        ).fetchone()
        open_mistakes = connection.execute(
            "SELECT COUNT(*) AS cnt FROM mistake_vault WHERE user_id = ? AND resolved = 0",
            (user["id"],),
        ).fetchone()
    if row is None:
        return {
            "xp": 0,
            "level": 1,
            "streak_days": 0,
            "longest_streak": 0,
            "last_study_date": "",
            "cards_reviewed": 0,
            "quizzes_taken": 0,
            "open_mistakes": int(_row_val(open_mistakes, "cnt", 0)),
        }
    xp = int(_row_val(row, "xp", 0) or 0)
    return {
        "xp": xp,
        "level": 1 + (xp // 150),
        "streak_days": int(_row_val(row, "streak_days", 0) or 0),
        "longest_streak": int(_row_val(row, "longest_streak", 0) or 0),
        "last_study_date": str(_row_val(row, "last_study_date", "")),
        "cards_reviewed": int(_row_val(row, "cards_reviewed", 0) or 0),
        "quizzes_taken": int(_row_val(row, "quizzes_taken", 0) or 0),
        "open_mistakes": int(_row_val(open_mistakes, "cnt", 0)),
    }


@router.post("/study/activity")
def log_study_activity(
    payload: StudyActivityRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    stats = record_study_progress(
        user["id"],
        xp_gain=payload.xp_gain,
        cards_reviewed=payload.cards_reviewed,
        quizzes_taken=payload.quizzes_taken,
    )
    return {"stats": stats}


@router.get("/study/mistakes")
def list_mistakes(
    include_resolved: bool = Query(default=False),
    subject: str = Query(default="", max_length=120),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT * FROM mistake_vault
            WHERE user_id = ?
            ORDER BY resolved ASC, created_at DESC
            LIMIT 120
            """,
            (user["id"],),
        ).fetchall()
    subj = subject.strip().lower()
    items: list[dict[str, Any]] = []
    for r in rows:
        is_res = bool(_row_val(r, "resolved", 0))
        if not include_resolved and is_res:
            continue
        r_subj = str(_row_val(r, "subject", "general"))
        if subj and subj != "all" and subj != r_subj.lower():
            continue
        try:
            opts = json.loads(str(_row_val(r, "options_json", "[]")))
        except ValueError:
            opts = []
        items.append(
            {
                "id": str(r["id"]),
                "subject": r_subj,
                "skill_tag": str(_row_val(r, "skill_tag", "")),
                "question_text": str(_row_val(r, "question_text", "")),
                "options": opts if isinstance(opts, list) else [],
                "correct_index": int(_row_val(r, "correct_index", 0) or 0),
                "selected_index": int(_row_val(r, "selected_index", -1)),
                "explanation_text": str(_row_val(r, "explanation_text", "")),
                "times_missed": int(_row_val(r, "times_missed", 1) or 1),
                "resolved": is_res,
                "created_at": str(_row_val(r, "created_at", "")),
            }
        )
    return {"mistakes": items}


@router.post("/study/mistakes", status_code=201)
def create_mistake(
    payload: MistakeCreateRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    mid = save_mistake_entry(
        user["id"],
        subject=payload.subject,
        skill_tag=payload.skill_tag,
        question_text=payload.question_text,
        options=payload.options,
        correct_index=payload.correct_index,
        selected_index=payload.selected_index,
        explanation_text=payload.explanation_text,
    )
    return {"id": mid}


@router.patch("/study/mistakes/{mistake_id}")
def patch_mistake(
    mistake_id: str,
    payload: MistakePatchRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute(
            "UPDATE mistake_vault SET resolved = ? WHERE id = ? AND user_id = ?",
            (1 if payload.resolved else 0, mistake_id, user["id"]),
        )
    if int(getattr(cur, "rowcount", 0) or 0) == 0:
        raise HTTPException(status_code=404, detail="Mistake entry not found")
    return {"updated": True, "id": mistake_id, "resolved": payload.resolved}


@router.delete("/study/mistakes/{mistake_id}")
def delete_mistake(
    mistake_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute(
            "DELETE FROM mistake_vault WHERE id = ? AND user_id = ?",
            (mistake_id, user["id"]),
        )
    if int(getattr(cur, "rowcount", 0) or 0) == 0:
        raise HTTPException(status_code=404, detail="Mistake entry not found")
    return {"deleted": True, "id": mistake_id}


# =====================================================================
# 3. PODCAST / AUDIO OVERVIEW (#9)
# =====================================================================
class AudioOverviewRequest(BaseModel):
    topic: str = Field(min_length=1, max_length=2000)
    subject_label: str = Field(default="", max_length=160)
    lesson_context: str = Field(default="", max_length=6000)
    rag_doc_id: str = Field(default="", max_length=80)
    language: Literal["ar", "en"] = "ar"


@router.post("/tutor/audio-overview")
async def generate_audio_overview(
    request: AudioOverviewRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    rag_meta, rag_chunks, rag_context = rag_store.retrieve_rag_context(
        user_id=str(user.get("id") or "guest"),
        doc_id=request.rag_doc_id,
        query=request.topic,
        top_k=8,
        spread_for_exam=True,
    )
    en = request.language == "en"
    host_a = "Sarah" if en else "سارة (المضيفة)"
    host_b = "Tariq" if en else "طارق (الخبير)"
    system = (
        "You produce an engaging, clear 6-to-8 turn educational podcast dialogue between two hosts explaining the topic or study file excerpts.\n"
        + (
            "Write natural, crisp English. Host A asks smart student questions; Host B explains intuitively with vivid analogies."
            if en
            else "اكتب حواراً تعليمياً ممتعاً وواضحاً بالعربية الفصحى السلسة. المضيفة تطرح أسئلة ذكية كما يفعل الطالب، والخبير يبسط الفكرة بأمثلة قريبة للذهن."
        )
    )
    properties = {
        "title": {"type": "string"},
        "duration_label": {"type": "string"},
        "summary": {"type": "string"},
        "segments": {
            "type": "array",
            "items": {
                "type": "object",
                "properties": {
                    "speaker": {"type": "string", "enum": ["host", "expert"]},
                    "speaker_name": {"type": "string"},
                    "text": {"type": "string"},
                },
                "required": ["speaker", "speaker_name", "text"],
                "additionalProperties": False,
            },
        },
    }
    raw: dict[str, Any] = {}
    try:
        raw = await _structured_llm_json(
            system=system,
            user_content=(
                f"Subject: {request.subject_label or 'General'}\n"
                f"Topic: {request.topic}\n"
                + (f"\nLesson context:\n{request.lesson_context[:3500]}\n" if request.lesson_context else "")
                + (f"\nRAG PDF excerpts:\n{rag_context[:4500]}\n" if rag_context else "")
            ),
            schema_name="tobi_audio_overview",
            properties=properties,
            required=["title", "duration_label", "summary", "segments"],
            max_tokens=2000,
        )
    except Exception:
        raw = {}

    segments: list[dict[str, str]] = []
    for seg in (raw.get("segments") if isinstance(raw, dict) else []) or []:
        if not isinstance(seg, dict):
            continue
        spk = "expert" if seg.get("speaker") == "expert" else "host"
        text = str(seg.get("text") or "").strip()
        if not text:
            continue
        segments.append(
            {
                "speaker": spk,
                "speaker_name": host_b if spk == "expert" else host_a,
                "text": text if en else polish_msa_reply(text),
            }
        )

    if not segments:
        excerpt = ""
        if rag_chunks:
            excerpt = str(rag_chunks[0].get("text") or "")[:240].strip()
        topic_short = request.topic.strip()[:90]
        if en:
            segments = [
                {"speaker": "host", "speaker_name": host_a, "text": f"Welcome back! Today we are breaking down {topic_short} in a super easy way."},
                {"speaker": "expert", "speaker_name": host_b, "text": f"Glad to be here! Start with the core rule and connect it to one concrete example.{(' From your file: ' + excerpt) if excerpt else ''}"},
                {"speaker": "host", "speaker_name": host_a, "text": "What is the most common mistake students make on exams here?"},
                {"speaker": "expert", "speaker_name": host_b, "text": "Rushing straight to the final answer without writing down the conditions and verifying units or signs."},
                {"speaker": "host", "speaker_name": host_a, "text": "How should I review this quickly in five minutes?"},
                {"speaker": "expert", "speaker_name": host_b, "text": "Flip your spaced-repetition flashcards, retry items in your Mistake Vault, and teach the rule out loud in one sentence."},
            ]
        else:
            segments = [
                {"speaker": "host", "speaker_name": host_a, "text": f"أهلاً بكم في حلقة سريعة من بودكاست توبي التعليمي! موضوعنا اليوم هو: {topic_short}."},
                {"speaker": "expert", "speaker_name": host_b, "text": f"مرحباً! أفضل مدخل لفهم هذا الدرس هو تبسيط الفكرة الأساسية وربطها بمثال عملي واضح.{(' ومن أبرز ما ورد في ملفك: ' + excerpt) if excerpt else ''}"},
                {"speaker": "host", "speaker_name": host_a, "text": "ما أكثر خطأ يقع فيه الطلاب عند حل أسئلة الامتحان حول هذا المحور؟"},
                {"speaker": "expert", "speaker_name": host_b, "text": "الاستعجال نحو النتيجة النهائية قبل ترتيب المعطيات ومراجعة الشروط أو الإشارات الأساسية."},
                {"speaker": "host", "speaker_name": host_a, "text": "وكيف يراجع الطالب هذا الدرس بذكاء في خمس دقائق فقط؟"},
                {"speaker": "expert", "speaker_name": host_b, "text": "راجع بطاقات الاستذكار ذات الأولوية، ثم أعد حل الأسئلة المحفوظة في بنك أخطائك، ولخّص القاعدة بصوتك في جملة واحدة."},
            ]

    return {
        "title": str(raw.get("title") or (f"Podcast: {request.topic[:48]}" if en else f"بودكاست توبي: {request.topic[:48]}")),
        "duration_label": str(raw.get("duration_label") or ("~2 min listen" if en else "حوالي دقيقتين")),
        "summary": str(raw.get("summary") or (f"Quick two-host audio overview of {request.topic[:60]}." if en else f"ملخص صوتي حواري مبسط لموضوع {request.topic[:60]}.")),
        "rag_source": rag_meta["filename"] if rag_meta else "",
        "segments": segments,
    }


# =====================================================================
# 4. CHUNKED 100MB RAG UPLOAD (#10)
# =====================================================================
class ChunkUploadInitRequest(BaseModel):
    filename: str = Field(min_length=1, max_length=200)
    total_size: int = Field(ge=1, le=_MAX_CHUNK_UPLOAD_BYTES)
    total_chunks: int = Field(ge=1, le=200)


def _chunk_dir(upload_id: str) -> Path:
    safe_id = "".join(ch for ch in upload_id if ch.isalnum() or ch in "-_")
    return app_config.settings.data_dir / "rag_tmp_uploads" / safe_id


def _chunk_meta_path(upload_id: str) -> Path:
    return _chunk_dir(upload_id) / "meta.json"


@router.post("/tutor/rag/upload/init")
def init_chunked_rag_upload(
    payload: ChunkUploadInitRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    upload_id = str(uuid.uuid4())
    folder = _chunk_dir(upload_id)
    folder.mkdir(parents=True, exist_ok=True)
    meta = {
        "upload_id": upload_id,
        "user_id": str(user.get("id") or "guest"),
        "filename": Path(payload.filename).name[:180],
        "total_size": payload.total_size,
        "total_chunks": payload.total_chunks,
        "received_chunks": [],
        "created_at": _utcnow_iso(),
    }
    _chunk_meta_path(upload_id).write_text(json.dumps(meta), encoding="utf-8")
    return {"upload_id": upload_id, "max_bytes": _MAX_CHUNK_UPLOAD_BYTES}


@router.post("/tutor/rag/upload/chunk")
async def upload_rag_chunk(
    upload_id: str = Form(...),
    chunk_index: int = Form(...),
    file: UploadFile = File(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    meta_path = _chunk_meta_path(upload_id)
    if not meta_path.is_file():
        raise HTTPException(status_code=404, detail="Upload session not found")
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    if meta.get("user_id") != str(user.get("id") or "guest"):
        raise HTTPException(status_code=403, detail="Upload belongs to another user")
    if chunk_index < 0 or chunk_index >= int(meta["total_chunks"]):
        raise HTTPException(status_code=400, detail="Invalid chunk index")
    data = await file.read()
    if len(data) > 6 * 1024 * 1024:
        raise HTTPException(status_code=413, detail="Chunk exceeds 6 MB limit")
    part_path = _chunk_dir(upload_id) / f"part_{chunk_index:05d}.bin"
    part_path.write_bytes(data)
    received = set(meta.get("received_chunks") or [])
    received.add(chunk_index)
    meta["received_chunks"] = sorted(received)
    meta_path.write_text(json.dumps(meta), encoding="utf-8")
    return {
        "upload_id": upload_id,
        "chunk_index": chunk_index,
        "received_count": len(received),
        "total_chunks": int(meta["total_chunks"]),
    }


@router.post("/tutor/rag/upload/complete")
async def complete_chunked_rag_upload(
    upload_id: str = Form(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    meta_path = _chunk_meta_path(upload_id)
    if not meta_path.is_file():
        raise HTTPException(status_code=404, detail="Upload session not found")
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    uid = str(user.get("id") or "guest")
    if meta.get("user_id") != uid:
        raise HTTPException(status_code=403, detail="Upload belongs to another user")
    total_chunks = int(meta["total_chunks"])
    folder = _chunk_dir(upload_id)
    filename = str(meta["filename"])
    assembled_path = folder / f"assembled_{Path(filename).name}"
    total_bytes = 0
    try:
        with assembled_path.open("wb") as out_fh:
            for i in range(total_chunks):
                part = folder / f"part_{i:05d}.bin"
                if not part.is_file():
                    raise HTTPException(status_code=400, detail=f"Missing chunk {i}")
                chunk_bytes = part.read_bytes()
                total_bytes += len(chunk_bytes)
                if total_bytes > _MAX_CHUNK_UPLOAD_BYTES:
                    raise HTTPException(status_code=413, detail="File exceeds 100 MB limit")
                out_fh.write(chunk_bytes)

        file_format, extracted_text = await rag_store.extract_text_for_rag(
            filename, file_path=assembled_path
        )
        doc_meta = rag_store.save_rag_document(
            user_id=uid,
            filename=filename,
            file_format=file_format,
            extracted_text=extracted_text,
        )
        record_usage(user_id=uid, uploads_bytes=total_bytes)
        return {"document": doc_meta}
    finally:
        shutil.rmtree(folder, ignore_errors=True)


@router.delete("/tutor/rag/upload/{upload_id}")
def abort_chunked_rag_upload(
    upload_id: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    meta_path = _chunk_meta_path(upload_id)
    if meta_path.is_file():
        meta = json.loads(meta_path.read_text(encoding="utf-8"))
        if meta.get("user_id") != str(user.get("id") or "guest"):
            raise HTTPException(status_code=403, detail="Upload belongs to another user")
    shutil.rmtree(_chunk_dir(upload_id), ignore_errors=True)
    return {"aborted": True}


# =====================================================================
# 5. ACTIVE IN-APP ANNOUNCEMENTS (#15)
# =====================================================================
@router.get("/announcements/active")
def list_active_announcements() -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT id, title_ar, title_en, body_ar, body_en, level, created_at
            FROM announcements
            WHERE is_active = 1
            ORDER BY created_at DESC
            LIMIT 5
            """
        ).fetchall()
    return {
        "announcements": [
            {
                "id": str(r["id"]),
                "title_ar": str(r["title_ar"]),
                "title_en": str(_row_val(r, "title_en", "") or r["title_ar"]),
                "body_ar": str(_row_val(r, "body_ar", "")),
                "body_en": str(_row_val(r, "body_en", "") or _row_val(r, "body_ar", "")),
                "level": str(_row_val(r, "level", "info")),
                "created_at": str(_row_val(r, "created_at", "")),
            }
            for r in rows
        ]
    }


# =====================================================================
# 6. COLLABORATIVE SHARED CHAT ROOMS + WORKING QR CODE (#17)
# =====================================================================
_ROOM_LOCKS: dict[str, asyncio.Lock] = {}


def _room_lock(token: str) -> asyncio.Lock:
    lock = _ROOM_LOCKS.get(token)
    if lock is None:
        lock = asyncio.Lock()
        _ROOM_LOCKS[token] = lock
    return lock


def _request_public_base(http_request: Request) -> str:
    configured = (app_config.settings.public_base_url or "").strip()
    if configured:
        return configured.rstrip("/")
    base = str(http_request.base_url).rstrip("/")
    proto = (http_request.headers.get("x-forwarded-proto") or "").split(",")[0].strip().lower()
    if proto == "https" and base.startswith("http://"):
        base = "https://" + base[len("http://") :]
    return base


def _resolve_owner_name(user: dict[str, Any], override: str = "") -> str:
    clean = (override or "").strip()[:60]
    if clean:
        return clean
    dn = str(user.get("display_name") or "").strip()
    if dn:
        return dn[:60]
    email = str(user.get("email") or "").strip()
    if "@" in email:
        return email.split("@", 1)[0][:60]
    return "صاحب المحادثة"


def _normalize_shared_messages(
    raw_messages: Any, owner_name: str
) -> list[dict[str, Any]]:
    if not isinstance(raw_messages, list):
        return []
    out: list[dict[str, Any]] = []
    for idx, item in enumerate(raw_messages):
        if not isinstance(item, dict):
            continue
        role = "assistant" if item.get("role") == "assistant" else "user"
        content = str(item.get("content") or "")
        default_sender = "Tobi • AI" if role == "assistant" else (owner_name or "صاحب المحادثة")
        sender_name = str(item.get("sender_name") or default_sender).strip()[:60] or default_sender
        default_role = "assistant" if role == "assistant" else "owner"
        sender_role = str(item.get("sender_role") or default_role)
        out.append(
            {
                "id": str(item.get("id") or f"m_{idx}"),
                "role": role,
                "content": content,
                "sender_name": sender_name,
                "sender_role": sender_role,
                "is_note": bool(item.get("is_note", False)),
                "reply_to_name": str(item.get("reply_to_name") or ""),
                "created_at": str(item.get("created_at") or ""),
            }
        )
    return out


def _collect_participants(
    messages: list[dict[str, Any]], owner_name: str
) -> list[str]:
    seen: list[str] = []
    clean_owner = (owner_name or "").strip()
    if clean_owner:
        seen.append(clean_owner)
    for m in messages:
        if m.get("role") != "user":
            continue
        sname = str(m.get("sender_name") or "").strip()
        if sname and sname not in seen:
            seen.append(sname)
    return seen


def _qr_matrix_safe(share_url: str) -> list[list[bool]]:
    try:
        return encode_qr_matrix(share_url)
    except Exception:
        return []


def _room_payload(
    row: Any,
    base: str,
    *,
    view_delta: int = 0,
    include_qr_matrix: bool = True,
) -> dict[str, Any]:
    token = str(row["token"])
    title = str(row["title"])
    owner_name = str(_row_val(row, "owner_name", "") or "صاحب المحادثة")
    allow_continue = bool(_row_val(row, "allow_continue", 1))
    created_at = str(_row_val(row, "created_at", "") or "")
    updated_at = str(_row_val(row, "updated_at", "") or created_at)
    raw_msgs = json.loads(str(row["messages_json"] or "[]"))
    messages = _normalize_shared_messages(raw_msgs, owner_name)
    participants = _collect_participants(messages, owner_name)
    share_url = f"{base}/s/{token}"
    qr_png_url = f"{base}/s/{token}/qr.png"
    qr_svg_url = f"{base}/s/{token}/qr.svg"
    payload: dict[str, Any] = {
        "id": str(_row_val(row, "id", "")),
        "token": token,
        "title": title,
        "owner_name": owner_name,
        "allow_continue": allow_continue,
        "share_url": share_url,
        "qr_url": qr_png_url,
        "qr_png_url": qr_png_url,
        "qr_svg_url": qr_svg_url,
        "participants": participants,
        "messages": messages,
        "message_count": len(messages),
        "view_count": int(_row_val(row, "view_count", 0) or 0) + view_delta,
        "created_at": created_at,
        "updated_at": updated_at,
    }
    if include_qr_matrix:
        payload["qr_matrix"] = _qr_matrix_safe(share_url)
    return payload


def _collaborative_persona(title: str, owner_name: str, participants: list[str]) -> str:
    team = "، ".join(participants) if participants else owner_name
    return (
        "COLLABORATIVE WORKSPACE MODE: You are Tobi AI assisting multiple teammates "
        "(such as university project colleagues) together inside ONE shared conversation "
        f"titled '{title}'. Active participants: {team}. "
        "Each user turn begins with '[المشارك: Name]' showing who wrote that message. "
        "Address the teammate by name briefly when helpful, build seamlessly on previous ideas "
        "from ALL teammates as one unified team assistant, and keep formatting structured and clear."
    )


def _mirror_messages_to_owner_chat(
    connection: Any,
    *,
    chat_id: str,
    owner_user_id: str,
    new_msgs: list[dict[str, Any]],
    updated_at: str,
) -> None:
    chat_row = connection.execute(
        "SELECT id FROM chats WHERE id = ? AND user_id = ?",
        (chat_id, owner_user_id),
    ).fetchone()
    if chat_row is None:
        return
    for msg in new_msgs:
        role = "assistant" if msg.get("role") == "assistant" else "user"
        content = str(msg.get("content") or "")
        sender_name = str(msg.get("sender_name") or "").strip()
        if role == "user" and msg.get("sender_role") != "owner" and sender_name:
            content = f"[{sender_name}]: {content}"
        connection.execute(
            "INSERT INTO messages(id, chat_id, user_id, role, content, emotion, created_at) "
            "VALUES (?, ?, ?, ?, ?, ?, ?)",
            (
                str(msg.get("id") or uuid.uuid4()),
                chat_id,
                owner_user_id,
                role,
                content,
                None if role == "user" else "helpful",
                str(msg.get("created_at") or updated_at),
            ),
        )
    connection.execute(
        "UPDATE chats SET updated_at = ? WHERE id = ? AND user_id = ?",
        (updated_at, chat_id, owner_user_id),
    )


async def _append_shared_room_messages(
    token: str,
    new_msgs: list[dict[str, Any]],
) -> tuple[list[dict[str, Any]], list[str], str]:
    async with _room_lock(token):
        now_iso = _utcnow_iso()
        with connect() as connection:
            row = connection.execute(
                "SELECT id, token, chat_id, user_id, title, messages_json, allow_continue, owner_name, created_at, updated_at "
                "FROM shared_chats WHERE token = ? AND is_active = 1",
                (token,),
            ).fetchone()
            if row is None:
                raise HTTPException(status_code=404, detail="Shared link expired or revoked")
            if not bool(_row_val(row, "allow_continue", 1)):
                raise HTTPException(
                    status_code=403,
                    detail="Collaborative replies are currently paused by the room owner",
                )
            owner_name = str(_row_val(row, "owner_name", "") or "صاحب المحادثة")
            current = _normalize_shared_messages(
                json.loads(str(row["messages_json"] or "[]")), owner_name
            )
            existing_ids = {m["id"] for m in current}
            to_append = [m for m in new_msgs if m["id"] not in existing_ids]
            combined = current + to_append
            if len(combined) > 300:
                combined = combined[-300:]
            connection.execute(
                "UPDATE shared_chats SET messages_json = ?, updated_at = ? WHERE token = ?",
                (json.dumps(combined, ensure_ascii=False), now_iso, token),
            )
            if to_append:
                _mirror_messages_to_owner_chat(
                    connection,
                    chat_id=str(row["chat_id"]),
                    owner_user_id=str(row["user_id"]),
                    new_msgs=to_append,
                    updated_at=now_iso,
                )
            participants = _collect_participants(combined, owner_name)
        return combined, participants, now_iso


class ShareChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=15_000)
    sender_name: str = Field(default="", max_length=60)
    sender_role: str = Field(default="", max_length=30)


class ShareChatRequest(BaseModel):
    title: str = Field(default="Tobi Conversation", max_length=200)
    messages: list[ShareChatMessage] = Field(default_factory=list, max_length=200)
    allow_continue: bool = True
    sender_name: str = Field(default="", max_length=60)


class UpdateShareChatRequest(BaseModel):
    allow_continue: bool | None = None
    title: str | None = Field(default=None, min_length=1, max_length=200)


class SharedRoomPostRequest(BaseModel):
    message: str = Field(min_length=1, max_length=10_000)
    sender_name: str = Field(default="زميل", max_length=60)
    sender_id: str = Field(default="", max_length=80)
    mode: Literal["fast", "deep"] = "fast"
    translationLanguage: str | None = Field(default="Arabic", max_length=50)
    ask_ai: bool = True


@router.post("/chats/{chat_id}/share", status_code=201)
def create_chat_share(
    chat_id: str,
    http_request: Request,
    payload: ShareChatRequest | None = None,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    title = (payload.title if payload else "Tobi Conversation").strip()[:200] or "Tobi Conversation"
    owner_name = _resolve_owner_name(
        user, payload.sender_name if payload else ""
    )
    allow_continue = bool(payload.allow_continue) if payload is not None else True
    ts = _utcnow_iso()
    msgs: list[dict[str, Any]] = []
    if payload and payload.messages:
        for idx, m in enumerate(payload.messages):
            role = m.role
            s_name = (
                m.sender_name.strip()
                or ("Tobi • AI" if role == "assistant" else owner_name)
            )
            s_role = m.sender_role.strip() or (
                "assistant" if role == "assistant" else "owner"
            )
            msgs.append(
                {
                    "id": f"init_{idx}_{uuid.uuid4().hex[:6]}",
                    "role": role,
                    "content": m.content,
                    "sender_name": s_name,
                    "sender_role": s_role,
                    "is_note": False,
                    "reply_to_name": "",
                    "created_at": ts,
                }
            )
    else:
        with connect() as connection:
            chat_row = connection.execute(
                "SELECT title FROM chats WHERE id = ? AND user_id = ?",
                (chat_id, user["id"]),
            ).fetchone()
            if chat_row is not None:
                title = str(chat_row["title"])
            db_msgs = connection.execute(
                "SELECT id, role, content, created_at FROM messages WHERE chat_id = ? AND user_id = ? ORDER BY created_at",
                (chat_id, user["id"]),
            ).fetchall()
            for m in db_msgs:
                role = "assistant" if str(m["role"]) == "assistant" else "user"
                msgs.append(
                    {
                        "id": str(m["id"]),
                        "role": role,
                        "content": str(m["content"]),
                        "sender_name": "Tobi • AI" if role == "assistant" else owner_name,
                        "sender_role": "assistant" if role == "assistant" else "owner",
                        "is_note": False,
                        "reply_to_name": "",
                        "created_at": str(_row_val(m, "created_at", ts) or ts),
                    }
                )
    if not msgs:
        raise HTTPException(status_code=422, detail="No messages to share")

    token = secrets.token_urlsafe(8).replace("_", "-").replace("/", "")[:12]
    sid = str(uuid.uuid4())
    with connect() as connection:
        connection.execute(
            """
            INSERT INTO shared_chats(
                id, token, chat_id, user_id, title, messages_json,
                allow_continue, owner_name, updated_at, is_active, view_count, created_at
            )
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 1, 0, ?)
            """,
            (
                sid,
                token,
                chat_id,
                user["id"],
                title,
                json.dumps(msgs, ensure_ascii=False),
                int(allow_continue),
                owner_name,
                ts,
                ts,
            ),
        )
        created_row = connection.execute(
            "SELECT * FROM shared_chats WHERE id = ?", (sid,)
        ).fetchone()
    base = _request_public_base(http_request)
    share_obj = _room_payload(created_row, base, include_qr_matrix=True)
    return {"share": share_obj}


@router.get("/chats/{chat_id}/shares")
def list_chat_shares(
    chat_id: str,
    http_request: Request,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    base = _request_public_base(http_request)
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT *
            FROM shared_chats WHERE chat_id = ? AND user_id = ? AND is_active = 1
            ORDER BY created_at DESC
            """,
            (chat_id, user["id"]),
        ).fetchall()
    return {
        "shares": [
            _room_payload(r, base, include_qr_matrix=False)
            for r in rows
        ]
    }


@router.patch("/shared/{token}")
def update_shared_chat(
    token: str,
    payload: UpdateShareChatRequest,
    http_request: Request,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    now_iso = _utcnow_iso()
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM shared_chats WHERE token = ? AND user_id = ? AND is_active = 1",
            (token, user["id"]),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Shared link not found")
        next_allow = (
            int(payload.allow_continue)
            if payload.allow_continue is not None
            else int(_row_val(row, "allow_continue", 1))
        )
        next_title = (
            payload.title.strip()[:200]
            if payload.title is not None and payload.title.strip()
            else str(row["title"])
        )
        connection.execute(
            "UPDATE shared_chats SET allow_continue = ?, title = ?, updated_at = ? WHERE token = ? AND user_id = ?",
            (next_allow, next_title, now_iso, token, user["id"]),
        )
        updated = connection.execute(
            "SELECT * FROM shared_chats WHERE token = ?", (token,)
        ).fetchone()
    base = _request_public_base(http_request)
    return {"share": _room_payload(updated, base, include_qr_matrix=True)}


@router.delete("/shared/{token}")
def revoke_shared_chat(
    token: str,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute(
            "UPDATE shared_chats SET is_active = 0 WHERE token = ? AND user_id = ?",
            (token, user["id"]),
        )
    if int(getattr(cur, "rowcount", 0) or 0) == 0:
        raise HTTPException(status_code=404, detail="Shared link not found")
    return {"revoked": True, "token": token}


@router.get("/shared/{token}")
def get_shared_chat_json(
    token: str,
    http_request: Request,
    poll: bool = Query(default=False),
) -> dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM shared_chats WHERE token = ? AND is_active = 1",
            (token,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Shared link expired or revoked")
        if not poll:
            connection.execute(
                "UPDATE shared_chats SET view_count = view_count + 1 WHERE token = ?",
                (token,),
            )
    base = _request_public_base(http_request)
    return _room_payload(
        row,
        base,
        view_delta=0 if poll else 1,
        include_qr_matrix=not poll,
    )


def _prepare_room_turn(
    token: str,
    payload: SharedRoomPostRequest,
) -> tuple[dict[str, Any], list[dict[str, str]], str, str, dict[str, Any]]:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM shared_chats WHERE token = ? AND is_active = 1",
            (token,),
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=404, detail="Shared link expired or revoked")
    if not bool(_row_val(row, "allow_continue", 1)):
        raise HTTPException(
            status_code=403,
            detail="Collaborative replies are currently paused by the room owner",
        )
    owner_name = str(_row_val(row, "owner_name", "") or "صاحب المحادثة")
    sender_name = payload.sender_name.strip()[:60] or "زميل"
    sender_role = "owner" if sender_name == owner_name else "collaborator"
    existing = _normalize_shared_messages(
        json.loads(str(row["messages_json"] or "[]")), owner_name
    )
    history: list[dict[str, str]] = []
    for item in existing[-30:]:
        if item.get("role") == "assistant":
            history.append({"role": "assistant", "content": str(item.get("content") or "")})
        else:
            who = str(item.get("sender_name") or owner_name)
            history.append(
                {
                    "role": "user",
                    "content": f"[المشارك: {who}] {item.get('content') or ''}",
                }
            )
    participants = _collect_participants(existing, owner_name)
    if sender_name not in participants:
        participants.append(sender_name)
    persona = _collaborative_persona(str(row["title"]), owner_name, participants)
    if payload.mode == "deep":
        persona += (
            "\n\nResponse mode: DEEP REASONING. Think carefully through edge cases, "
            "present structured steps, and give thorough actionable detail."
        )
    user_msg_obj = {
        "id": str(uuid.uuid4()),
        "role": "user",
        "content": payload.message.strip(),
        "sender_name": sender_name,
        "sender_role": sender_role,
        "is_note": not payload.ask_ai,
        "reply_to_name": "",
        "created_at": _utcnow_iso(),
    }
    return dict(row), history, persona, sender_name, user_msg_obj


@router.post("/shared/{token}/messages", status_code=201)
async def post_shared_room_message(
    token: str,
    payload: SharedRoomPostRequest,
) -> dict[str, Any]:
    row_dict, history, persona, sender_name, user_msg_obj = _prepare_room_turn(
        token, payload
    )
    combined, participants, updated_at = await _append_shared_room_messages(
        token, [user_msg_obj]
    )
    if not payload.ask_ai:
        return {
            "translation": "",
            "emotion": "helpful",
            "user_message": user_msg_obj,
            "ai_message": None,
            "messages": combined,
            "participants": participants,
            "updated_at": updated_at,
        }

    prompt_for_ai = f"[المشارك: {sender_name}] {user_msg_obj['content']}"
    context = (
        await search_duckduckgo(user_msg_obj["content"])
        if requests_web_search(user_msg_obj["content"])
        else ""
    )
    raw = await generate_chat(
        prompt_for_ai,
        history,
        payload.translationLanguage,
        context,
        persona_instructions=persona,
    )
    reply_text = polish_msa_reply(
        str(raw.get("translation") or "").strip(),
        payload.translationLanguage,
    )
    emotion = str(raw.get("emotion") or "helpful")
    record_usage(
        user_id=str(row_dict.get("user_id") or ""),
        requests=1,
        tokens_est=max(20, (len(user_msg_obj["content"]) + len(reply_text)) // 3),
    )
    ai_msg_obj = {
        "id": str(uuid.uuid4()),
        "role": "assistant",
        "content": reply_text,
        "sender_name": "Tobi • AI",
        "sender_role": "assistant",
        "is_note": False,
        "reply_to_name": sender_name,
        "created_at": _utcnow_iso(),
    }
    combined, participants, updated_at = await _append_shared_room_messages(
        token, [ai_msg_obj]
    )
    return {
        "translation": reply_text,
        "emotion": emotion,
        "user_message": user_msg_obj,
        "ai_message": ai_msg_obj,
        "messages": combined,
        "participants": participants,
        "updated_at": updated_at,
    }


def _sse(event: str, data: dict[str, Any]) -> str:
    return f"event: {event}\ndata: {json.dumps(data, ensure_ascii=False)}\n\n"


@router.post("/shared/{token}/messages/stream")
async def stream_shared_room_message(
    token: str,
    payload: SharedRoomPostRequest,
) -> StreamingResponse:
    row_dict, history, persona, sender_name, user_msg_obj = _prepare_room_turn(
        token, payload
    )
    combined, participants, updated_at = await _append_shared_room_messages(
        token, [user_msg_obj]
    )

    async def event_gen():
        yield _sse(
            "start",
            {
                "token": token,
                "user_message": user_msg_obj,
                "participants": participants,
            },
        )
        if not payload.ask_ai:
            yield _sse(
                "done",
                {
                    "translation": "",
                    "emotion": "helpful",
                    "messages": combined,
                    "participants": participants,
                    "updated_at": updated_at,
                },
            )
            return

        try:
            if payload.mode == "deep":
                yield _sse(
                    "thinking",
                    {"label": "يحلل مشاركة الفريق ويفكر بعمق..."},
                )
            prompt_for_ai = f"[المشارك: {sender_name}] {user_msg_obj['content']}"
            context = (
                await search_duckduckgo(user_msg_obj["content"])
                if requests_web_search(user_msg_obj["content"])
                else ""
            )
            chunks: list[str] = []
            async for tok in stream_chat(
                prompt_for_ai,
                history,
                payload.translationLanguage,
                context,
                persona_instructions=persona,
                mode=payload.mode,
            ):
                chunks.append(tok)
                yield _sse("delta", {"token": tok})

            full_text = polish_msa_reply(
                "".join(chunks).strip(), payload.translationLanguage
            )
            if not full_text:
                raise HTTPException(
                    status_code=502,
                    detail="Empty streaming response from AI.",
                )
            record_usage(
                user_id=str(row_dict.get("user_id") or ""),
                requests=1,
                tokens_est=max(20, (len(user_msg_obj["content"]) + len(full_text)) // 3),
            )
            ai_msg_obj = {
                "id": str(uuid.uuid4()),
                "role": "assistant",
                "content": full_text,
                "sender_name": "Tobi • AI",
                "sender_role": "assistant",
                "is_note": False,
                "reply_to_name": sender_name,
                "created_at": _utcnow_iso(),
            }
            next_msgs, next_participants, next_updated = await _append_shared_room_messages(
                token, [ai_msg_obj]
            )
            yield _sse(
                "done",
                {
                    "translation": full_text,
                    "emotion": "helpful",
                    "ai_message": ai_msg_obj,
                    "messages": next_msgs,
                    "participants": next_participants,
                    "updated_at": next_updated,
                },
            )
        except HTTPException as exc:
            detail = exc.detail
            msg = detail.get("message") if isinstance(detail, dict) else str(detail)
            yield _sse("error", {"status": exc.status_code, "message": msg})
        except Exception as exc:
            yield _sse("error", {"status": 502, "message": f"Streaming error: {exc}"})

    return StreamingResponse(
        event_gen(),
        media_type="text/event-stream",
        headers={"Cache-Control": "no-cache", "X-Accel-Buffering": "no"},
    )


@router.get("/s/{token}/qr.svg", include_in_schema=False)
def get_shared_chat_qr(token: str, http_request: Request) -> Response:
    base = _request_public_base(http_request)
    share_url = f"{base}/s/{token}"
    svg = render_qr_svg(share_url)
    return Response(content=svg, media_type="image/svg+xml")


@router.get("/s/{token}/qr.png", include_in_schema=False)
def get_shared_chat_qr_png(token: str, http_request: Request) -> Response:
    base = _request_public_base(http_request)
    share_url = f"{base}/s/{token}"
    png = render_qr_png(share_url)
    return Response(content=png, media_type="image/png")


@router.get("/s/{token}", response_class=HTMLResponse, include_in_schema=False)
def get_shared_chat_html(token: str, http_request: Request) -> HTMLResponse:
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM shared_chats WHERE token = ? AND is_active = 1",
            (token,),
        ).fetchone()
        if row is None:
            return HTMLResponse(
                """<!DOCTYPE html><html lang="ar" dir="rtl"><head><meta charset="utf-8" />
                <meta name="viewport" content="width=device-width,initial-scale=1" />
                <title>الرابط غير متاح • Tobi AI</title></head>
                <body style="margin:0;background:#131314;color:#E3E3E3;font-family:system-ui,sans-serif;display:flex;align-items:center;justify-content:center;min-height:100vh;padding:24px;text-align:center;">
                <div style="max-width:420px;background:#1E1F20;border:1px solid #3C4043;border-radius:24px;padding:28px;">
                <h2 style="margin:0 0 8px;">رابط المحادثة غير موجود أو تم إلغاؤه</h2>
                <p style="margin:0;color:#9AA0A6;font-size:14px;">اطلب من زميلك إنشاء رابط ومشاركة QR جديدة من تطبيق توبي.</p>
                </div></body></html>""",
                status_code=404,
            )
        connection.execute(
            "UPDATE shared_chats SET view_count = view_count + 1 WHERE token = ?",
            (token,),
        )
    owner_name = str(_row_val(row, "owner_name", "") or "صاحب المحادثة")
    messages = _normalize_shared_messages(
        json.loads(str(row["messages_json"] or "[]")), owner_name
    )
    participants = _collect_participants(messages, owner_name)
    base = _request_public_base(http_request)
    return HTMLResponse(
        render_shared_room_html(
            token=token,
            title=str(row["title"]),
            owner_name=owner_name,
            allow_continue=bool(_row_val(row, "allow_continue", 1)),
            messages=messages,
            participants=participants,
            updated_at=str(_row_val(row, "updated_at", "") or _row_val(row, "created_at", "")),
            base_url=base,
        )
    )
