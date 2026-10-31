from __future__ import annotations

import uuid
from datetime import datetime, timedelta, timezone
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query
from pydantic import BaseModel, Field

from ..auth import current_user
from ..database import connect
from ..ollama import generate_chat
from ..web_search import search_duckduckgo
from ..ollama import requests_web_search

router = APIRouter(tags=["chat"])


class ChatHistoryMessage(BaseModel):
    role: Literal["user", "assistant"]
    content: str = Field(max_length=10_000)


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=10_000)
    history: list[ChatHistoryMessage] = Field(default_factory=list, max_length=30)
    translationLanguage: str | None = Field(default=None, max_length=50)


class CreateChatRequest(BaseModel):
    title: str = Field(default="New chat", min_length=1, max_length=200)


def _utcnow() -> str:
    return datetime.now(timezone.utc).isoformat()


def _utcnow_after(timestamp: str) -> str:
    minimum = datetime.fromisoformat(timestamp) + timedelta(microseconds=1)
    return max(datetime.now(timezone.utc), minimum).isoformat()


def _chat_response(row: Any) -> dict[str, Any]:
    return {
        "id": row["id"],
        "title": row["title"],
        "created_at": row["created_at"],
        "updated_at": row["updated_at"],
    }


@router.post("/chat")
async def chat(
    request: ChatRequest, _user: dict[str, Any] = Depends(current_user)
) -> dict[str, str]:
    context = await search_duckduckgo(request.message) if requests_web_search(request.message) else ""
    return await generate_chat(
        request.message, [entry.model_dump() for entry in request.history],
        request.translationLanguage, context
    )


@router.get("/chats")
def list_chats(
    user: dict[str, Any] = Depends(current_user),
    limit: int = Query(default=50, ge=1, le=100),
    offset: int = Query(default=0, ge=0),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT * FROM chats WHERE user_id = ?
            ORDER BY updated_at DESC, id DESC LIMIT ? OFFSET ?
            """,
            (user["id"], limit, offset),
        ).fetchall()
    return {"chats": [_chat_response(row) for row in rows], "limit": limit, "offset": offset}


@router.post("/chats", status_code=201)
def create_chat(
    request: CreateChatRequest, user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    chat_id, timestamp = str(uuid.uuid4()), _utcnow()
    with connect() as connection:
        connection.execute(
            "INSERT INTO chats(id, user_id, title, created_at, updated_at) VALUES (?, ?, ?, ?, ?)",
            (chat_id, user["id"], request.title.strip(), timestamp, timestamp),
        )
    return {"chat": {"id": chat_id, "title": request.title.strip(),
                     "created_at": timestamp, "updated_at": timestamp}}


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
    context = await search_duckduckgo(request.message) if requests_web_search(request.message) else ""
    answer = await generate_chat(
        request.message, history, request.translationLanguage, context
    )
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
