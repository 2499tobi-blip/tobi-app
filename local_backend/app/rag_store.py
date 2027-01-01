from __future__ import annotations

import json
import math
import re
import time
import uuid
from collections import Counter
from pathlib import Path, PurePath
from typing import Any

from fastapi import HTTPException

from . import config as app_config

_AR_DIACRITICS_RE = re.compile(r"[\u064B-\u065F\u0670\u0640]")
_TOKEN_RE = re.compile(r"[A-Za-z0-9\u0600-\u06FF_]+")
_SENTENCE_SPLIT_RE = re.compile(r"(?<=[.!؟?\n])\s+")
_MAX_CHUNKS_PER_DOC = 1200
_MAX_DOCS_PER_USER = 30
_MAX_RAW_CHARS = 1_200_000
_MAX_RAG_PDF_PAGES = 600

_STOPWORDS = frozenset(
    {
        "في", "من", "الى", "على", "عن", "مع", "هذا", "هذه", "ذلك", "تلك",
        "التي", "الذي", "الذين", "اللذين", "كان", "كانت", "يكون", "او", "ام",
        "ثم", "لا", "ما", "لم", "لن", "ان", "إن", "أن", "هو", "هي", "هم",
        "هن", "نحن", "انا", "انت", "كما", "لكن", "بل", "كل", "بعض", "غير",
        "the", "and", "for", "that", "this", "with", "from", "are", "was",
        "were", "been", "have", "has", "had", "not", "but", "into", "about",
        "what", "when", "where", "which", "how", "why", "your", "their",
    }
)


def _normalize_token(word: str) -> str:
    cleaned = _AR_DIACRITICS_RE.sub("", word.strip().lower())
    cleaned = (
        cleaned.replace("أ", "ا")
        .replace("إ", "ا")
        .replace("آ", "ا")
        .replace("ة", "ه")
        .replace("ى", "ي")
    )
    if len(cleaned) > 4 and cleaned.startswith("ال"):
        cleaned = cleaned[2:]
    return cleaned


def tokenize_text(text: str) -> list[str]:
    tokens: list[str] = []
    for raw in _TOKEN_RE.findall(text or ""):
        norm = _normalize_token(raw)
        if len(norm) >= 2 and norm not in _STOPWORDS:
            tokens.append(norm)
    return tokens


def chunk_document_text(
    text: str,
    *,
    chunk_size: int = 680,
    overlap: int = 110,
) -> list[dict[str, Any]]:
    cleaned = (text or "").replace("\r\n", "\n").replace("\r", "\n").strip()
    if not cleaned:
        return []
    cleaned = cleaned[:_MAX_RAW_CHARS]
    paragraphs = [p.strip() for p in re.split(r"\n{2,}", cleaned) if p.strip()]
    chunks: list[dict[str, Any]] = []
    current = ""
    current_label = ""
    marker_re = re.compile(r"^\[((?:صفحة|Slide)\s*\d+)\]", re.IGNORECASE)

    def _flush(raw_chunk: str) -> None:
        text_val = raw_chunk.strip()
        if len(text_val) < 12:
            return
        chunks.append(
            {
                "id": len(chunks) + 1,
                "label": current_label or f"مقطع {len(chunks) + 1}",
                "text": text_val,
                "tokens": tokenize_text(text_val),
            }
        )

    for para in paragraphs:
        m = marker_re.match(para)
        if m:
            if current:
                _flush(current)
                current = ""
            current_label = m.group(1)
        if len(para) > chunk_size * 1.4:
            sentences = [s.strip() for s in _SENTENCE_SPLIT_RE.split(para) if s.strip()]
            for sent in sentences:
                if len(current) + len(sent) + 1 <= chunk_size:
                    current = f"{current} {sent}".strip()
                else:
                    if current:
                        _flush(current)
                        tail = current[-overlap:] if overlap > 0 else ""
                        current = f"{tail} {sent}".strip()
                    else:
                        for i in range(0, len(sent), chunk_size - overlap):
                            _flush(sent[i : i + chunk_size])
                            if len(chunks) >= _MAX_CHUNKS_PER_DOC:
                                return chunks
                        current = ""
                if len(chunks) >= _MAX_CHUNKS_PER_DOC:
                    return chunks
        elif len(current) + len(para) + 2 <= chunk_size:
            current = f"{current}\n\n{para}".strip()
        else:
            if current:
                _flush(current)
                tail = current[-overlap:] if overlap > 0 else ""
                current = f"{tail}\n{para}".strip()
            else:
                current = para
        if len(chunks) >= _MAX_CHUNKS_PER_DOC:
            return chunks

    if current and len(chunks) < _MAX_CHUNKS_PER_DOC:
        _flush(current)
    return chunks


