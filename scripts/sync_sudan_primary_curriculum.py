#!/usr/bin/env python3
"""Downloads and indexes all Sudanese Primary (Grades 1-6) curriculum files
from https://www.almualm.com/%D8%A7%D9%84%D9%85%D9%86%D9%87%D8%AC-%D8%A7%D9%84%D8%B3%D9%88%D8%AF%D8%A7%D9%86%D9%8A.

Outputs:
  - curriculum_downloads/sudan_primary/grade_{g}/{subject_slug}/{item_id}.pdf  (gitignored raw PDFs)
  - local_backend/app/data/sudan_primary_curriculum.json
  - assets/curriculum/sudan_primary_catalog.json
  - local_backend/app/data/sudan_primary_rag.json.gz
"""

from __future__ import annotations

import asyncio
import concurrent.futures
import datetime as dt
import gzip
import hashlib
import html as htmllib
import json
import re
import sys
import threading
import time
import unicodedata
from pathlib import Path
from typing import Any
from urllib.parse import quote, unquote, urlparse, urlsplit, urlunsplit

import httpx
from pypdf import PdfReader

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "local_backend"))

from app.rag_store import chunk_document_text  # noqa: E402

SOURCE_URL = "https://www.almualm.com/%D8%A7%D9%84%D9%85%D9%86%D9%87%D8%AC-%D8%A7%D9%84%D8%B3%D9%88%D8%AF%D8%A7%D9%86%D9%8A"
DOWNLOAD_ROOT = ROOT / "curriculum_downloads" / "sudan_primary"
BACKEND_CATALOG_PATH = ROOT / "local_backend" / "app" / "data" / "sudan_primary_curriculum.json"
FLUTTER_CATALOG_PATH = ROOT / "assets" / "curriculum" / "sudan_primary_catalog.json"
FLUTTER_DART_CATALOG_PATH = ROOT / "lib" / "tutor" / "sudan_primary_catalog_data.dart"
BACKEND_RAG_PATH = ROOT / "local_backend" / "app" / "data" / "sudan_primary_rag.json.gz"

GRADES: list[tuple[int, str, str]] = [
    (
        1,
        "الصف الأول الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s1",
    ),
    (
        2,
        "الصف الثاني الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s2",
    ),
    (
        3,
        "الصف الثالث الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s3",
    ),
    (
        4,
        "الصف الرابع الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s4",
    ),
    (
        5,
        "الصف الخامس الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/%d8%a7%d9%84%d8%b5%d9%81-%d8%a7%d9%84%d8%ae%d8%a7%d9%85%d8%b3-%d8%a7%d9%84%d8%a7%d8%b3%d8%a7%d8%b3%d9%8a",
    ),
    (
        6,
        "الصف السادس الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s6",
    ),
]

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "ar,en-US;q=0.9,en;q=0.8",
}

MAX_PAGES_PER_PDF = 250
MAX_CHARS_PER_BOOK = 80_000
MAX_CHUNKS_PER_BOOK = 110
MAX_CHUNK_CHARS = 750

_PRESENTATION_RE = re.compile(r"[\uFB50-\uFDFF\uFE70-\uFEFF]")
_AR_CHAR_RE = re.compile(r"[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]")
_DRIVE_ID_PATTERNS = [
    re.compile(r"drive\.google\.com/file/d/([A-Za-z0-9_-]{18,})"),
    re.compile(r"drive\.usercontent\.google\.com/[^\s\"'<>]*?[?&]id=([A-Za-z0-9_-]{18,})"),
    re.compile(r"drive\.google\.com/uc\?[^\s\"'<>]*?id=([A-Za-z0-9_-]{18,})"),
    re.compile(r"drive\.google\.com/open\?[^\s\"'<>]*?id=([A-Za-z0-9_-]{18,})"),
]
_WP_PDF_RE = re.compile(
    r"https?://www\.almualm\.com/wp-content/uploads/[^\s\"'<>#?]+\.pdf",
    re.IGNORECASE,
)
_TOPIC_RE = re.compile(
    r"^\s*((?:الوحدة|الدرس|الفصل|Unit|Chapter|Lesson)\s+[^\n:]{2,55})",
    re.IGNORECASE | re.MULTILINE,
)


