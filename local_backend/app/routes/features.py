from __future__ import annotations

import html
import json
import secrets
import shutil
import uuid
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Literal

from fastapi import APIRouter, Depends, File, Form, HTTPException, Query, Request, UploadFile
from fastapi.responses import HTMLResponse, Response
from pydantic import BaseModel, Field

from .. import config as app_config
from .. import rag_store
from ..arabic_fluency import polish_msa_reply
from ..auth import current_user
from ..database import connect
from ..ollama import _structured_llm_json
from ..qr_svg import render_qr_svg
from ..telemetry import record_usage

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
# 6. SHAREABLE PUBLIC CHAT LINKS + REAL QR CODE (#17)
# =====================================================================
class ShareChatMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=15_000)


class ShareChatRequest(BaseModel):
    title: str = Field(default="Tobi Conversation", max_length=200)
    messages: list[ShareChatMessage] = Field(default_factory=list, max_length=120)


@router.post("/chats/{chat_id}/share", status_code=201)
def create_chat_share(
    chat_id: str,
    http_request: Request,
    payload: ShareChatRequest | None = None,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    title = (payload.title if payload else "Tobi Conversation").strip()[:200]
    msgs: list[dict[str, str]] = []
    if payload and payload.messages:
        msgs = [{"role": m.role, "content": m.content} for m in payload.messages]
    else:
        with connect() as connection:
            chat_row = connection.execute(
                "SELECT title FROM chats WHERE id = ? AND user_id = ?",
                (chat_id, user["id"]),
            ).fetchone()
            if chat_row is not None:
                title = str(chat_row["title"])
            db_msgs = connection.execute(
                "SELECT role, content FROM messages WHERE chat_id = ? AND user_id = ? ORDER BY created_at",
                (chat_id, user["id"]),
            ).fetchall()
            msgs = [{"role": str(m["role"]), "content": str(m["content"])} for m in db_msgs]
    if not msgs:
        raise HTTPException(status_code=422, detail="No messages to share")

    token = secrets.token_urlsafe(8).replace("_", "-").replace("/", "")[:12]
    sid = str(uuid.uuid4())
    ts = _utcnow_iso()
    with connect() as connection:
        connection.execute(
            """
            INSERT INTO shared_chats(id, token, chat_id, user_id, title, messages_json, is_active, view_count, created_at)
            VALUES (?, ?, ?, ?, ?, ?, 1, 0, ?)
            """,
            (sid, token, chat_id, user["id"], title, json.dumps(msgs, ensure_ascii=False), ts),
        )
    base = (app_config.settings.public_base_url or str(http_request.base_url)).rstrip("/")
    share_url = f"{base}/s/{token}"
    qr_url = f"{base}/s/{token}/qr.svg"
    return {
        "share": {
            "id": sid,
            "token": token,
            "title": title,
            "share_url": share_url,
            "qr_url": qr_url,
            "message_count": len(msgs),
            "created_at": ts,
        }
    }


@router.get("/chats/{chat_id}/shares")
def list_chat_shares(
    chat_id: str,
    http_request: Request,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    base = (app_config.settings.public_base_url or str(http_request.base_url)).rstrip("/")
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT id, token, title, is_active, view_count, created_at
            FROM shared_chats WHERE chat_id = ? AND user_id = ? AND is_active = 1
            ORDER BY created_at DESC
            """,
            (chat_id, user["id"]),
        ).fetchall()
    return {
        "shares": [
            {
                "id": str(r["id"]),
                "token": str(r["token"]),
                "title": str(r["title"]),
                "share_url": f"{base}/s/{r['token']}",
                "qr_url": f"{base}/s/{r['token']}/qr.svg",
                "view_count": int(_row_val(r, "view_count", 0) or 0),
                "created_at": str(_row_val(r, "created_at", "")),
            }
            for r in rows
        ]
    }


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
def get_shared_chat_json(token: str) -> dict[str, Any]:
    with connect() as connection:
        row = connection.execute(
            "SELECT title, messages_json, view_count, created_at FROM shared_chats WHERE token = ? AND is_active = 1",
            (token,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="Shared link expired or revoked")
        connection.execute(
            "UPDATE shared_chats SET view_count = view_count + 1 WHERE token = ?",
            (token,),
        )
    return {
        "title": str(row["title"]),
        "messages": json.loads(str(row["messages_json"])),
        "view_count": int(_row_val(row, "view_count", 0) or 0) + 1,
        "created_at": str(_row_val(row, "created_at", "")),
    }


@router.get("/s/{token}/qr.svg", include_in_schema=False)
def get_shared_chat_qr(token: str, http_request: Request) -> Response:
    base = (app_config.settings.public_base_url or str(http_request.base_url)).rstrip("/")
    share_url = f"{base}/s/{token}"
    svg = render_qr_svg(share_url)
    return Response(content=svg, media_type="image/svg+xml")


@router.get("/s/{token}", response_class=HTMLResponse, include_in_schema=False)
def get_shared_chat_html(token: str) -> HTMLResponse:
    with connect() as connection:
        row = connection.execute(
            "SELECT title, messages_json, view_count, created_at FROM shared_chats WHERE token = ? AND is_active = 1",
            (token,),
        ).fetchone()
        if row is None:
            return HTMLResponse(
                "<h2 style='font-family:sans-serif;text-align:center;padding:60px'>Link not found or revoked</h2>",
                status_code=404,
            )
        connection.execute(
            "UPDATE shared_chats SET view_count = view_count + 1 WHERE token = ?",
            (token,),
        )
    title = html.escape(str(row["title"]))
    msgs = json.loads(str(row["messages_json"]))
    bubbles = []
    for m in msgs:
        is_user = m.get("role") == "user"
        body = html.escape(str(m.get("content", ""))).replace("\n", "<br>")
        cls = "user" if is_user else "ai"
        label = "أنت" if is_user else "Tobi • AI"
        bubbles.append(f'<div class="bubble {cls}"><div class="who">{label}</div><div class="txt">{body}</div></div>')
    return HTMLResponse(
        f"""<!DOCTYPE html>
<html lang="ar" dir="rtl">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>{title} • Tobi AI</title>
  <style>
    body{{margin:0;padding:24px;background:#070b14;color:#f1f5f9;font-family:"Segoe UI",system-ui,sans-serif;}}
    .wrap{{max-width:760px;margin:0 auto;}}
    .hdr{{padding:20px;border-radius:22px;background:linear-gradient(135deg,rgba(56,189,248,.16),rgba(99,102,241,.14));border:1px solid rgba(148,163,184,.2);margin-bottom:18px;}}
    .hdr h1{{margin:0 0 6px;font-size:20px;}}
    .meta{{font-size:12px;color:#94a3b8;}}
    .bubble{{padding:14px 16px;border-radius:18px;margin-bottom:12px;border:1px solid rgba(148,163,184,.16);line-height:1.7;}}
    .bubble.user{{background:#172554;margin-inline-start:48px;}}
    .bubble.ai{{background:#0f172a;margin-inline-end:24px;}}
    .who{{font-size:11px;font-weight:700;color:#7dd3fc;margin-bottom:5px;}}
    .foot{{text-align:center;color:#64748b;font-size:12px;margin-top:24px;}}
  </style>
</head>
<body>
  <div class="wrap">
    <div class="hdr"><h1>{title}</h1><div class="meta">محادثة مشاركة عبر Tobi • AI</div></div>
    {''.join(bubbles)}
    <div class="foot">Powered by Tobi • AI</div>
  </div>
</body>
</html>"""
    )