def _safe_id(raw: str) -> str:
    cleaned = re.sub(r"[^A-Za-z0-9_-]+", "_", (raw or "").strip()).strip("_")
    return cleaned[:80] or "default"


def _user_rag_dir(user_id: str) -> Path:
    base = app_config.settings.data_dir / "rag" / _safe_id(user_id)
    base.mkdir(parents=True, exist_ok=True)
    return base


def _doc_path(user_id: str, doc_id: str) -> Path:
    return _user_rag_dir(user_id) / f"{_safe_id(doc_id)}.json"


def _public_doc_meta(doc: dict[str, Any]) -> dict[str, Any]:
    chunks = doc.get("chunks") or []
    preview = str(chunks[0].get("text") or "")[:220] if chunks else ""
    return {
        "doc_id": doc.get("doc_id", ""),
        "filename": doc.get("filename", ""),
        "format": doc.get("format", "file"),
        "chunk_count": len(chunks),
        "char_count": int(doc.get("char_count") or 0),
        "created_at": float(doc.get("created_at") or 0),
        "preview": preview,
    }


def _strip_html(text: str) -> str:
    cleaned = re.sub(r"<(script|style)[^>]*>.*?</\1>", " ", text, flags=re.I | re.S)
    cleaned = re.sub(r"<[^>]+>", " ", cleaned)
    return re.sub(r"\s+", " ", cleaned).strip()


def _read_pdf_for_rag(
    *,
    filename: str,
    file_path: Path | None = None,
    data: bytes | None = None,
) -> str:
    """Memory-friendly PDF extractor for large RAG files (up to 600 pages / 1.2M chars)."""
    import io
    from pypdf import PdfReader
    from pypdf.errors import PdfReadError

    source: Any = str(file_path) if file_path is not None else io.BytesIO(data or b"")
    try:
        reader = PdfReader(source, strict=False)
        if reader.is_encrypted:
            raise HTTPException(
                status_code=422,
                detail="ملف PDF محمي بكلمة مرور ولا يمكن قراءته.",
            )
        pages_text: list[str] = []
        total_chars = 0
        total_pages = len(reader.pages)
        for idx, page in enumerate(reader.pages[:_MAX_RAG_PDF_PAGES], start=1):
            try:
                extracted = (page.extract_text() or "").strip()
            except Exception:
                extracted = ""
            if extracted:
                section = f"[صفحة {idx}]\n{extracted}"
                pages_text.append(section)
                total_chars += len(section) + 2
                if total_chars >= _MAX_RAW_CHARS:
                    break
        joined = "\n\n".join(pages_text).strip()
        if not joined:
            return (
                f"[ملف PDF يضم {total_pages} صفحة ({filename}) بدون نص رقمي محدد — "
                "يحتمل أنه ممسوح ضوئياً كصور.]"
            )
        return joined[:_MAX_RAW_CHARS]
    except HTTPException:
        raise
    except (PdfReadError, ValueError, KeyError, IndexError) as exc:
        raise HTTPException(status_code=422, detail="تعذر فك وقراءة ملف PDF.") from exc