def _subject_slug(label: str) -> str:
    clean = label.strip()
    mapping = [
        ("عربي", "arabic"),
        ("رياضيات", "math"),
        ("إنجليز", "english"),
        ("انجليز", "english"),
        ("إسلامي", "islamic"),
        ("اسلامي", "islamic"),
        ("علوم", "science"),
        ("تاريخ", "history"),
        ("جغرافيا", "geography"),
        ("تكنولوجيا", "ict"),
        ("فنية", "art"),
        ("فنيه", "art"),
    ]
    for key, slug in mapping:
        if key in clean:
            return slug
    h = hashlib.md5(clean.encode("utf-8")).hexdigest()[:6]
    return f"subj_{h}"


def _clean_title(raw: str) -> str:
    title = re.sub(r"\s+", " ", htmllib.unescape(raw or "")).strip()
    # Deduplicate repeated card prefixes like "كتاب كتاب ", "اختبار امتحان ", "اوراق اوراق "
    title = re.sub(r"^كتاب\s+كتاب\s+", "كتاب ", title)
    title = re.sub(r"^اختبار\s+امتحان\s+", "امتحان ", title)
    title = re.sub(r"^اوراق\s+اوراق\s+", "أوراق ", title)
    title = re.sub(r"^أوراق\s+أوراق\s+", "أوراق ", title)
    title = re.sub(r"^ملخص\s+ملخص\s+", "ملخص ", title)
    title = re.sub(r"^حل\s+حل\s+", "حل ", title)
    title = re.sub(r"^دليل\s+دليل\s+", "دليل ", title)
    title = re.sub(r"\s*pdf\s*$", "", title, flags=re.IGNORECASE).strip()
    return title


def _classify_kind(title: str) -> str:
    t = title.lower()
    if any(k in t for k in ("حل كتاب", "محلول", "حلول", "إجابات", "اجابات", "اجابه", "إجابة")):
        return "solution"
    if any(k in t for k in ("امتحان", "اختبار", "نموذج")):
        return "exam"
    if any(k in t for k in ("ملخص", "مذكرة", "اوراق", "أوراق", "ورقة عمل", "مراجعة")):
        return "summary"
    return "book"


def _encode_url_safely(url: str) -> str:
    parts = urlsplit(url)
    path = quote(unquote(parts.path), safe="/-._~:@!$&'()*+,;=")
    return urlunsplit((parts.scheme, parts.netloc, path, parts.query, ""))


def _make_item_id(grade: int, subject_slug: str, file_key: str) -> str:
    digest = hashlib.sha1(file_key.encode("utf-8")).hexdigest()[:10]
    return f"g{grade}_{subject_slug}_{digest}"


def _extract_pdf_sources_from_html(page_html: str) -> list[dict[str, str]]:
    text = htmllib.unescape(page_html or "")
    # Focus on main/article if available to avoid unrelated sidebar links
    results: list[dict[str, str]] = []
    seen_keys: set[str] = set()

    for pat in _DRIVE_ID_PATTERNS:
        for fid in pat.findall(text):
            key = f"gdrive:{fid}"
            if key in seen_keys:
                continue
            seen_keys.add(key)
            results.append(
                {
                    "file_key": key,
                    "source_type": "gdrive",
                    "gdrive_id": fid,
                    "download_url": f"https://drive.usercontent.google.com/u/0/uc?id={fid}&export=download",
                    "preview_url": f"https://drive.google.com/file/d/{fid}/preview",
                }
            )

    for raw_url in _WP_PDF_RE.findall(text):
        safe_url = _encode_url_safely(raw_url)
        key = f"url:{unquote(safe_url).lower()}"
        if key in seen_keys:
            continue
        seen_keys.add(key)
        results.append(
            {
                "file_key": key,
                "source_type": "direct",
                "download_url": safe_url,
                "preview_url": safe_url,
            }
        )

    return results


