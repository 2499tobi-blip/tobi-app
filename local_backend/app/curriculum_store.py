from __future__ import annotations

import gzip
import json
from functools import lru_cache
from pathlib import Path
from typing import Any

from . import rag_store

DATA_DIR = Path(__file__).resolve().parent / "data"
CATALOG_PATH = DATA_DIR / "sudan_primary_curriculum.json"
RAG_GZ_PATH = DATA_DIR / "sudan_primary_rag.json.gz"
DOWNLOAD_BASE = Path(__file__).resolve().parents[2] / "curriculum_downloads"
BASIC_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_basic"
SECONDARY_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_secondary"
LOCAL_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_primary"

_CATALOG_CACHE: dict[str, Any] | None = None
_CATALOG_MTIME: float = -1.0
_RAG_CACHE: dict[str, dict[str, Any]] | None = None
_RAG_MTIME: float = -1.0


def _load_catalog_raw() -> dict[str, Any]:
    global _CATALOG_CACHE, _CATALOG_MTIME
    if not CATALOG_PATH.is_file():
        return {
            "source_url": "",
            "total_grades": 0,
            "total_subjects": 0,
            "total_items": 0,
            "downloaded_count": 0,
            "indexed_rag_count": 0,
            "grades": [],
        }
    mtime = CATALOG_PATH.stat().st_mtime
    if _CATALOG_CACHE is None or mtime != _CATALOG_MTIME:
        _CATALOG_CACHE = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
        _CATALOG_MTIME = mtime
    return _CATALOG_CACHE


def _load_rag_raw() -> dict[str, dict[str, Any]]:
    global _RAG_CACHE, _RAG_MTIME
    if not RAG_GZ_PATH.is_file():
        return {}
    mtime = RAG_GZ_PATH.stat().st_mtime
    if _RAG_CACHE is None or mtime != _RAG_MTIME:
        raw_bytes = gzip.decompress(RAG_GZ_PATH.read_bytes())
        parsed = json.loads(raw_bytes.decode("utf-8"))
        _RAG_CACHE = parsed if isinstance(parsed, dict) else {}
        _RAG_MTIME = mtime
    return _RAG_CACHE


def _public_item(item: dict[str, Any]) -> dict[str, Any]:
    # Never expose internal server filesystem paths to API clients.
    return {k: v for k, v in item.items() if k != "local_rel_path"}


def _filter_stage_grades(
    raw_grades: list[dict[str, Any]],
    *,
    grade: int | None = None,
    subject_id: str | None = None,
    kind: str | None = None,
    q: str | None = None,
) -> tuple[list[dict[str, Any]], int, int]:
    norm_subject = (subject_id or "").strip().lower()
    norm_kind = (kind or "").strip().lower()
    norm_q = (q or "").strip().lower()

    filtered_grades: list[dict[str, Any]] = []
    total_subjects = 0
    total_items = 0

    for g in raw_grades:
        if grade is not None and int(g.get("grade") or 0) != grade:
            continue
        filtered_subjects: list[dict[str, Any]] = []
        for s in g.get("subjects") or []:
            if norm_subject and str(s.get("id") or "").lower() != norm_subject:
                continue
            matched_items: list[dict[str, Any]] = []
            for it in s.get("items") or []:
                if (
                    norm_kind
                    and norm_kind != "all"
                    and str(it.get("kind") or "").lower() != norm_kind
                ):
                    continue
                if norm_q:
                    hay = " ".join(
                        [
                            str(it.get("title") or ""),
                            str(it.get("subject_label") or ""),
                            str(it.get("grade_label") or ""),
                            " ".join(str(t) for t in (it.get("topics") or [])),
                        ]
                    ).lower()
                    if norm_q not in hay:
                        continue
                matched_items.append(_public_item(it))
            if matched_items:
                filtered_subjects.append(
                    {
                        "id": s.get("id", ""),
                        "label": s.get("label", ""),
                        "item_count": len(matched_items),
                        "items": matched_items,
                    }
                )
        if filtered_subjects:
            grade_item_count = sum(s["item_count"] for s in filtered_subjects)
            total_subjects += len(filtered_subjects)
            total_items += grade_item_count
            filtered_grades.append(
                {
                    "grade": g.get("grade"),
                    "label": g.get("label", ""),
                    "subject_count": len(filtered_subjects),
                    "item_count": grade_item_count,
                    "subjects": filtered_subjects,
                }
            )
    return filtered_grades, total_subjects, total_items


def get_sudan_primary_catalog(
    *,
    grade: int | None = None,
    subject_id: str | None = None,
    kind: str | None = None,
    q: str | None = None,
) -> dict[str, Any]:
    raw = _load_catalog_raw()
    filtered_grades, total_subjects, total_items = _filter_stage_grades(
        raw.get("grades") or [],
        grade=grade,
        subject_id=subject_id,
        kind=kind,
        q=q,
    )
    return {
        "generated_at": raw.get("generated_at", ""),
        "source_url": raw.get("source_url", ""),
        "total_grades": len(filtered_grades),
        "total_subjects": total_subjects,
        "total_items": total_items,
        "downloaded_count": raw.get("downloaded_count", 0),
        "indexed_rag_count": raw.get("indexed_rag_count", 0),
        "grades": filtered_grades,
    }