async def extract_text_for_rag(
    filename: str,
    data: bytes | None = None,
    *,
    file_path: Path | None = None,
) -> tuple[str, str]:
    """Extracts text from any supported format (up to 100MB, streaming PDFs from disk when available)."""
    from .routes import documents as doc_routes

    ext = PurePath(filename or "document.txt").suffix.lower()
    if ext == ".pdf":
        return "pdf", _read_pdf_for_rag(
            filename=filename, file_path=file_path, data=data
        )
    if ext == ".pptx" and file_path is not None:
        try:
            return "presentation", (
                doc_routes._read_pptx(str(file_path)).strip() or "[عرض PowerPoint فارغ]"
            )[:_MAX_RAW_CHARS]
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(
                status_code=422,
                detail="تعذر قراءة ملف PowerPoint (.pptx) — تأكد أنه غير تالف أو محمي بكلمة مرور.",
            ) from exc
    if data is None and file_path is not None:
        data = file_path.read_bytes()
    raw_bytes = data or b""
    if ext in {".html", ".htm"}:
        raw = raw_bytes.decode("utf-8-sig", errors="replace")
        return "html", _strip_html(raw)[:_MAX_RAW_CHARS]
    if ext == ".pptx":
        try:
            source = str(file_path) if file_path is not None else raw_bytes
            return "presentation", (
                doc_routes._read_pptx(source).strip() or "[عرض PowerPoint فارغ]"
            )[:_MAX_RAW_CHARS]
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(
                status_code=422,
                detail="تعذر قراءة ملف PowerPoint (.pptx) — تأكد أنه غير تالف أو محمي بكلمة مرور.",
            ) from exc
    if ext == ".docx":
        try:
            return "docx", (
                doc_routes._read_docx(raw_bytes).strip() or "[مستند Word فارغ]"
            )[:_MAX_RAW_CHARS]
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(
                status_code=422,
                detail="تعذر قراءة ملف Word (.docx) — تأكد أنه غير تالف أو محمي بكلمة مرور.",
            ) from exc
    if ext in {".xlsx", ".xlsm"}:
        try:
            return "spreadsheet", (
                doc_routes._read_xlsx(raw_bytes).strip() or "[ملف Excel فارغ]"
            )[:_MAX_RAW_CHARS]
        except HTTPException:
            raise
        except Exception as exc:
            raise HTTPException(
                status_code=422,
                detail="تعذر قراءة ملف Excel — تأكد أنه غير تالف أو محمي بكلمة مرور.",
            ) from exc
    if ext in {".csv", ".tsv"}:
        fmt, text = await doc_routes._extract_any_file(filename, raw_bytes, ext)
        return fmt, text[:_MAX_RAW_CHARS]
    if ext == ".zip":
        return "archive", doc_routes._read_zip(raw_bytes)[:_MAX_RAW_CHARS]
    if ext in doc_routes._IMAGE_EXTENSIONS:
        return "image", doc_routes._read_image_summary(filename, raw_bytes)
    if ext in doc_routes._AUDIO_EXTENSIONS:
        fmt, text = await doc_routes._extract_any_file(filename, raw_bytes, ext)
        return fmt, text[:_MAX_RAW_CHARS]
    text = doc_routes._decode_text_or_binary_summary(filename, raw_bytes, ext)
    return (ext.lstrip(".") or "text"), text[:_MAX_RAW_CHARS]


def save_rag_document(
    *,
    user_id: str,
    filename: str,
    file_format: str,
    extracted_text: str,
) -> dict[str, Any]:
    chunks = chunk_document_text(extracted_text)
    if not chunks:
        raise HTTPException(
            status_code=422,
            detail="تعذر استخراج نص كافٍ من هذا الملف لبناء فهرس الأسئلة والمراجعة.",
        )
    doc_dir = _user_rag_dir(user_id)
    existing = sorted(doc_dir.glob("*.json"), key=lambda p: p.stat().st_mtime)
    while len(existing) >= _MAX_DOCS_PER_USER:
        oldest = existing.pop(0)
        try:
            oldest.unlink()
        except OSError:
            pass

    doc_id = uuid.uuid4().hex[:14]
    record = {
        "doc_id": doc_id,
        "user_id": user_id,
        "filename": filename or "study_file",
        "format": file_format or "file",
        "char_count": len(extracted_text),
        "created_at": time.time(),
        "chunks": chunks,
    }
    _doc_path(user_id, doc_id).write_text(
        json.dumps(record, ensure_ascii=False),
        encoding="utf-8",
    )
    return _public_doc_meta(record)