def _normalize_extracted_page(text: str) -> str:
    if not text:
        return ""
    ar_chars = len(_AR_CHAR_RE.findall(text))
    pres_chars = len(_PRESENTATION_RE.findall(text))
    is_visual_order = ar_chars >= 12 and (pres_chars / max(ar_chars, 1)) > 0.30
    norm = unicodedata.normalize("NFKC", text)
    if not is_visual_order:
        return re.sub(r"[ \t]+", " ", norm).strip()
    fixed_lines: list[str] = []
    for line in norm.splitlines():
        s = line.strip()
        if not s:
            continue
        if len(re.findall(r"[\u0600-\u06FF]", s)) >= 4 and not re.search(r"[A-Za-z]{4,}", s):
            fixed_lines.append(s[::-1])
        else:
            fixed_lines.append(s)
    return "\n".join(fixed_lines).strip()


def _extract_pdf_text_and_meta(
    pdf_path: Path, *, max_chars: int = MAX_CHARS_PER_BOOK
) -> tuple[int, str, list[str]]:
    reader = PdfReader(str(pdf_path), strict=False)
    num_pages = len(reader.pages)
    if reader.is_encrypted:
        return num_pages, "", []
    pages: list[str] = []
    total_chars = 0
    topics: list[str] = []
    seen_topics: set[str] = set()
    for idx, page in enumerate(reader.pages[:MAX_PAGES_PER_PDF], start=1):
        try:
            raw = (page.extract_text() or "").strip()
        except Exception:
            raw = ""
        if not raw:
            continue
        cleaned = _normalize_extracted_page(raw)
        if not cleaned or len(cleaned) < 10:
            continue
        if len(topics) < 6:
            for match in _TOPIC_RE.findall(cleaned):
                t = re.sub(r"\s+", " ", match).strip(" -.:؛،")
                if 5 <= len(t) <= 60 and t not in seen_topics:
                    seen_topics.add(t)
                    topics.append(t)
                    if len(topics) >= 6:
                        break
        section = f"[صفحة {idx}]\n{cleaned}"
        pages.append(section)
        total_chars += len(section) + 2
        if total_chars >= max_chars:
            break
    joined = "\n\n".join(pages).strip()[:max_chars]
    return num_pages, joined, topics


async def _fetch_text_with_retry(
    client: httpx.AsyncClient, sem: asyncio.Semaphore, url: str
) -> str:
    async with sem:
        for attempt in range(3):
            try:
                r = await client.get(url)
                if r.status_code == 200:
                    return r.text
            except Exception:
                pass
            await asyncio.sleep(0.5 * (attempt + 1))
    return ""


_THREAD_LOCAL = threading.local()
_ALMUALM_SEM = threading.Semaphore(2)


def _get_sync_client() -> httpx.Client:
    client = getattr(_THREAD_LOCAL, "client", None)
    if client is None or client.is_closed:
        client = httpx.Client(
            follow_redirects=True,
            http2=False,
            timeout=httpx.Timeout(connect=20.0, read=180.0, write=30.0, pool=30.0),
            headers=HEADERS,
            limits=httpx.Limits(max_keepalive_connections=4, max_connections=6),
        )
        _THREAD_LOCAL.client = client
    return client


def _reset_sync_client() -> None:
    client = getattr(_THREAD_LOCAL, "client", None)
    if client is not None:
        try:
            client.close()
        except Exception:
            pass
        _THREAD_LOCAL.client = None


