#!/usr/bin/env python3
"""Downloads, sorts by school stage (Basic/Primary 1-9 vs Secondary 10-14),
and indexes all Sudanese Curriculum files from almualm.com.

Outputs:
  - curriculum_downloads/sudan_basic/grade_{1..9}/{subject_slug}/{item_id}.pdf   (gitignored)
  - curriculum_downloads/sudan_secondary/grade_{10..14}/{subject_slug}/{item_id}.pdf (gitignored)
  - local_backend/app/data/sudan_primary_curriculum.json (contains both primary & secondary catalogs)
  - assets/curriculum/sudan_primary_catalog.json
  - lib/tutor/sudan_primary_catalog_data.dart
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
import shutil
import sys
import threading
import time
import unicodedata
from pathlib import Path
from typing import Any
from urllib.parse import quote, unquote, urlsplit, urlunsplit

import httpx
from pypdf import PdfReader

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "local_backend"))

from app.rag_store import chunk_document_text  # noqa: E402

SOURCE_URL = "https://www.almualm.com/%D8%A7%D9%84%D9%85%D9%86%D9%87%D8%AC-%D8%A7%D9%84%D8%B3%D9%88%D8%AF%D8%A7%D9%86%D9%8A"
DOWNLOAD_BASE = ROOT / "curriculum_downloads"
BASIC_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_basic"
SECONDARY_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_secondary"
LEGACY_DOWNLOAD_ROOT = DOWNLOAD_BASE / "sudan_primary"

BACKEND_CATALOG_PATH = ROOT / "local_backend" / "app" / "data" / "sudan_primary_curriculum.json"
FLUTTER_CATALOG_PATH = ROOT / "assets" / "curriculum" / "sudan_primary_catalog.json"
FLUTTER_DART_CATALOG_PATH = ROOT / "lib" / "tutor" / "sudan_primary_catalog_data.dart"
BACKEND_RAG_PATH = ROOT / "local_backend" / "app" / "data" / "sudan_primary_rag.json.gz"

# tuple: (stage, grade_num, grade_label, crawl_url, crawl_mode)
# crawl_mode: 'subjects' -> extract subject pages -> posts; 'posts' -> extract posts directly
GRADE_SOURCES: list[tuple[str, int, str, str, str]] = [
    # --- Stage: primary (ابتدائي / أساس: الصفوف 1 إلى 9) ---
    (
        "primary",
        1,
        "الصف الأول الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%D9%88%D8%AF%D8%A7%D9%86%D9%8A/s1",
        "subjects",
    ),
    (
        "primary",
        2,
        "الصف الثاني الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s2",
        "subjects",
    ),
    (
        "primary",
        3,
        "الصف الثالث الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s3",
        "subjects",
    ),
    (
        "primary",
        4,
        "الصف الرابع الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s4",
        "subjects",
    ),
    (
        "primary",
        5,
        "الصف الخامس الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/%d8%a7%d9%84%d8%b5%d9%81-%d8%a7%d9%84%d8%ae%d8%a7%d9%85%d8%b3-%d8%a7%d9%84%d8%a7%d8%b3%d8%a7%d8%b3%d9%8a",
        "subjects",
    ),
    (
        "primary",
        6,
        "الصف السادس الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s6",
        "subjects",
    ),
    (
        "primary",
        6,
        "الصف السادس الابتدائي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/%d8%a7%d9%85%d8%aa%d8%ad%d8%a7%d9%86%d8%a7%d8%aa-%d8%a7%d9%84%d8%b4%d9%87%d8%a7%d8%af%d8%a9-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a%d8%a9/%D8%A7%D9%85%D8%AA%D8%AD%D8%A7%D9%86%D8%A7%D8%AA-%D8%A7%D9%84%D8%B4%D9%87%D8%A7%D8%AF%D8%A9-%D8%A7%D9%84%D8%A7%D8%A8%D8%AA%D8%AF%D8%A7%D8%A6%D9%8A%D8%A9",
        "posts",
    ),
    (
        "primary",
        7,
        "الصف الأول المتوسط (سابع)",
        "https://www.almualm.com/%D8%A7%D9%84%D8%A7%D9%88%D9%84-%D8%A7%D9%84%D9%85%D8%AA%D9%88%D8%B3%D8%B7",
        "subjects",
    ),
    (
        "primary",
        8,
        "الصف الثاني المتوسط (ثامن)",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s8",
        "subjects",
    ),
    (
        "primary",
        9,
        "الصف الثالث المتوسط (تاسع)",
        "https://www.almualm.com/%D8%A7%D9%84%D8%AB%D8%A7%D9%84%D8%AB-%D8%A7%D9%84%D9%85%D8%AA%D9%88%D8%B3%D8%B7",
        "subjects",
    ),
    (
        "primary",
        9,
        "الصف الثالث المتوسط (تاسع)",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/%d8%a7%d9%85%d8%aa%d8%ad%d8%a7%d9%86%d8%a7%d8%aa-%d8%a7%d9%84%d8%b4%d9%87%d8%a7%d8%af%d8%a9-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a%d8%a9/%D8%A7%D9%85%D8%AA%D8%AD%D8%A7%D9%86%D8%A7%D8%AA-%D8%A7%D9%84%D8%B4%D9%87%D8%A7%D8%AF%D8%A9-%D8%A7%D9%84%D9%85%D8%AA%D9%88%D8%B3%D8%B7%D8%A9-%D8%A7%D9%84%D8%B3%D9%88%D8%AF%D8%A7%D9%86%D9%8A%D8%A9-pdf",
        "posts",
    ),
    # --- Stage: secondary (ثانوي: أول، ثاني، ثالث علمي/أدبي، الشهادة الثانوية) ---
    (
        "secondary",
        10,
        "الصف الأول الثانوي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s10",
        "subjects",
    ),
    (
        "secondary",
        11,
        "الصف الثاني الثانوي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s11",
        "subjects",
    ),
    (
        "secondary",
        12,
        "الصف الثالث الثانوي — القسم العلمي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s12/%D8%A7%D9%84%D8%AB%D8%A7%D9%84%D8%AB-%D8%A7%D9%84%D8%AB%D8%A7%D9%86%D9%88%D9%8A-%D8%A7%D9%84%D9%82%D8%B3%D9%85-%D8%A7%D9%84%D8%B9%D9%84%D9%85%D9%8A",
        "subjects",
    ),
    (
        "secondary",
        13,
        "الصف الثالث الثانوي — القسم الأدبي",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/s12/%D8%A7%D9%84%D8%AB%D8%A7%D9%84%D8%AB-%D8%A7%D9%84%D8%AB%D8%A7%D9%86%D9%88%D9%8A-%D8%A7%D9%84%D9%82%D8%B3%D9%85-%D8%A7%D9%84%D8%A7%D8%AF%D8%A8%D9%8A",
        "subjects",
    ),
    (
        "secondary",
        14,
        "امتحانات الشهادة الثانوية السودانية",
        "https://www.almualm.com/%d8%a7%d9%84%d8%b1%d8%a6%d9%8a%d8%b3%d9%8a%d8%a9/%d8%a7%d9%84%d9%85%d9%86%d9%87%d8%ac-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a/%d8%a7%d9%85%d8%aa%d8%ad%d8%a7%d9%86%d8%a7%d8%aa-%d8%a7%d9%84%d8%b4%d9%87%d8%a7%d8%af%d8%a9-%d8%a7%d9%84%d8%b3%d9%88%d8%af%d8%a7%d9%86%d9%8a%d8%a9/%D8%A7%D9%85%D8%AA%D8%AD%D8%A7%D9%86%D8%A7%D8%AA-%D8%A7%D9%84%D8%B4%D9%87%D8%A7%D8%AF%D8%A9-%D8%A7%D9%84%D8%AB%D8%A7%D9%86%D9%88%D9%8A%D8%A9-%D8%A7%D9%84%D8%B3%D9%88%D8%AF%D8%A7%D9%86%D9%8A%D8%A9-pdf",
        "posts",
    ),
]

GRADE_LABELS: dict[int, str] = {
    1: "الصف الأول الابتدائي",
    2: "الصف الثاني الابتدائي",
    3: "الصف الثالث الابتدائي",
    4: "الصف الرابع الابتدائي",
    5: "الصف الخامس الابتدائي",
    6: "الصف السادس الابتدائي",
    7: "الصف الأول المتوسط (سابع)",
    8: "الصف الثاني المتوسط (ثامن)",
    9: "الصف الثالث المتوسط (تاسع)",
    10: "الصف الأول الثانوي",
    11: "الصف الثاني الثانوي",
    12: "الصف الثالث الثانوي — القسم العلمي",
    13: "الصف الثالث الثانوي — القسم الأدبي",
    14: "امتحانات الشهادة الثانوية السودانية",
}

SUBJECT_CATALOG: list[tuple[tuple[str, ...], str, str]] = [
    (("فيزياء", "physics"), "physics", "مادة الفيزياء"),
    (("كيمياء", "chemistry"), "chemistry", "مادة الكيمياء"),
    (("أحياء", "احياء", "biology"), "biology", "مادة الأحياء"),
    (("هندسي", "engineering"), "engineering", "العلوم الهندسية"),
    (("حاسوب", "computer"), "cs", "مادة علوم الحاسوب"),
    (("تكنولوجيا", "شبكات", "ict"), "ict", "تكنولوجيا المعلومات والاتصالات"),
    (("عسكري",), "military", "العلوم العسكرية"),
    (("أسري", "اسري", "أسرية", "اسرية"), "family", "العلوم الأسرية"),
    (("ريادة",), "entrepreneurship", "مادة ريادة الأعمال"),
    (("تقنية", "تقنيه"), "tech", "مادة التربية التقنية"),
    (("وطنية", "وطنيه"), "civics", "مادة التربية الوطنية"),
    (("فرنسي", "french"), "french", "مادة اللغة الفرنسية"),
    (("قرآن", "قران"), "quran", "مادة القرآن الكريم"),
    (("فنية", "فنيه", "فنون", "تصميم"), "art", "مادة التربية الفنية والفنون"),
    (("رياضيات", "اساسية", "أساسية", "متخصصة", "math"), "math", "مادة الرياضيات"),
    (("عربي", "العربية", "نحو", "إعراب", "بلاغة", "أدب"), "arabic", "مادة اللغة العربية"),
    (("إنجليز", "انجليز", "english", "smile"), "english", "مادة اللغة الإنجليزية"),
    (("إسلامي", "اسلامي", "إسلامية", "اسلامية", "الدراسات الاسلامية"), "islamic", "مادة التربية والدراسات الإسلامية"),
    (("تاريخ",), "history", "مادة التاريخ"),
    (("جغرافيا",), "geography", "مادة الجغرافيا"),
    (("علوم", "المورد", "بيئة", "ملبسنا"), "science", "مادة العلوم"),
]

HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/128.0.0.0 Safari/537.36"
    ),
    "Accept-Language": "ar,en-US;q=0.9,en;q=0.8",
}

MAX_PAGES_PER_PDF = 250
MAX_CHARS_PER_BOOK = 55_000
MAX_CHUNKS_PER_BOOK = 75
MAX_CHUNK_CHARS = 750

_PRESENTATION_RE = re.compile(r"[\uFB50-\uFDFF\uFE70-\uFEFF]")
_AR_CHAR_RE = re.compile(r"[\u0600-\u06FF\uFB50-\uFDFF\uFE70-\uFEFF]")
_DRIVE_ID_PATTERNS = [
    re.compile(r"drive\.google\.com/file/d/([A-Za-z0-9_-]{18,})"),
    re.compile(r"drive\.usercontent\.google\.com/[^\s\"'<>]*?[?&]id=([A-Za-z0-9_-]{18,})"),
    re.compile(r"drive\.google\.com/(?:u/\d+/)?uc\?[^\s\"'<>]*?id=([A-Za-z0-9_-]{18,})"),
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
_SITE_WATERMARK_RE = re.compile(
    r"(?:منصة\s+المعلم\s+التعليمي|ابتدائي\s+متوسط\s+ثانوي|almualm\.com|alktab24\.online)",
    re.I,
)


def _extract_main_section(html_text: str) -> str:
    """Restricts HTML scraping to the main article/category section, avoiding sidebar widgets."""
    start = html_text.find('<section class="section-main')
    if start == -1:
        start = html_text.find("<main")
    if start == -1:
        return html_text
    end = html_text.find("fixed-footer-bottom", start)
    if end == -1:
        end = html_text.find("</main>", start)
    return html_text[start:end] if end != -1 else html_text[start:]


def _subject_from_text(
    text: str,
    fallback_slug: str = "general",
    fallback_label: str = "مواد عامة",
) -> tuple[str, str]:
    clean = (text or "").strip().lower()
    for keywords, slug, label in SUBJECT_CATALOG:
        if any(k in clean for k in keywords):
            return slug, label
    if fallback_slug and fallback_slug != "general":
        return fallback_slug, fallback_label
    return "general", fallback_label


def _clean_title(raw: str) -> str:
    text = htmllib.unescape(raw or "")
    # Remove complete HTML tags, unclosed trailing tag fragments ('<iframe ...'),
    # and leading attribute/closing-angle debris ('style="...">').
    text = re.sub(r"<[^>]*>", " ", text)
    text = re.sub(r"<[^<]*$", " ", text)
    if ">" in text and ("=" in text.split(">", 1)[0] or text.lstrip().startswith(">")):
        text = text.split(">", 1)[1]
    title = re.sub(r"\s+", " ", text).strip(" >\"'")
    title = re.sub(r"^[\d\-\.\)\s]+", "", title).strip()
    title = re.sub(r"^(?:رابط\s+تحميل|اضغط\s+هنا\s+لتحميل|لتحميل|تحميل)\s+", "", title)
    title = re.sub(r"^كتاب\s+كتاب\s+", "كتاب ", title)
    title = re.sub(r"^اختبار\s+امتحان\s+", "امتحان ", title)
    title = re.sub(r"^اوراق\s+اوراق\s+", "أوراق ", title)
    title = re.sub(r"^أوراق\s+أوراق\s+", "أوراق ", title)
    title = re.sub(r"^ملخص\s+ملخص\s+", "ملخص ", title)
    title = re.sub(r"^مراجعة\s+مراجعة\s+", "مراجعة ", title)
    title = re.sub(r"^حل\s+حل\s+", "حل ", title)
    title = re.sub(r"^دليل\s+دليل\s+", "دليل ", title)
    title = re.sub(r"\s*اضغط\s+هنا\s+للتحميل\s*$", "", title)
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


def _detect_explicit_stage_grade(
    text: str, *, allow_ambiguous_base: bool = False
) -> tuple[str, int] | None:
    t = re.sub(r"\s+", " ", (text or "").lower())
    t = _SITE_WATERMARK_RE.sub(" ", t)
    if not t.strip():
        return None

    # 1) Secondary (ثانوي) explicit checks first
    if "الشهادة الثانوية" in t or ("الشهادة السودانية" in t and "ثانوي" in t):
        return ("secondary", 14)
    if "الثالث الثانوي" in t or "ثالث ثانوي" in t or "الصف الثالث الثانوي" in t:
        if "أدبي" in t or "ادبي" in t or any(k in t for k in ("تاريخ", "جغرافيا", "دراسات اسلامية")):
            return ("secondary", 13)
        return ("secondary", 12)
    if "الثاني الثانوي" in t or "ثاني ثانوي" in t:
        return ("secondary", 11)
    if "الأول الثانوي" in t or "الاول الثانوي" in t or "اول ثانوي" in t:
        return ("secondary", 10)
    if "ثانوي" in t or "الشهادة الثانوية" in t:
        return ("secondary", 14 if "امتحان" in t else 10)

    # 2) Middle / Upper Basic (متوسط: 7-9 inside 'primary' / أساس)
    if "الشهادة المتوسطة" in t or "الثالث المتوسط" in t or "ثالث متوسط" in t or "الصف التاسع" in t:
        return ("primary", 9)
    if "الثاني المتوسط" in t or "ثاني متوسط" in t or "الصف الثامن" in t or "ثامن اساس" in t or "ثامن أساس" in t:
        return ("primary", 8)
    if "الأول المتوسط" in t or "الاول المتوسط" in t or "اول متوسط" in t or "الصف السابع" in t or "سابع اساس" in t or "سابع أساس" in t:
        return ("primary", 7)

    # 3) Primary 1-6 (ابتدائي / أساس 1-6)
    if "الشهادة الابتدائية" in t or "السادس" in t or "سادس" in t:
        return ("primary", 6)
    if "الخامس" in t or "خامس" in t:
        return ("primary", 5)
    if "الرابع" in t or "رابع" in t:
        return ("primary", 4)
    if "الثالث" in t or "ثالث" in t:
        if allow_ambiguous_base:
            return ("primary", 3)
    if "الثاني" in t or "ثاني" in t:
        if allow_ambiguous_base:
            return ("primary", 2)
    if "الأول" in t or "الاول" in t or "اول" in t:
        if allow_ambiguous_base:
            return ("primary", 1)
    return None


def _encode_url_safely(url: str) -> str:
    parts = urlsplit(url)
    path = quote(unquote(parts.path), safe="/-._~:@!$&'()*+,;=")
    return urlunsplit((parts.scheme, parts.netloc, path, parts.query, ""))


def _make_item_id(grade: int, subject_slug: str, file_key: str) -> str:
    digest = hashlib.sha1(file_key.encode("utf-8")).hexdigest()[:10]
    return f"g{grade}_{subject_slug}_{digest}"


def _derive_caption_near_match(article_html: str, start: int, end: int) -> str:
    raw_anchor = article_html[start:end]
    # Try finding full anchor text if inside an <a ...>...</a>
    anchor_text = ""
    a_start = article_html.rfind("<a", max(0, start - 300), end)
    a_end = article_html.find("</a>", end, min(len(article_html), end + 300))
    if a_start != -1 and a_end != -1:
        inner = article_html[a_start:a_end]
        tag_close = inner.find(">")
        if tag_close != -1:
            anchor_text = _clean_title(re.sub(r"<[^>]+>", " ", inner[tag_close + 1 :]))

    generic_anchors = {"اضغط هنا", "للتحميل", "اضغط هنا للتحميل", "تحميل", "هنا", "download"}
    if anchor_text and anchor_text.lower() not in generic_anchors and len(anchor_text) >= 6:
        return anchor_text

    # Look at text immediately preceding the link block on roundup lists ("2- رابط تحميل كتاب ...")
    lookback = article_html[max(0, start - 260) : start]
    for splitter in ("اضغط هنا للتحميل", "للتحميل", "<li", "<p", "<br", "<div"):
        if splitter in lookback:
            parts = lookback.split(splitter)
            tail = parts[-1]
            cleaned = _clean_title(re.sub(r"<[^>]+>", " ", tail))
            if len(cleaned) >= 6:
                return cleaned
    cleaned = _clean_title(re.sub(r"<[^>]+>", " ", lookback))
    return cleaned if len(cleaned) >= 6 else raw_anchor[:0]


def _extract_pdf_sources_from_html(
    page_html: str, *, post_title: str = ""
) -> list[dict[str, str]]:
    article = _extract_main_section(htmllib.unescape(page_html or ""))
    results: list[dict[str, str]] = []
    seen_keys: set[str] = set()

    matches: list[tuple[int, int, str, str, str, str]] = []
    for pat in _DRIVE_ID_PATTERNS:
        for m in pat.finditer(article):
            fid = m.group(1)
            key = f"gdrive:{fid}"
            if key in seen_keys:
                continue
            seen_keys.add(key)
            caption = _derive_caption_near_match(article, m.start(), m.end())
            matches.append(
                (
                    m.start(),
                    m.end(),
                    key,
                    "gdrive",
                    fid,
                    caption,
                )
            )

    for m in _WP_PDF_RE.finditer(article):
        raw_url = m.group(0)
        safe_url = _encode_url_safely(raw_url)
        key = f"url:{unquote(safe_url).lower()}"
        if key in seen_keys:
            continue
        seen_keys.add(key)
        caption = _derive_caption_near_match(article, m.start(), m.end())
        matches.append((m.start(), m.end(), key, "direct", safe_url, caption))

    matches.sort(key=lambda x: x[0])
    total = len(matches)
    for idx, (_s, _e, key, src_type, payload, caption) in enumerate(matches, start=1):
        resolved_title = post_title
        if total > 1 and caption and any(
            kw in caption for kw in ("كتاب", "ملخص", "امتحان", "مذكرة", "حل", "مادة")
        ):
            resolved_title = caption
        elif total > 1 and post_title:
            resolved_title = f"{post_title} ({idx})"

        if src_type == "gdrive":
            results.append(
                {
                    "file_key": key,
                    "source_type": "gdrive",
                    "gdrive_id": payload,
                    "caption": caption,
                    "resolved_title": resolved_title,
                    "download_url": f"https://drive.usercontent.google.com/u/0/uc?id={payload}&export=download",
                    "preview_url": f"https://drive.google.com/file/d/{payload}/preview",
                }
            )
        else:
            results.append(
                {
                    "file_key": key,
                    "source_type": "direct",
                    "caption": caption,
                    "resolved_title": resolved_title,
                    "download_url": payload,
                    "preview_url": payload,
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


def _is_valid_pdf_file(path: Path) -> bool:
    if not path.is_file() or path.stat().st_size <= 512:
        return False
    try:
        with path.open("rb") as f:
            return f.read(5).startswith(b"%PDF")
    except OSError:
        return False


def _index_existing_local_pdfs() -> dict[str, Path]:
    """Maps 10-char item hash suffix -> existing verified PDF path on disk to avoid re-downloading."""
    found: dict[str, Path] = {}
    if not DOWNLOAD_BASE.is_dir():
        return found
    for p in DOWNLOAD_BASE.rglob("*.pdf"):
        m = re.search(r"_([0-9a-f]{10})\.pdf$", p.name)
        if m and _is_valid_pdf_file(p):
            found.setdefault(m.group(1), p)
    return found


def _download_pdf_sync_with_retry(
    item: dict[str, Any],
    dest: Path,
    existing_by_hash: dict[str, Path],
) -> tuple[bool, str]:
    if _is_valid_pdf_file(dest):
        return True, "cached"

    dest.parent.mkdir(parents=True, exist_ok=True)
    # Check if exact same file exists under legacy folder from previous crawl
    hash_m = re.search(r"_([0-9a-f]{10})\.pdf$", dest.name)
    if hash_m:
        cached_src = existing_by_hash.get(hash_m.group(1))
        if cached_src and _is_valid_pdf_file(cached_src):
            shutil.copy2(cached_src, dest)
            return True, "migrated_cached"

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

    def _stream_to_bytes(
        client: httpx.Client, target_url: str, *, params: dict[str, str] | None = None
    ) -> tuple[int, bytes]:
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


def _stage_download_root(stage: str) -> Path:
    return SECONDARY_DOWNLOAD_ROOT if stage == "secondary" else BASIC_DOWNLOAD_ROOT


def _file_sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while True:
            b = f.read(262144)
            if not b:
                break
            h.update(b)
    return h.hexdigest()


def _deduplicate_and_build_rag(
    *,
    all_items: list[dict[str, Any]],
    max_chars: int = MAX_CHARS_PER_BOOK,
    max_chunks: int = MAX_CHUNKS_PER_BOOK,
) -> tuple[dict[str, Any], int]:
    # 1. Deduplicate identical PDF bytes per (stage, grade) so shared 3rd-sec Arabic/English
    # remain visible in both Scientific & Literary while duplicate files inside a grade collapse.
    seen_sha: set[tuple[str, int, str]] = set()
    unique_items: list[dict[str, Any]] = []
    for it in all_items:
        rel = it.get("local_rel_path") or ""
        if rel:
            pdf_path = _stage_download_root(it["stage"]) / rel
            if _is_valid_pdf_file(pdf_path):
                digest = _file_sha256(pdf_path)
                key = (it["stage"], int(it["grade"]), digest)
                if key in seen_sha:
                    continue
                seen_sha.add(key)
        unique_items.append(it)

    # 2. Extract text + chunks cleanly + refine stage classification if PDF header proves opposite
    rag_map: dict[str, dict[str, Any]] = {}
    for item in unique_items:
        rel = item.get("local_rel_path") or ""
        if not rel:
            item["has_rag"] = False
            item["chunk_count"] = 0
            continue
        stage = item["stage"]
        pdf_path = _stage_download_root(stage) / rel
        if not _is_valid_pdf_file(pdf_path):
            item["downloaded"] = False
            item["local_rel_path"] = ""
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

            # Only inspect PDF body header when item title lacked any explicit stage/grade
            title_explicit = _detect_explicit_stage_grade(
                f"{item['title']} {unquote(str(item.get('source_url') or ''))}",
                allow_ambiguous_base=True,
            )
            if title_explicit is None:
                header_check = _detect_explicit_stage_grade(
                    extracted[:700], allow_ambiguous_base=False
                )
                if header_check is not None and header_check[0] != item["stage"]:
                    new_stage, new_grade = header_check
                    new_rel = f"grade_{new_grade}/{item['subject_id']}/{item['id']}.pdf"
                    new_dest = _stage_download_root(new_stage) / new_rel
                    new_dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.move(str(pdf_path), str(new_dest))
                    item["stage"] = new_stage
                    item["grade"] = new_grade
                    item["grade_label"] = GRADE_LABELS.get(new_grade, item["grade_label"])
                    item["local_rel_path"] = new_rel

            if len(extracted) >= 80:
                chunks = chunk_document_text(
                    extracted, chunk_size=MAX_CHUNK_CHARS, overlap=80
                )[:max_chunks]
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
                        "stage": item["stage"],
                        "char_count": len(extracted),
                        "grade": item["grade"],
                        "grade_label": item["grade_label"],
                        "subject_label": item["subject_label"],
                        "title": item["title"],
                        "chunks": compact_chunks,
                    }
                    continue
        except Exception as exc:
            print(f"  [WARN] PDF parse failed for {item['id']}: {exc}")
        item["has_rag"] = False
        item["chunk_count"] = 0

    def _assemble_stage_grades(target_stage: str, grade_range: range) -> list[dict[str, Any]]:
        kind_order = {"book": 0, "solution": 1, "exam": 2, "summary": 3}
        out: list[dict[str, Any]] = []
        for gnum in grade_range:
            stage_items = [
                it for it in unique_items
                if it["stage"] == target_stage and int(it["grade"]) == gnum
            ]
            if not stage_items:
                continue
            by_subj: dict[str, tuple[str, list[dict[str, Any]]]] = {}
            for it in stage_items:
                sid = it["subject_id"]
                if sid not in by_subj:
                    by_subj[sid] = (it["subject_label"], [])
                by_subj[sid][1].append(it)
            subj_list: list[dict[str, Any]] = []
            for sid, (slabel, sitems) in by_subj.items():
                sitems.sort(key=lambda x: (kind_order.get(x["kind"], 9), x["title"]))
                subj_list.append(
                    {
                        "id": sid,
                        "label": slabel,
                        "item_count": len(sitems),
                        "items": sitems,
                    }
                )
            subj_list.sort(key=lambda s: -s["item_count"])
            out.append(
                {
                    "grade": gnum,
                    "label": GRADE_LABELS.get(gnum, f"الصف {gnum}"),
                    "subject_count": len(subj_list),
                    "item_count": sum(s["item_count"] for s in subj_list),
                    "subjects": subj_list,
                }
            )
        return out

    primary_grades = _assemble_stage_grades("primary", range(1, 10))
    secondary_grades = _assemble_stage_grades("secondary", range(10, 15))

    p_items = [it for it in unique_items if it["stage"] == "primary"]
    s_items = [it for it in unique_items if it["stage"] == "secondary"]

    catalog = {
        "generated_at": dt.datetime.now(dt.timezone.utc).isoformat(),
        "source_url": SOURCE_URL,
        "total_grades": len(primary_grades),
        "total_subjects": sum(len(g["subjects"]) for g in primary_grades),
        "total_items": len(p_items),
        "downloaded_count": sum(1 for it in p_items if it.get("downloaded")),
        "indexed_rag_count": sum(1 for it in p_items if it.get("has_rag")),
        "grades": primary_grades,
        "secondary_total_grades": len(secondary_grades),
        "secondary_total_subjects": sum(len(g["subjects"]) for g in secondary_grades),
        "secondary_total_items": len(s_items),
        "secondary_downloaded_count": sum(1 for it in s_items if it.get("downloaded")),
        "secondary_indexed_rag_count": sum(1 for it in s_items if it.get("has_rag")),
        "secondary_grades": secondary_grades,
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
    return catalog, len(gz_bytes)


async def main() -> None:
    print("1) Crawling ALL Sudanese Basic/Primary (1-9) & Secondary (10-14) sections from almualm.com...")
    sem_html = asyncio.Semaphore(10)

    async with httpx.AsyncClient(
        follow_redirects=True, timeout=30.0, headers=HEADERS
    ) as client:
        grade_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, url) for _, _, _, url, _ in GRADE_SOURCES)
        )

        # Tuple: (stage, grade_num, grade_label, subject_slug, subject_label, page_url, crawl_mode)
        subject_pages: list[tuple[str, int, str, str, str, str]] = []
        direct_post_pages: list[tuple[str, int, str, str, str, str]] = []

        for (stage, gnum, gname, gurl, cmode), ghtml in zip(GRADE_SOURCES, grade_htmls):
            section_html = _extract_main_section(ghtml)
            if cmode == "posts":
                direct_post_pages.append((stage, gnum, gname, "general", "امتحانات الشهادة", section_html))
                continue

            prefix = unquote(gurl).rstrip("/").lower()
            seen_u: set[str] = set()
            for u, t in re.findall(
                r'<a\b[^>]*href=["\']([^"\']+)["\'][^>]*>(.*?)</a>',
                section_html,
                re.S | re.I,
            ):
                u_dec = unquote(u).rstrip("/").lower()
                # Match child subject pages cleanly inside the grade section
                is_child = u_dec.startswith(prefix + "/")
                is_mid_child = (
                    gnum in (7, 9)
                    and "almualm.com" in u_dec
                    and (
                        ("/مادة-" in u_dec or "جميع-كتب" in u_dec)
                        and (
                            ("الاول-المتوسط" in u_dec and gnum == 7)
                            or ("الثالث-المتوسط" in u_dec and gnum == 9)
                        )
                    )
                )
                if (is_child or is_mid_child) and u not in seen_u:
                    # Skip intermediate track overview links inside s12 root if accidentally matched
                    if u_dec.endswith(("القسم-العلمي", "القسم-الادبي")):
                        continue
                    seen_u.add(u)
                    slabel = _clean_title(re.sub(r"<[^>]+>", "", t))
                    if not slabel:
                        continue
                    sslug, canonical_label = _subject_from_text(slabel, fallback_label=slabel)
                    subject_pages.append((stage, gnum, gname, sslug, canonical_label, u))

        print(f"   Found {len(subject_pages)} subject pages across Basic (1-9) & Secondary (10-14).")
        subj_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, u) for *_, u in subject_pages)
        )

        # Gather post URLs strictly from main section (never sidebar/footer!)
        post_refs: list[tuple[str, int, str, str, str, str, str]] = []
        seen_posts: set[str] = set()

        def _collect_posts(stage: str, gnum: int, gname: str, sslug: str, slabel: str, body_html: str) -> None:
            main_body = _extract_main_section(body_html)
            for u, t in re.findall(
                r'<a\b[^>]*href=["\'](https://www\.almualm\.com/20\d\d/\d\d/[^"\']+\.html)["\'][^>]*>(.*?)</a>',
                main_body,
                re.S | re.I,
            ):
                if u in seen_posts:
                    continue
                title = _clean_title(re.sub(r"<[^>]+>", "", t))
                if not title:
                    continue
                seen_posts.add(u)
                post_refs.append((stage, gnum, gname, sslug, slabel, title, u))

        for (stage, gnum, gname, sslug, slabel, _u), shtml in zip(subject_pages, subj_htmls):
            _collect_posts(stage, gnum, gname, sslug, slabel, shtml)
        for stage, gnum, gname, sslug, slabel, phtml in direct_post_pages:
            _collect_posts(stage, gnum, gname, sslug, slabel, phtml)

        print(f"2) Fetching {len(post_refs)} unique post pages to extract PDF links & labels...")
        post_htmls = await asyncio.gather(
            *(_fetch_text_with_retry(client, sem_html, u) for *_, u in post_refs)
        )

        # Parse & stage-classify EVERY individual PDF link cleanly
        seen_file_keys: set[tuple[str, int, str]] = set()
        seen_global_keys_non_shared: set[str] = set()
        all_items: list[dict[str, Any]] = []

        # Single-book posts first so roundup pages don't steal canonical titles
        paired = []
        for meta, phtml in zip(post_refs, post_htmls):
            _st, _gn, _gnm, _ss, _sl, post_title, _pu = meta
            srcs = _extract_pdf_sources_from_html(phtml, post_title=post_title)
            paired.append((len(srcs), meta, srcs))
        paired.sort(key=lambda x: (0 if x[0] == 1 else 1, x[1][1]))

        for _count, (default_stage, default_grade, _gname, default_sslug, default_slabel, post_title, purl), srcs in paired:
            if not srcs:
                continue
            for src in srcs:
                fkey = src["file_key"]
                item_title = _clean_title(src.get("resolved_title") or post_title) or post_title
                # Explicit stage/grade check across item title + post title + URL
                explicit = _detect_explicit_stage_grade(
                    f"{item_title} {post_title} {unquote(purl)}",
                    allow_ambiguous_base=False,
                )
                stage, grade = explicit if explicit is not None else (default_stage, default_grade)
                # Keep scientific vs literary grade distinction on 3rd Secondary
                if default_grade in (12, 13) and stage == "secondary" and grade in (12, 13):
                    grade = default_grade
                # Keep direct Certificate exams neatly under grade 14 when coming from certificate section
                if default_grade == 14 and stage == "secondary":
                    grade = 14

                dedup_tuple = (stage, grade, fkey)
                if dedup_tuple in seen_file_keys:
                    continue
                # Avoid duplicating Certificate exams (g14) back into other grades, and vice versa within same stage except 12/13 shared books
                if grade not in (12, 13) and fkey in seen_global_keys_non_shared:
                    continue
                seen_file_keys.add(dedup_tuple)
                if grade not in (12, 13):
                    seen_global_keys_non_shared.add(fkey)

                grade_label = GRADE_LABELS.get(grade, _gname)
                sslug, slabel = _subject_from_text(
                    f"{item_title} {src.get('caption', '')}",
                    fallback_slug=default_sslug,
                    fallback_label=default_slabel,
                )
                item_id = _make_item_id(grade, sslug, fkey)
                kind = _classify_kind(item_title)
                rel_path = f"grade_{grade}/{sslug}/{item_id}.pdf"
                item: dict[str, Any] = {
                    "id": item_id,
                    "rag_doc_id": f"cur_{item_id}",
                    "stage": stage,
                    "grade": grade,
                    "grade_label": grade_label,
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

        existing_by_hash = _index_existing_local_pdfs()
        print(
            f"3) Sorting & downloading {len(all_items)} unique files "
            f"(reusing {len(existing_by_hash)} existing verified PDFs on disk)..."
        )
        done_count = 0
        total_bytes = 0
        stats: dict[str, int] = {}
        failed_examples: list[tuple[str, str]] = []

        with concurrent.futures.ThreadPoolExecutor(max_workers=3) as pool:
            future_to_item = {
                pool.submit(
                    _download_pdf_sync_with_retry,
                    it,
                    _stage_download_root(it["stage"]) / it["local_rel_path"],
                    existing_by_hash,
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
                    p = _stage_download_root(it["stage"]) / it["local_rel_path"]
                    total_bytes += p.stat().st_size
                    it["size_mb"] = round(p.stat().st_size / (1024 * 1024), 2)
                    if status not in ("cached", "migrated_cached"):
                        print(
                            f"   [{done_count}/{len(all_items)}] + {it['stage'][:3]} g{it['grade']} {it['size_mb']} MB | {it['title'][:50]}",
                            flush=True,
                        )
                else:
                    it["local_rel_path"] = ""
                    if len(failed_examples) < 12:
                        failed_examples.append((it["title"][:55], status))
                if done_count % 30 == 0 or done_count == len(all_items):
                    print(
                        f"   Progress: {done_count}/{len(all_items)} | {stats} | {total_bytes / (1024 * 1024):.1f} MB",
                        flush=True,
                    )

        if failed_examples:
            print("   Failed samples:", failed_examples)

    # Remove redundant legacy folder once verified files have been copied into sudan_basic / sudan_secondary
    if LEGACY_DOWNLOAD_ROOT.exists() and BASIC_DOWNLOAD_ROOT.exists():
        try:
            shutil.rmtree(LEGACY_DOWNLOAD_ROOT)
            print("   Cleaned up legacy mixed sudan_primary/ folder after migration to sudan_basic/ & sudan_secondary/.")
        except OSError:
            pass

    print("4) Deduplicating, verifying stage assignments, and building RAG index...")
    catalog, gz_size = _deduplicate_and_build_rag(
        all_items=all_items, max_chars=MAX_CHARS_PER_BOOK, max_chunks=MAX_CHUNKS_PER_BOOK
    )
    if gz_size > 10 * 1024 * 1024:
        print(
            f"   RAG gz is {gz_size / (1024 * 1024):.1f} MB (>10 MB), compacting to 25k chars/45 chunks..."
        )
        catalog, gz_size = _deduplicate_and_build_rag(
            all_items=all_items, max_chars=25_000, max_chunks=45
        )

    print(
        "DONE!\n"
        f"  [ابتدائي / أساس (1-9)] Items: {catalog['total_items']} | "
        f"Downloaded: {catalog['downloaded_count']} | RAG: {catalog['indexed_rag_count']}\n"
        f"  [ثانوي (10-14)]         Items: {catalog['secondary_total_items']} | "
        f"Downloaded: {catalog['secondary_downloaded_count']} | RAG: {catalog['secondary_indexed_rag_count']}\n"
        f"  Catalog JSON size:  {BACKEND_CATALOG_PATH.stat().st_size / 1024:.1f} KB\n"
        f"  RAG gzip size:      {gz_size / (1024 * 1024):.2f} MB\n"
    )


if __name__ == "__main__":
    asyncio.run(main())