def list_rag_documents(user_id: str) -> list[dict[str, Any]]:
    doc_dir = _user_rag_dir(user_id)
    items: list[dict[str, Any]] = []
    for path in doc_dir.glob("*.json"):
        try:
            raw = json.loads(path.read_text(encoding="utf-8"))
            if isinstance(raw, dict):
                items.append(_public_doc_meta(raw))
        except (OSError, json.JSONDecodeError):
            continue
    items.sort(key=lambda d: d.get("created_at", 0), reverse=True)
    return items


def load_rag_document(user_id: str, doc_id: str) -> dict[str, Any] | None:
    if not doc_id or not doc_id.strip():
        return None
    if doc_id.strip().startswith("cur_"):
        from .curriculum_store import load_curriculum_rag_document

        return load_curriculum_rag_document(doc_id.strip())
    path = _doc_path(user_id, doc_id)
    if not path.is_file():
        return None
    try:
        raw = json.loads(path.read_text(encoding="utf-8"))
        return raw if isinstance(raw, dict) else None
    except (OSError, json.JSONDecodeError):
        return None


def delete_rag_document(user_id: str, doc_id: str) -> bool:
    path = _doc_path(user_id, doc_id)
    if not path.is_file():
        return False
    try:
        path.unlink()
        return True
    except OSError:
        return False