def _download_pdf_sync_with_retry(
    item: dict[str, Any],
    dest: Path,
) -> tuple[bool, str]:
    if dest.is_file() and dest.stat().st_size > 1024:
        with dest.open("rb") as f:
            head = f.read(5)
        if head.startswith(b"%PDF"):
            return True, "cached"

    dest.parent.mkdir(parents=True, exist_ok=True)
    part_dest = dest.with_suffix(".pdf.part")
    url = item["download_url"]
    gid = item.get("gdrive_id")
    candidate_urls = [url]
    if gid:
        candidate_urls.extend(
            [
                f"https://drive.usercontent.google.com/download?id={gid}&export=download&confirm=t",
                f"https://drive.google.com/uc?export=download&confirm=t&id={gid}",
            ]
        )
    is_almualm = "almualm.com" in url

    def _stream_to_bytes(client: httpx.Client, target_url: str, *, params: dict[str, str] | None = None) -> tuple[int, bytes]:
        with client.stream(
            "GET",
            target_url,
            params=params,
            timeout=httpx.Timeout(connect=20.0, read=180.0, write=30.0, pool=30.0),
        ) as resp:
            if resp.status_code != 200:
                return resp.status_code, b""
            chunks: list[bytes] = []
            total = 0
            for chunk in resp.iter_bytes(131072):
                chunks.append(chunk)
                total += len(chunk)
                if total > 150 * 1024 * 1024:
                    return 413, b""
            return 200, b"".join(chunks)

    def _write_verified(data: bytes, tag: str) -> tuple[bool, str] | None:
        if data.startswith(b"%PDF") and len(data) > 512:
            part_dest.write_bytes(data)
            part_dest.replace(dest)
            return True, tag
        return None

    def _attempt_once(attempt: int) -> tuple[bool | None, str]:
        target_url = candidate_urls[attempt % len(candidate_urls)]
        try:
            if is_almualm:
                time.sleep(0.25)
            client = _get_sync_client()
            status_code, data = _stream_to_bytes(client, target_url)
            if status_code == 413:
                return False, "too_large"
            if status_code != 200:
                if status_code in {404, 410}:
                    return False, f"http_{status_code}"
                if attempt < 3:
                    time.sleep(1.5 * (attempt + 1))
                    return None, f"retry_{status_code}"
                return False, f"http_{status_code}"

            written = _write_verified(data, "downloaded")
            if written:
                return written

            # Handle Google Drive virus scan confirmation HTML page
            if b"drive.usercontent.google.com" in data or b"confirm=" in data or b"uuid=" in data:
                html_body = data.decode("utf-8", errors="ignore")
                action_m = re.search(r'<form[^>]*action=["\']([^"\']+)["\']', html_body, re.I)
                if action_m:
                    action_url = htmllib.unescape(action_m.group(1))
                    params: dict[str, str] = {}
                    for tag in re.findall(r"<input\b[^>]*>", html_body, re.I):
                        nm = re.search(r'name=["\']([^"\']+)["\']', tag, re.I)
                        vm = re.search(r'value=["\']([^"\']*)["\']', tag, re.I)
                        if nm:
                            params[nm.group(1)] = htmllib.unescape(vm.group(1) if vm else "")
                    if params:
                        s2, d2 = _stream_to_bytes(client, action_url, params=params)
                        if s2 == 200:
                            written = _write_verified(d2, "downloaded_confirm")
                            if written:
                                return written
                confirm_m = re.search(r"confirm=([0-9A-Za-z_-]+)", html_body)
                if confirm_m and gid:
                    c_url = (
                        f"https://drive.usercontent.google.com/download"
                        f"?id={gid}&export=download&confirm={confirm_m.group(1)}"
                    )
                    s2, d2 = _stream_to_bytes(client, c_url)
                    if s2 == 200:
                        written = _write_verified(d2, "downloaded_confirm")
                        if written:
                            return written

            if attempt < 3:
                time.sleep(1.5 * (attempt + 1))
                return None, "retry_not_pdf"
            return False, "not_pdf"
        except Exception as exc:
            _reset_sync_client()
            if attempt < 3:
                time.sleep(2.0 * (attempt + 1))
                return None, f"retry_{type(exc).__name__}"
            return False, type(exc).__name__

    try:
        for attempt in range(4):
            if is_almualm:
                with _ALMUALM_SEM:
                    ok, status = _attempt_once(attempt)
            else:
                ok, status = _attempt_once(attempt)
            if ok is not None:
                return ok, status
        return False, "failed"
    finally:
        if part_dest.exists():
            try:
                part_dest.unlink()
            except OSError:
                pass