def get_sudan_secondary_catalog(
    *,
    grade: int | None = None,
    subject_id: str | None = None,
    kind: str | None = None,
    q: str | None = None,
) -> dict[str, Any]:
    raw = _load_catalog_raw()
    filtered_grades, total_subjects, total_items = _filter_stage_grades(
        raw.get("secondary_grades") or [],
        grade=grade,
        subject_id=subject_id,
        kind=kind,
        q=q,
    )
    return {
        "generated_at": raw.get("generated_at", ""),
        "source_url": raw.get("source_url", ""),
        "total_grades": len(filtered_grades),
        "total_subjects": total_subjects,
        "total_items": total_items,
        "downloaded_count": raw.get("secondary_downloaded_count", 0),
        "indexed_rag_count": raw.get("secondary_indexed_rag_count", 0),
        "grades": filtered_grades,
    }


def get_sudan_full_catalog(
    *,
    stage: str = "all",
    grade: int | None = None,
    subject_id: str | None = None,
    kind: str | None = None,
    q: str | None = None,
) -> dict[str, Any]:
    clean_stage = (stage or "all").strip().lower()
    if clean_stage == "primary":
        return get_sudan_primary_catalog(
            grade=grade, subject_id=subject_id, kind=kind, q=q
        )
    if clean_stage == "secondary":
        res = get_sudan_secondary_catalog(
            grade=grade, subject_id=subject_id, kind=kind, q=q
        )
        return {
            "generated_at": res["generated_at"],
            "source_url": res["source_url"],
            "total_grades": 0,
            "total_subjects": 0,
            "total_items": 0,
            "downloaded_count": 0,
            "indexed_rag_count": 0,
            "grades": [],
            "secondary_total_grades": res["total_grades"],
            "secondary_total_subjects": res["total_subjects"],
            "secondary_total_items": res["total_items"],
            "secondary_downloaded_count": res["downloaded_count"],
            "secondary_indexed_rag_count": res["indexed_rag_count"],
            "secondary_grades": res["grades"],
        }

    p = get_sudan_primary_catalog(
        grade=grade, subject_id=subject_id, kind=kind, q=q
    )
    s = get_sudan_secondary_catalog(
        grade=grade, subject_id=subject_id, kind=kind, q=q
    )
    return {
        **p,
        "secondary_total_grades": s["total_grades"],
        "secondary_total_subjects": s["total_subjects"],
        "secondary_total_items": s["total_items"],
        "secondary_downloaded_count": s["downloaded_count"],
        "secondary_indexed_rag_count": s["indexed_rag_count"],
        "secondary_grades": s["grades"],
    }


def _find_raw_item(item_id: str) -> dict[str, Any] | None:
    clean_id = (item_id or "").strip()
    if clean_id.startswith("cur_"):
        clean_id = clean_id[4:]
    if not clean_id:
        return None
    raw = _load_catalog_raw()
    for section_key in ("grades", "secondary_grades"):
        for g in raw.get(section_key) or []:
            for s in g.get("subjects") or []:
                for it in s.get("items") or []:
                    if it.get("id") == clean_id:
                        return it
    return None


def get_curriculum_item(item_id: str) -> dict[str, Any] | None:
    it = _find_raw_item(item_id)
    return _public_item(it) if it is not None else None


def resolve_local_pdf_path(item_id: str) -> Path | None:
    it = _find_raw_item(item_id)
    if it is None:
        return None
    rel = str(it.get("local_rel_path") or "").strip()
    if not rel:
        return None
    stage = str(it.get("stage") or "primary").strip().lower()
    roots = (
        (SECONDARY_DOWNLOAD_ROOT, LOCAL_DOWNLOAD_ROOT, BASIC_DOWNLOAD_ROOT)
        if stage == "secondary"
        else (BASIC_DOWNLOAD_ROOT, LOCAL_DOWNLOAD_ROOT, SECONDARY_DOWNLOAD_ROOT)
    )
    for base in roots:
        try:
            base_resolved = base.resolve()
            candidate = (base_resolved / rel).resolve()
            if not candidate.is_relative_to(base_resolved):
                continue
            if candidate.is_file():
                return candidate
        except OSError:
            continue
    return None


@lru_cache(maxsize=24)
def _tokenized_rag_doc_cached(doc_id: str, mtime_key: float) -> dict[str, Any] | None:
    del mtime_key  # part of cache key only
    rag_map = _load_rag_raw()
    entry = rag_map.get(doc_id)
    if entry is None:
        return None
    chunks = []
    for ch in entry.get("chunks") or []:
        txt = str(ch.get("text") or "")
        chunks.append(
            {
                "id": ch.get("id", len(chunks) + 1),
                "label": ch.get("label", f"مقطع {len(chunks) + 1}"),
                "text": txt,
                "tokens": rag_store.tokenize_text(txt),
            }
        )
    return {
        "doc_id": entry.get("doc_id", doc_id),
        "filename": entry.get("filename", f"{doc_id}.pdf"),
        "format": entry.get("format", "pdf"),
        "char_count": int(entry.get("char_count") or 0),
        "created_at": 0.0,
        "chunks": chunks,
    }


def load_curriculum_rag_document(doc_id: str) -> dict[str, Any] | None:
    clean_id = (doc_id or "").strip()
    if not clean_id:
        return None
    if not clean_id.startswith("cur_"):
        clean_id = f"cur_{clean_id}"
    mtime_key = RAG_GZ_PATH.stat().st_mtime if RAG_GZ_PATH.is_file() else 0.0
    return _tokenized_rag_doc_cached(clean_id, mtime_key)


def get_curriculum_item_excerpts(item_id: str, limit: int = 2) -> list[dict[str, str]]:
    doc = load_curriculum_rag_document(item_id)
    if doc is None:
        return []
    out: list[dict[str, str]] = []
    for ch in (doc.get("chunks") or [])[:limit]:
        out.append(
            {
                "label": str(ch.get("label") or ""),
                "text": str(ch.get("text") or "")[:500],
            }
        )
    return out