def retrieve_rag_context(
    *,
    user_id: str,
    doc_id: str,
    query: str,
    top_k: int = 6,
    spread_for_exam: bool = False,
) -> tuple[dict[str, Any] | None, list[dict[str, Any]], str]:
    """Ranks chunks using hybrid BM25 + even sampling for whole-document exams."""
    doc = load_rag_document(user_id, doc_id)
    if doc is None:
        return None, [], ""
    chunks: list[dict[str, Any]] = list(doc.get("chunks") or [])
    if not chunks:
        return _public_doc_meta(doc), [], ""

    n_docs = len(chunks)
    if n_docs <= top_k:
        selected = chunks
    else:
        q_tokens = tokenize_text(query)
        avgdl = (
            sum(len(c.get("tokens") or []) for c in chunks) / max(n_docs, 1)
        ) or 1.0
        df: Counter[str] = Counter()
        for ch in chunks:
            df.update(set(ch.get("tokens") or []))

        scored: list[tuple[float, int, dict[str, Any]]] = []
        for idx, ch in enumerate(chunks):
            c_tokens = ch.get("tokens") or []
            tf = Counter(c_tokens)
            dl = len(c_tokens) or 1
            score = 0.0
            for tok in q_tokens:
                freq = tf.get(tok, 0)
                if freq <= 0:
                    continue
                idf = math.log(1.0 + (n_docs - df[tok] + 0.5) / (df[tok] + 0.5))
                denom = freq + 1.5 * (1.0 - 0.75 + 0.75 * (dl / avgdl))
                score += idf * ((freq * 2.5) / denom)
            scored.append((score, idx, ch))

        ranked = sorted(scored, key=lambda x: (-x[0], x[1]))
        if spread_for_exam or ranked[0][0] <= 0.0:
            # Mix top matches with evenly spaced sections so exams cover the whole file.
            chosen_indices: list[int] = []
            for s, idx, _ in ranked[: max(2, top_k // 2)]:
                if s > 0 and idx not in chosen_indices:
                    chosen_indices.append(idx)
            step = max(1, (n_docs - 1) // max(1, top_k - 1))
            for pos in range(0, n_docs, step):
                if len(chosen_indices) >= top_k:
                    break
                if pos not in chosen_indices:
                    chosen_indices.append(pos)
            for _, idx, _ in ranked:
                if len(chosen_indices) >= top_k:
                    break
                if idx not in chosen_indices:
                    chosen_indices.append(idx)
            chosen_indices.sort()
            selected = [chunks[i] for i in chosen_indices[:top_k]]
        else:
            selected = [item[2] for item in ranked[:top_k]]

    formatted_lines = [
        f"[المصدر: {doc.get('filename', '')} — {ch.get('label', f'مقطع {ch.get('id', i+1)}')}]\n{ch.get('text', '')}"
        for i, ch in enumerate(selected)
    ]
    return _public_doc_meta(doc), selected, "\n\n---\n\n".join(formatted_lines)


def _extract_meaningful_sentences(chunks: list[dict[str, Any]], limit: int = 24) -> list[tuple[str, str]]:
    sentences: list[tuple[str, str]] = []
    seen: set[str] = set()
    for ch in chunks:
        label = str(ch.get("label") or "مقطع")
        raw = re.sub(r"\s+", " ", str(ch.get("text") or "")).strip()
        for part in _SENTENCE_SPLIT_RE.split(raw):
            clean = re.sub(r"^\[[^\]]+\]\s*", "", part).strip(" -•*\t")
            if 28 <= len(clean) <= 260:
                key = clean[:40].lower()
                if key not in seen:
                    seen.add(key)
                    sentences.append((label, clean))
            if len(sentences) >= limit:
                return sentences
    return sentences


def build_rag_fallback_flashcards(
    *,
    filename: str,
    chunks: list[dict[str, Any]],
    count: int,
) -> list[dict[str, Any]]:
    sents = _extract_meaningful_sentences(chunks, limit=max(count * 2, 16))
    if not sents:
        return []
    cards: list[dict[str, Any]] = []
    for idx in range(1, count + 1):
        label, sent = sents[(idx - 1) % len(sents)]
        words = sent.split()
        anchor = " ".join(words[: min(6, len(words))])
        cards.append(
            {
                "id": idx,
                "front_ar": f"استرجع المعلومة الواردة في «{filename}» ({label}) حول: «{anchor}...»",
                "expression": "",
                "back_ar": sent,
                "tip_ar": f"راجع {label} في ملف «{filename}» لتثبيت النص والمفهوم بدقة.",
            }
        )
    return cards


def build_rag_fallback_quiz(
    *,
    filename: str,
    chunks: list[dict[str, Any]],
    count: int,
) -> list[dict[str, Any]]:
    sents = _extract_meaningful_sentences(chunks, limit=max(count * 2, 18))
    if not sents:
        return []
    questions: list[dict[str, Any]] = []
    for idx in range(1, count + 1):
        label, sent = sents[(idx - 1) % len(sents)]
        snippet = sent[:120].rstrip()
        if idx % 2 == 0:
            questions.append(
                {
                    "id": idx,
                    "type": "tf",
                    "skill_tag": label,
                    "question_ar": f"وفقاً لما ورد في ملف «{filename}» ({label}): {snippet}",
                    "expression": "",
                    "options": ["صحيح", "خطأ"],
                    "correct_index": 0,
                    "explanation_ar": f"العبارة صحيحة ومستخرجة من {label}: {sent}",
                }
            )
        else:
            other_sents = [s[1][:90].rstrip() for s in sents if s[1] != sent]
            distractors = other_sents[:3]
            while len(distractors) < 3:
                distractors.append("معلومة غير واردة في هذا المقطع من الملف")
            opts = [snippet, *distractors[:3]]
            rotate = (idx - 1) % len(opts)
            rotated = opts[rotate:] + opts[:rotate]
            correct_idx = rotated.index(snippet)
            questions.append(
                {
                    "id": idx,
                    "type": "mcq",
                    "skill_tag": label,
                    "question_ar": f"أي العبارات التالية وردت فعلياً في {label} من ملف «{filename}»؟",
                    "expression": "",
                    "options": rotated,
                    "correct_index": correct_idx,
                    "explanation_ar": f"الإجابة الصحيحة مستندة مباشرة إلى {label}: {sent}",
                }
            )
    return questions