def _build_rag_and_save(
    *,
    grades_data: list[dict[str, Any]],
    all_items: list[dict[str, Any]],
    max_chars: int = MAX_CHARS_PER_BOOK,
) -> tuple[int, int, int]:
    rag_map: dict[str, dict[str, Any]] = {}
    indexed_count = 0
    for item in all_items:
        rel = item.get("local_rel_path")
        if not rel:
            item["has_rag"] = False
            item["chunk_count"] = 0
            continue
        pdf_path = DOWNLOAD_ROOT / rel
        if not pdf_path.is_file():
            item["has_rag"] = False
            item["chunk_count"] = 0
            continue
        try:
            num_pages, extracted, topics = _extract_pdf_text_and_meta(
                pdf_path, max_chars=max_chars
            )
            item["pages"] = num_pages
            item["size_mb"] = round(pdf_path.stat().st_size / (1024 * 1024), 2)
            if topics:
                item["topics"] = topics
            if len(extracted) >= 80:
                chunks = chunk_document_text(
                    extracted, chunk_size=MAX_CHUNK_CHARS, overlap=80
                )[:MAX_CHUNKS_PER_BOOK]
                if chunks:
                    compact_chunks = [
                        {"id": c["id"], "label": c["label"], "text": c["text"]}
                        for c in chunks
                    ]
                    rag_doc_id = f"cur_{item['id']}"
                    item["rag_doc_id"] = rag_doc_id
                    item["has_rag"] = True
                    item["chunk_count"] = len(compact_chunks)
                    rag_map[rag_doc_id] = {
                        "doc_id": rag_doc_id,
                        "filename": f"{item['title']}.pdf",
                        "format": "pdf",
                        "char_count": len(extracted),
                        "grade": item["grade"],
                        "grade_label": item["grade_label"],
                        "subject_label": item["subject_label"],
                        "title": item["title"],
                        "chunks": compact_chunks,
                    }
                    indexed_count += 1
                    continue
        except Exception as exc:
            print(f"  [WARN] PDF parse failed for {item['id']}: {exc}")
        item["has_rag"] = False
        item["chunk_count"] = 0

    total_subjects = sum(len(g["subjects"]) for g in grades_data)
    downloaded_count = sum(1 for it in all_items if it.get("downloaded"))
    catalog = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source_url": SOURCE_URL,
        "total_grades": len(grades_data),
        "total_subjects": total_subjects,
        "total_items": len(all_items),
        "downloaded_count": downloaded_count,
        "indexed_rag_count": indexed_count,
        "grades": grades_data,
    }

    BACKEND_CATALOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    FLUTTER_CATALOG_PATH.parent.mkdir(parents=True, exist_ok=True)
    catalog_json = json.dumps(catalog, ensure_ascii=False, indent=2)
    BACKEND_CATALOG_PATH.write_text(catalog_json, encoding="utf-8")
    FLUTTER_CATALOG_PATH.write_text(catalog_json, encoding="utf-8")

    compact_json = json.dumps(catalog, ensure_ascii=False, separators=(",", ":"))
    escaped_dart = json.dumps(compact_json, ensure_ascii=False)
    FLUTTER_DART_CATALOG_PATH.write_text(
        "// GENERATED BY scripts/sync_sudan_primary_curriculum.py — DO NOT EDIT BY HAND.\n"
        f"const String kSudanPrimaryCatalogJson = {escaped_dart};\n",
        encoding="utf-8",
    )

    raw_rag = json.dumps(rag_map, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    gz_bytes = gzip.compress(raw_rag, compresslevel=9)
    BACKEND_RAG_PATH.write_bytes(gz_bytes)
    return downloaded_count, indexed_count, len(gz_bytes)


async def main() -> None:
    print("1) Crawling Sudanese Primary Grades 1-6 from almualm.com...")
    sem_html = asyncio.Semaphore(12)
    sem_pdf = asyncio.Semaphore(12)

    async with httpx.AsyncClient(
        follow_redirects=True, timeout=30.0, headers=HEADERS
    ) as client:
        grade_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, url) for _, _, url in GRADES)
        )

        grade_subjects: list[tuple[int, str, str, str, str]] = []
        for (gnum, gname, gurl), ghtml in zip(GRADES, grade_htmls):
            prefix = gurl.rstrip("/").lower()
            seen_u: set[str] = set()
            for u, t in re.findall(
                r'<a\b[^>]*href=["\']([^"\']+)["\'][^>]*>(.*?)</a>',
                ghtml,
                re.S | re.I,
            ):
                if u.lower().startswith(prefix + "/") and u not in seen_u:
                    seen_u.add(u)
                    slabel = _clean_title(re.sub(r"<[^>]+>", "", t))
                    if not slabel:
                        continue
                    grade_subjects.append((gnum, gname, _subject_slug(slabel), slabel, u))

        print(f"   Found {len(grade_subjects)} subject pages across 6 grades.")
        subj_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, u) for *_, u in grade_subjects)
        )

        post_refs: list[tuple[int, str, str, str, str, str]] = []
        seen_posts: set[str] = set()
        for (gnum, gname, sslug, slabel, _surl), shtml in zip(grade_subjects, subj_htmls):
            for u, t in re.findall(
                r'<a\b[^>]*href=["\'](https://www\.almualm\.com/20\d\d/\d\d/[^"\']+\.html)["\'][^>]*>(.*?)</a>',
                shtml,
                re.S | re.I,
            ):
                title = _clean_title(re.sub(r"<[^>]+>", "", t))
                if not title or u in seen_posts:
                    continue
                seen_posts.add(u)
                post_refs.append((gnum, gname, sslug, slabel, title, u))

        print(f"2) Fetching {len(post_refs)} unique post pages to extract PDF links...")
        post_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, u) for *_, u in post_refs)
        )

        # Build canonical items deduplicated by file_key (single-book posts preferred over roundup posts)
        seen_file_keys: set[str] = set()
        raw_items_by_grade_subject: dict[tuple[int, str], list[dict[str, Any]]] = {}
        all_items: list[dict[str, Any]] = []

        # Process single-PDF posts first so roundup posts don't steal their titles
        paired = []
        for meta, phtml in zip(post_refs, post_htmls):
            srcs = _extract_pdf_sources_from_html(phtml)
            paired.append((len(srcs), meta, srcs))
        paired.sort(key=lambda x: (0 if x[0] == 1 else 1, x[1][0]))

        for _count, (gnum, gname, sslug, slabel, title, purl), srcs in paired:
            if not srcs:
                continue
            for idx, src in enumerate(srcs, start=1):
                fkey = src["file_key"]
                if fkey in seen_file_keys:
                    continue
                seen_file_keys.add(fkey)
                item_title = title if len(srcs) == 1 else f"{title} ({idx})"
                # Skip huge roundup duplicates if it's clearly a multi-book post with generic title
                item_id = _make_item_id(gnum, sslug, fkey)
                kind = _classify_kind(item_title)
                rel_path = f"grade_{gnum}/{sslug}/{item_id}.pdf"
                item: dict[str, Any] = {
                    "id": item_id,
                    "rag_doc_id": f"cur_{item_id}",
                    "grade": gnum,
                    "grade_label": gname,
                    "subject_id": sslug,
                    "subject_label": slabel,
                    "kind": kind,
                    "title": item_title,
                    "pages": 0,
                    "size_mb": 0.0,
                    "downloaded": False,
                    "has_rag": False,
                    "chunk_count": 0,
                    "topics": [],
                    "download_url": src["download_url"],
                    "preview_url": src["preview_url"],
                    "source_url": purl,
                    "local_rel_path": rel_path,
                }
                if "gdrive_id" in src:
                    item["gdrive_id"] = src["gdrive_id"]
                all_items.append(item)
                raw_items_by_grade_subject.setdefault((gnum, sslug), []).append(item)

        print(f"3) Downloading {len(all_items)} unique PDFs into {DOWNLOAD_ROOT}...")
        done_count = 0
        total_bytes = 0
        stats: dict[str, int] = {}
        failed_examples: list[tuple[str, str]] = []

        # Use synchronous OS sockets in 4 worker threads to avoid Windows ProactorEventLoop
        # TLS resets and upstream rate-limiting when downloading 200+ PDFs.
        with concurrent.futures.ThreadPoolExecutor(max_workers=4) as pool:
            future_to_item = {
                pool.submit(
                    _download_pdf_sync_with_retry,
                    it,
                    DOWNLOAD_ROOT / it["local_rel_path"],
                ): it
                for it in all_items
            }
            for fut in concurrent.futures.as_completed(future_to_item):
                it = future_to_item[fut]
                try:
                    ok, status = fut.result()
                except Exception as exc:
                    ok, status = False, type(exc).__name__
                done_count += 1
                stats[status] = stats.get(status, 0) + 1
                it["downloaded"] = ok
                if ok:
                    p = DOWNLOAD_ROOT / it["local_rel_path"]
                    total_bytes += p.stat().st_size
                    it["size_mb"] = round(p.stat().st_size / (1024 * 1024), 2)
                else:
                    it["local_rel_path"] = ""
                    if len(failed_examples) < 10:
                        failed_examples.append((it["title"][:60], status))
                if done_count % 15 == 0 or done_count == len(all_items):
                    print(
                        f"   Progress: {done_count}/{len(all_items)} | {stats} | {total_bytes / (1024 * 1024):.1f} MB",
                        flush=True,
                    )

        print(
            f"   Download stats: {stats} | Total disk size: {total_bytes / (1024 * 1024):.1f} MB"
        )
        if failed_examples:
            print("   Failed samples:", failed_examples)

    # Assemble grade -> subject -> items structure preserving original order
    subject_labels: dict[tuple[int, str], str] = {
        (gnum, sslug): slabel for gnum, _gname, sslug, slabel, _u in grade_subjects
    }
    kind_order = {"book": 0, "solution": 1, "exam": 2, "summary": 3}
    grades_data: list[dict[str, Any]] = []
    for gnum, gname, _gurl in GRADES:
        subj_list: list[dict[str, Any]] = []
        seen_slugs: set[str] = set()
        for gn, _gna, sslug, slabel, _u in grade_subjects:
            if gn != gnum or sslug in seen_slugs:
                continue
            seen_slugs.add(sslug)
            items_for_s = list(raw_items_by_grade_subject.get((gnum, sslug), []))
            items_for_s.sort(key=lambda x: (kind_order.get(x["kind"], 9), x["title"]))
            if not items_for_s:
                continue
            # Strip internal gdrive_id before saving catalog JSON
            for it in items_for_s:
                it.pop("gdrive_id", None)
            subj_list.append(
                {
                    "id": sslug,
                    "label": subject_labels.get((gnum, sslug), slabel),
                    "item_count": len(items_for_s),
                    "items": items_for_s,
                }
            )
        grades_data.append(
            {
                "grade": gnum,
                "label": gname,
                "subject_count": len(subj_list),
                "item_count": sum(s["item_count"] for s in subj_list),
                "subjects": subj_list,
            }
        )

    print("4) Extracting PDF text and building compact gzipped RAG index...")
    downloaded_count, indexed_count, gz_size = _build_rag_and_save(
        grades_data=grades_data, all_items=all_items, max_chars=MAX_CHARS_PER_BOOK
    )
    if gz_size > 20 * 1024 * 1024:
        print(
            f"   RAG gz is {gz_size / (1024 * 1024):.1f} MB (>20 MB), rebuilding with 45k chars/book..."
        )
        downloaded_count, indexed_count, gz_size = _build_rag_and_save(
            grades_data=grades_data, all_items=all_items, max_chars=45_000
        )

    print(
        f"DONE!\n"
        f"  Unique items:       {len(all_items)}\n"
        f"  Downloaded PDFs:    {downloaded_count}\n"
        f"  Indexed RAG items:  {indexed_count}\n"
        f"  Catalog JSON size:  {BACKEND_CATALOG_PATH.stat().st_size / 1024:.1f} KB\n"
        f"  RAG gzip size:      {gz_size / (1024 * 1024):.2f} MB\n"
    )


