from __future__ import annotations

import io
import math
import uuid
from collections import OrderedDict
from typing import Any

from fastapi import APIRouter, Depends, File, HTTPException, UploadFile
from pydantic import BaseModel, Field
from pypdf import PdfReader
from pypdf.errors import PdfReadError

from ..auth import current_user
from ..config import settings
from ..ollama import embed_texts, ollama_request
from ..validation import read_upload

router = APIRouter(prefix="/pdf", tags=["pdf"])
_indexes: OrderedDict[str, OrderedDict[str, list[dict[str, Any]]]] = OrderedDict()
_MAX_CHUNKS_PER_DOCUMENT = 100
_MAX_DOCUMENTS_PER_USER = 5
_MAX_INDEXED_USERS = 100


class AskRequest(BaseModel):
    question: str = Field(min_length=1, max_length=4000)
    document_id: str | None = None


def _chunks(text: str, size: int = 900, overlap: int = 120) -> list[str]:
    normalized = " ".join(text.split())
    return [
        normalized[start : start + size]
        for start in range(0, len(normalized), size - overlap)
        if normalized[start : start + size].strip()
    ][:_MAX_CHUNKS_PER_DOCUMENT]


def _cosine(left: list[float], right: list[float]) -> float:
    if len(left) != len(right):
        return -1
    denominator = math.sqrt(sum(x * x for x in left)) * math.sqrt(sum(y * y for y in right))
    return sum(x * y for x, y in zip(left, right)) / denominator if denominator else 0


@router.post("/upload", status_code=201)
async def upload_pdf(
    file: UploadFile = File(...), user: dict[str, Any] = Depends(current_user)
) -> dict[str, Any]:
    data, _ = await read_upload(file, allowed_extensions={".pdf"}, max_bytes=settings.max_pdf_bytes)
    try:
        reader = PdfReader(io.BytesIO(data), strict=True)
        text = "\n".join(page.extract_text() or "" for page in reader.pages[:200])
    except (PdfReadError, ValueError) as exc:
        raise HTTPException(status_code=422, detail="PDF could not be read") from exc
    chunks = _chunks(text)
    if not chunks:
        raise HTTPException(status_code=422, detail="PDF contains no extractable text")
    if len(chunks) > _MAX_CHUNKS_PER_DOCUMENT:
        chunks = chunks[:_MAX_CHUNKS_PER_DOCUMENT]
    embeddings = await embed_texts(chunks)
    owner_index = _indexes.get(user["id"])
    if owner_index is None:
        if len(_indexes) >= _MAX_INDEXED_USERS:
            _indexes.popitem(last=False)
        owner_index = _indexes.setdefault(user["id"], OrderedDict())
    _indexes.move_to_end(user["id"])
    if len(owner_index) >= _MAX_DOCUMENTS_PER_USER:
        owner_index.popitem(last=False)
    document_id = str(uuid.uuid4())
    owner_index[document_id] = [
        {"text": chunk, "embedding": vector} for chunk, vector in zip(chunks, embeddings)
    ]
    return {"document_id": document_id, "chunks": len(chunks), "pages": len(reader.pages)}


@router.post("/ask")
async def ask_pdf(
    request: AskRequest, user: dict[str, Any] = Depends(current_user)
) -> dict[str, str]:
    owner_index = _indexes.get(user["id"], {})
    if user["id"] in _indexes:
        _indexes.move_to_end(user["id"])
    documents = (
        {request.document_id: owner_index[request.document_id]}
        if request.document_id in owner_index
        else owner_index if request.document_id is None else {}
    )
    if not documents:
        raise HTTPException(status_code=404, detail="No indexed PDF found for this session")
    query_vector = (await embed_texts([request.question]))[0]
    ranked = sorted(
        (
            (_cosine(query_vector, item["embedding"]), item["text"])
            for chunks in documents.values() for item in chunks
        ),
        reverse=True,
    )[:5]
    context = "\n\n".join(text for _, text in ranked)
    result = await ollama_request(
        "/api/chat",
        {
            "model": settings.ollama_general_model,
            "stream": False,
            "messages": [
                {"role": "system", "content": "Answer using only the supplied PDF excerpts. "
                 "If they do not contain the answer, say so."},
                {"role": "user", "content": f"PDF excerpts:\n{context}\n\nQuestion: {request.question}"},
            ],
        },
    )
    answer = result.get("message", {}).get("content")
    if not isinstance(answer, str):
        raise HTTPException(status_code=502, detail="Ollama returned no answer")
    return {"answer": answer, "document_id": request.document_id or "session"}