async def resume_from_existing_catalog() -> None:
    if not BACKEND_CATALOG_PATH.is_file():
        await main()
        return
    print("Resuming downloads directly from existing catalog JSON (skipping HTML crawl)...")
    catalog = json.loads(BACKEND_CATALOG_PATH.read_text(encoding="utf-8"))
    grades_data: list[dict[str, Any]] = catalog.get("grades") or []
    all_items: list[dict[str, Any]] = []
    for g in grades_data:
        for s in g.get("subjects") or []:
            for it in s.get("items") or []:
                if not it.get("local_rel_path"):
                    it["local_rel_path"] = (
                        f"grade_{it['grade']}/{it['subject_id']}/{it['id']}.pdf"
                    )
                if "drive.usercontent.google.com" in it.get("download_url", ""):
                    m = re.search(r"[?&]id=([A-Za-z0-9_-]{18,})", it["download_url"])
                    if m:
                        it["gdrive_id"] = m.group(1)
                all_items.append(it)

    done_count = 0
    total_bytes = 0
    stats: dict[str, int] = {}
    failed_examples: list[tuple[str, str]] = []

    with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
        future_to_item = {
            pool.submit(
                _download_pdf_sync_with_retry,
                it,
                DOWNLOAD_ROOT / it["local_rel_path"],
            ): it
            for it in all_items
        }
        for fut in concurrent.futures.as_completed(future_to_item):
            it = future_to_item[fut]
            try:
                ok, status = fut.result()
            except Exception as exc:
                ok, status = False, type(exc).__name__
            done_count += 1
            stats[status] = stats.get(status, 0) + 1
            it["downloaded"] = ok
            it.pop("gdrive_id", None)
            if ok:
                p = DOWNLOAD_ROOT / it["local_rel_path"]
                total_bytes += p.stat().st_size
                it["size_mb"] = round(p.stat().st_size / (1024 * 1024), 2)
                if status != "cached":
                    print(
                        f"   [{done_count}/{len(all_items)}] + {it['size_mb']} MB | {it['title'][:55]}",
                        flush=True,
                    )
            else:
                it["local_rel_path"] = ""
                print(
                    f"   [{done_count}/{len(all_items)}] x {status} | {it['title'][:55]}",
                    flush=True,
                )
                if len(failed_examples) < 10:
                    failed_examples.append((it["title"][:60], status))
            if done_count % 25 == 0 or done_count == len(all_items):
                print(
                    f"   Progress: {done_count}/{len(all_items)} | {stats} | {total_bytes / (1024 * 1024):.1f} MB",
                    flush=True,
                )

    print(
        f"   Download stats: {stats} | Total disk size: {total_bytes / (1024 * 1024):.1f} MB"
    )
    if failed_examples:
        print("   Failed samples:", failed_examples)

    print("4) Extracting PDF text and building compact gzipped RAG index...")
    downloaded_count, indexed_count, gz_size = _build_rag_and_save(
        grades_data=grades_data, all_items=all_items, max_chars=MAX_CHARS_PER_BOOK
    )
    if gz_size > 12 * 1024 * 1024:
        print(
            f"   RAG gz is {gz_size / (1024 * 1024):.1f} MB (>12 MB), rebuilding with 35k chars/book..."
        )
        downloaded_count, indexed_count, gz_size = _build_rag_and_save(
            grades_data=grades_data, all_items=all_items, max_chars=35_000
        )

    print(
        f"DONE!\n"
        f"  Unique items:       {len(all_items)}\n"
        f"  Downloaded PDFs:    {downloaded_count}\n"
        f"  Indexed RAG items:  {indexed_count}\n"
        f"  Catalog JSON size:  {BACKEND_CATALOG_PATH.stat().st_size / 1024:.1f} KB\n"
        f"  RAG gzip size:      {gz_size / (1024 * 1024):.2f} MB\n"
    )


if __name__ == "__main__":
    if "--resume" in sys.argv:
        asyncio.run(resume_from_existing_catalog())
    else:
        asyncio.run(main())
