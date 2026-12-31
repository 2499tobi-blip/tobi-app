from __future__ import annotations

import io
import re
from functools import lru_cache
from pathlib import Path
from typing import Any

import arabic_reshaper
from bidi.algorithm import get_display
from fpdf import FPDF
from fpdf.enums import TextMode

_ARABIC_RE = re.compile(r"[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]")
_HEADING_RE = re.compile(r"^(#{1,4})\s+(.+?)\s*$")
_BULLET_RE = re.compile(r"^\s*[-*+•●◦▪▫]\s+(.+?)\s*$")
_NUMBERED_RE = re.compile(r"^\s*(\d{1,3}[.)])\s+(.+?)\s*$")
_HR_RE = re.compile(r"^\s*(?:[-*_]\s*){3,}$")
_TABLE_SEP_RE = re.compile(r"^\s*\|?(?:\s*:?-{2,}:?\s*\|)+\s*:?-{2,}:?\s*\|?\s*$")
_LINK_RE = re.compile(r"\[([^\]]+)\]\(([^)\s]+)\)")
_INLINE_CODE_RE = re.compile(r"`([^`]+)`")
_BOLD_RE = re.compile(r"\*\*(.+?)\*\*|__(.+?)__")
_ITALIC_STAR_RE = re.compile(r"(?<!\*)\*([^*\n]+?)\*(?!\*)")
_ITALIC_UNDER_RE = re.compile(r"(?:^|(?<=\s))_([^_\n]+?)_(?=$|\s|[.,،؛:!?؟])")
_STRIKE_RE = re.compile(r"~~(.+?)~~")

_EMOJI_REPLACEMENTS: tuple[tuple[str, str], ...] = (
    ("✅", "✓ "),
    ("☑️", "✓ "),
    ("✔️", "✓ "),
    ("✔", "✓ "),
    ("❌", "× "),
    ("❎", "× "),
    ("✖️", "× "),
    ("✖", "× "),
    ("✗", "× "),
    ("✕", "× "),
    ("⚠️", "! "),
    ("⚠", "! "),
    ("➡️", "→ "),
    ("➡", "→ "),
    ("⬅️", "← "),
    ("⬅", "← "),
    ("🔹", "• "),
    ("🔸", "• "),
    ("▫️", "• "),
    ("▪️", "• "),
    ("●", "• "),
    ("◦", "• "),
    ("▪", "• "),
    ("▫", "• "),
    ("🟢", "• "),
    ("🔵", "• "),
    ("🟡", "• "),
    ("🔴", "• "),
)

_FONT_FILENAMES = (
    "IBMPlexSansArabic-Regular.ttf",
    "NotoSansArabic[wdth,wght].ttf",
)
_APP_DIR = Path(__file__).resolve().parent
_ROOT_DIR = _APP_DIR.parents[1]

# Editorial color palette (clean white paper + deep navy & Tobi sky/teal accents)
_COLOR_NAVY = (11, 25, 44)
_COLOR_SKY = (14, 165, 233)
_COLOR_TEAL = (3, 105, 161)
_COLOR_TEAL_DARK = (12, 74, 110)
_COLOR_SUBTITLE = (186, 230, 253)
_COLOR_INK = (15, 23, 42)
_COLOR_BODY = (30, 41, 59)
_COLOR_MUTED = (100, 116, 139)
_COLOR_BORDER = (226, 232, 240)
_COLOR_BORDER_STRONG = (203, 213, 225)
_COLOR_SECTION_TINT = (240, 249, 255)
_COLOR_SECTION_BORDER = (186, 230, 253)
_COLOR_EXPR_BG = (248, 250, 252)
_COLOR_CODE_BG = (241, 245, 249)
_COLOR_SUCCESS_BG = (236, 253, 245)
_COLOR_SUCCESS_BORDER = (167, 243, 208)
_COLOR_SUCCESS_TEXT = (6, 95, 70)
_COLOR_TIP_BG = (255, 251, 235)
_COLOR_TIP_BORDER = (253, 230, 138)
_COLOR_TIP_TEXT = (146, 64, 14)

_KEYCAP_RE = re.compile(r"([0-9#*])\ufe0f?\u20e3")
_ANSWER_PREFIXES = ("الإجابة الصحيحة:", "الحل النموذجي:", "Correct Answer:", "Model Answer:")
_TIP_PREFIXES = ("تلميح الحفظ:", "ملاحظة:", "تنبيه:", "Tip:", "Note:")


def bundled_arabic_font_path() -> Path | None:
    """Returns the preferred bundled Arabic/Latin TrueType font path."""
    for name in _FONT_FILENAMES:
        local_candidate = _APP_DIR / "fonts" / name
        if local_candidate.is_file():
            return local_candidate
        root_candidate = _ROOT_DIR / "assets" / "fonts" / name
        if root_candidate.is_file():
            return root_candidate
    return None


@lru_cache(maxsize=2)
def _font_file_str() -> str | None:
    path = bundled_arabic_font_path()
    return str(path) if path is not None else None


@lru_cache(maxsize=4)
def _font_cmap(font_path_str: str | None) -> frozenset[int] | None:
    if not font_path_str:
        return None
    try:
        from fontTools.ttLib import TTFont

        with TTFont(font_path_str) as tt:
            cmap = tt.getBestCmap()
            if cmap:
                return frozenset(cmap.keys())
    except Exception:
        return None
    return None


@lru_cache(maxsize=4)
def _reshaper_for_font(font_path_str: str | None) -> arabic_reshaper.ArabicReshaper:
    if font_path_str:
        try:
            cfg = arabic_reshaper.config_for_true_type_font(
                font_path_str,
                arabic_reshaper.ENABLE_LETTERS_LIGATURES,
            )
            return arabic_reshaper.ArabicReshaper(configuration=cfg)
        except Exception:
            pass
    return arabic_reshaper.ArabicReshaper()


@lru_cache(maxsize=1)
def _cached_logo_png() -> bytes | None:
    """Loads and prepares a crisp rounded-corner Tobi logo badge for PDF headers."""
    candidates = (
        _APP_DIR / "assets" / "tobi_logo.png",
        _ROOT_DIR / "assets" / "branding" / "tobi_logo.png",
    )
    logo_path = next((p for p in candidates if p.is_file()), None)
    if logo_path is None:
        return None
    try:
        from PIL import Image, ImageDraw

        with Image.open(logo_path) as img:
            rgba = img.convert("RGBA").resize((128, 128), Image.Resampling.LANCZOS)
        mask = Image.new("L", (128, 128), 0)
        ImageDraw.Draw(mask).rounded_rectangle((0, 0, 127, 127), radius=26, fill=255)
        rounded = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
        rounded.paste(rgba, (0, 0), mask)
        out = io.BytesIO()
        rounded.save(out, format="PNG", optimize=True)
        return out.getvalue()
    except Exception:
        try:
            return logo_path.read_bytes()
        except OSError:
            return None


def _normalize_text_symbols(text: str, *, collapse_spaces: bool = True) -> str:
    if not text:
        return ""
    normalized = text.replace("\r\n", "\n").replace("\r", "\n")
    normalized = _KEYCAP_RE.sub(r"\1. ", normalized)
    for src, dst in _EMOJI_REPLACEMENTS:
        if src in normalized:
            normalized = normalized.replace(src, dst)
    # Remove variation selectors, keycap marks, BOM, zero-width markers, and non-BMP emojis.
    cleaned_chars = [
        ch
        for ch in normalized
        if ord(ch) <= 0xFFFF
        and ch not in {"\ufe0e", "\ufe0f", "\u20e3", "\u200b", "\u200c", "\u200d", "\ufeff"}
    ]
    cleaned = "".join(cleaned_chars)
    if collapse_spaces:
        cleaned = re.sub(r"[ \t]{2,}", " ", cleaned)
    return cleaned


def _filter_to_cmap(text: str, cmap: frozenset[int] | None) -> str:
    if not text or not cmap:
        return text
    return "".join(ch for ch in text if ch.isspace() or ord(ch) in cmap)


def shape_arabic_for_render(text: str, *, base_dir: str | None = None) -> str:
    """Reshapes Arabic letters and applies bidi ordering for Pillow and FPDF."""
    if not text:
        return ""
    bmp_only = _normalize_text_symbols(text, collapse_spaces=False)
    font_path_str = _font_file_str()
    cmap = _font_cmap(font_path_str)
    if not _ARABIC_RE.search(bmp_only):
        return _filter_to_cmap(bmp_only, cmap)
    resolved_dir = base_dir if base_dir in {"L", "R"} else "R"
    reshaper = _reshaper_for_font(font_path_str)
    reshaped = reshaper.reshape(bmp_only)
    visual = get_display(reshaped, base_dir=resolved_dir)
    return _filter_to_cmap(visual, cmap)


def _clean_inline_markdown(text: str) -> str:
    cleaned = _normalize_text_symbols(text)
    cleaned = _LINK_RE.sub(
        lambda m: m.group(1)
        if (m.group(1).strip() == m.group(2).strip() or len(m.group(2)) > 48)
        else f"{m.group(1)} ({m.group(2)})",
        cleaned,
    )
    cleaned = _INLINE_CODE_RE.sub(r"\1", cleaned)
    cleaned = _BOLD_RE.sub(lambda m: m.group(1) if m.group(1) is not None else (m.group(2) or ""), cleaned)
    cleaned = _ITALIC_STAR_RE.sub(r"\1", cleaned)
    cleaned = _ITALIC_UNDER_RE.sub(r"\1", cleaned)
    cleaned = _STRIKE_RE.sub(r"\1", cleaned)
    cleaned = re.sub(r"[ \t]{2,}", " ", cleaned)
    return cleaned.strip()


def _parse_rich_blocks(raw_text: str) -> list[tuple[str, str, list[str]]]:
    """Parses plain text or Markdown into clean structural blocks for PDF rendering."""
    normalized = raw_text.replace("\r\n", "\n").replace("\r", "\n")
    lines = normalized.split("\n")
    blocks: list[tuple[str, str, list[str]]] = []
    idx = 0
    total = len(lines)

    while idx < total:
        line = lines[idx]
        stripped = line.strip()

        if not stripped:
            idx += 1
            continue

        # Fenced code block
        if stripped.startswith("```"):
            lang = stripped[3:].strip().upper()
            idx += 1
            code_lines: list[str] = []
            while idx < total and not lines[idx].strip().startswith("```"):
                code_line = _normalize_text_symbols(
                    lines[idx].expandtabs(2), collapse_spaces=False
                ).rstrip()
                code_lines.append(code_line)
                idx += 1
            if idx < total and lines[idx].strip().startswith("```"):
                idx += 1
            if any(cl.strip() for cl in code_lines):
                blocks.append(("code", lang, code_lines))
            continue

        # Horizontal rule
        if _HR_RE.match(stripped):
            blocks.append(("hr", "", []))
            idx += 1
            continue

        # Markdown table
        if stripped.startswith("|") and stripped.endswith("|") and stripped.count("|") >= 2:
            table_rows: list[str] = []
            while idx < total:
                row_s = lines[idx].strip()
                if not (row_s.startswith("|") and row_s.endswith("|")):
                    break
                if not _TABLE_SEP_RE.match(row_s):
                    cells = [_clean_inline_markdown(c) for c in row_s.strip("|").split("|")]
                    table_rows.append("\t".join(cells))
                idx += 1
            if table_rows:
                blocks.append(("table", "", table_rows))
            continue

        # Heading (#..####)
        h_match = _HEADING_RE.match(stripped)
        if h_match:
            level = str(len(h_match.group(1)))
            clean_h = _clean_inline_markdown(h_match.group(2))
            if clean_h:
                blocks.append(("heading", level, [clean_h]))
            idx += 1
            continue

        # Blockquote (> ...)
        if stripped.startswith(">"):
            quote_lines: list[str] = []
            while idx < total and lines[idx].strip().startswith(">"):
                q_body = _clean_inline_markdown(lines[idx].strip().lstrip(">").strip())
                if q_body:
                    quote_lines.append(q_body)
                idx += 1
            if quote_lines:
                blocks.append(("quote", "", quote_lines))
            continue

        # Bullet list item
        b_match = _BULLET_RE.match(line)
        if b_match:
            item = _clean_inline_markdown(b_match.group(1))
            if item:
                blocks.append(("bullet", "", [item]))
            idx += 1
            continue

        # Numbered list item
        n_match = _NUMBERED_RE.match(line)
        if n_match:
            prefix = n_match.group(1)
            item = _clean_inline_markdown(n_match.group(2))
            if item:
                blocks.append(("numbered", prefix, [item]))
            idx += 1
            continue

        # Regular paragraph line
        para_line = _clean_inline_markdown(stripped)
        if para_line:
            blocks.append(("paragraph", "", [para_line]))
        idx += 1

    return blocks


def _wrap_text_to_width(
    pdf: FPDF,
    text: str,
    max_width_mm: float,
    *,
    base_dir: str,
    has_font: bool,
    preserve_leading: bool = False,
) -> list[str]:
    """Wraps a logical paragraph to exact PDF rendered width using active font metrics."""
    clean = text.rstrip() if preserve_leading else text.strip()
    if not clean:
        return [""] if preserve_leading and text else []

    def _measure(candidate: str) -> float:
        if has_font:
            return pdf.get_string_width(shape_arabic_for_render(candidate, base_dir=base_dir))
        ascii_safe = candidate.encode("latin-1", "replace").decode("latin-1")
        return pdf.get_string_width(ascii_safe)

    lines: list[str] = []
    for raw_part in clean.splitlines():
        part = raw_part.rstrip() if preserve_leading else raw_part.strip()
        if not part:
            lines.append("")
            continue
        if preserve_leading:
            leading_len = len(part) - len(part.lstrip(" "))
            leading = part[:leading_len]
            body_part = part[leading_len:]
            if _measure(part) <= max_width_mm:
                lines.append(part)
                continue
            words = body_part.split(" ")
            current = leading
        else:
            words = part.split(" ")
            current = ""
        for word in words:
            if not word:
                continue
            if preserve_leading and current == leading:
                candidate = f"{leading}{word}"
            else:
                candidate = f"{current} {word}".strip() if current else word
            if _measure(candidate) <= max_width_mm:
                current = candidate
                continue
            if current and (not preserve_leading or current != leading):
                lines.append(current)
                current = leading if preserve_leading else ""
            if _measure(f"{current}{word}") <= max_width_mm:
                current = f"{current}{word}"
                continue
            # Split extra-long unbroken tokens (e.g., long URLs or hashes).
            chunk = current
            for ch in word:
                test_chunk = chunk + ch
                if _measure(test_chunk) <= max_width_mm or not chunk:
                    chunk = test_chunk
                else:
                    lines.append(chunk)
                    chunk = (leading if preserve_leading else "") + ch
            current = chunk
        if current:
            lines.append(current)
    return lines or [clean]


class _TobiPdf(FPDF):
    """Custom A4 PDF document with clean running header and Arabic/English footer."""

    def __init__(
        self,
        *,
        doc_title: str,
        doc_is_rtl: bool,
        has_arabic_font: bool,
        show_running_header: bool = True,
    ) -> None:
        super().__init__(format="A4")
        self.doc_title = doc_title
        self.doc_is_rtl = doc_is_rtl
        self.has_arabic_font = has_arabic_font
        self.show_running_header = show_running_header
        self.alias_nb_pages()

    def _active_font_name(self) -> str:
        return "TobiArabic" if self.has_arabic_font else "Helvetica"

    def _shape_or_ascii(self, text: str, *, base_dir: str) -> str:
        if self.has_arabic_font:
            return shape_arabic_for_render(text, base_dir=base_dir)
        return text.encode("latin-1", "replace").decode("latin-1")

    def header(self) -> None:
        if not self.show_running_header or self.page_no() <= 1:
            return
        prev_font = (self.font_family, self.font_style, self.font_size_pt)
        prev_text_color = self.text_color
        prev_draw_color = self.draw_color

        self.set_font(self._active_font_name(), size=8.5)
        self.set_text_color(*_COLOR_MUTED)
        self.set_draw_color(*_COLOR_BORDER)

        short_title = self.doc_title.strip()
        if len(short_title) > 58:
            short_title = short_title[:55].rstrip() + "..."

        self.set_y(9.5)
        if self.doc_is_rtl:
            self.set_x(14)
            self.cell(60, 4.5, "TOBI AI", align="L")
            self.set_x(76)
            self.cell(
                120,
                4.5,
                self._shape_or_ascii(short_title, base_dir="R"),
                align="R",
            )
        else:
            self.set_x(14)
            self.cell(
                120,
                4.5,
                self._shape_or_ascii(short_title, base_dir="L"),
                align="L",
            )
            self.set_x(136)
            self.cell(60, 4.5, "TOBI AI", align="R")

        self.line(14, 15.2, 196, 15.2)
        self.set_y(19.0)

        self.text_color = prev_text_color
        self.draw_color = prev_draw_color
        if prev_font[0]:
            self.set_font(prev_font[0], style=prev_font[1], size=prev_font[2])

    def footer(self) -> None:
        prev_font = (self.font_family, self.font_style, self.font_size_pt)
        prev_text_color = self.text_color
        prev_draw_color = self.draw_color

        self.set_font(self._active_font_name(), size=8.5)
        self.set_text_color(*_COLOR_MUTED)
        self.set_draw_color(*_COLOR_BORDER)

        self.line(14, 283.0, 196, 283.0)
        self.set_y(284.5)

        if self.doc_is_rtl:
            page_label = f"صفحة {self.page_no()} من {{nb}}"
            brand_label = "تطبيق توبي الذكي • TOBI AI"
            self.set_x(14)
            self.cell(62, 5.0, self._shape_or_ascii(page_label, base_dir="R"), align="L")
            self.set_x(78)
            self.cell(118, 5.0, self._shape_or_ascii(brand_label, base_dir="R"), align="R")
        else:
            page_label = f"Page {self.page_no()} of {{nb}}"
            brand_label = "Tobi AI • Official Export"
            self.set_x(14)
            self.cell(118, 5.0, self._shape_or_ascii(brand_label, base_dir="L"), align="L")
            self.set_x(134)
            self.cell(62, 5.0, self._shape_or_ascii(page_label, base_dir="L"), align="R")

        self.text_color = prev_text_color
        self.draw_color = prev_draw_color
        if prev_font[0]:
            self.set_font(prev_font[0], style=prev_font[1], size=prev_font[2])


def _create_tobi_pdf(*, doc_title: str, doc_is_rtl: bool, show_running_header: bool) -> _TobiPdf:
    font_file = _font_file_str()
    has_font = font_file is not None
    pdf = _TobiPdf(
        doc_title=doc_title,
        doc_is_rtl=doc_is_rtl,
        has_arabic_font=has_font,
        show_running_header=show_running_header,
    )
    pdf.set_margins(14, 16, 14)
    pdf.set_auto_page_break(auto=True, margin=19)
    if font_file:
        pdf.add_font("TobiArabic", "", font_file)
        pdf.set_font("TobiArabic", size=11.5)
    else:
        pdf.set_font("Helvetica", size=11.5)
    pdf.add_page()
    return pdf


def _ensure_space(pdf: _TobiPdf, needed_mm: float) -> None:
    usable_page_h = pdf.page_break_trigger - 22.0
    capped = min(needed_mm, max(18.0, usable_page_h * 0.65))
    if pdf.get_y() + capped > pdf.page_break_trigger:
        pdf.add_page()


def _draw_bold_cell(
    pdf: _TobiPdf,
    *,
    x: float,
    y: float,
    w: float,
    h: float,
    text: str,
    align: str,
    rgb: tuple[int, int, int],
    stroke_w: float = 0.20,
) -> None:
    pdf.set_xy(x, y)
    pdf.set_text_color(*rgb)
    with pdf.local_context(text_mode=TextMode.FILL_STROKE, line_width=stroke_w):
        pdf.set_draw_color(*rgb)
        pdf.cell(w, h, text, align=align)


def _render_rich_blocks(
    pdf: _TobiPdf,
    raw_text: str,
    *,
    left_x: float = 14.0,
    content_w: float = 182.0,
    default_rtl: bool = True,
) -> None:
    has_font = pdf.has_arabic_font
    font_name = pdf._active_font_name()
    blocks = _parse_rich_blocks(raw_text)
    if not blocks:
        return

    for kind, meta, items in blocks:
        if kind == "hr":
            _ensure_space(pdf, 7.0)
            y_mid = pdf.get_y() + 2.5
            pdf.set_draw_color(*_COLOR_BORDER_STRONG)
            pdf.set_line_width(0.35)
            pdf.line(left_x + 4, y_mid, left_x + content_w - 4, y_mid)
            pdf.set_line_width(0.2)
            pdf.set_y(pdf.get_y() + 5.5)
            continue

        if kind == "heading":
            level = int(meta) if meta.isdigit() else 2
            size = 13.0 if level <= 1 else (12.0 if level == 2 else 11.5)
            line_h = 6.8
            heading_text = items[0]
            h_rtl = bool(_ARABIC_RE.search(heading_text)) or (default_rtl and not heading_text.isascii())
            base_dir = "R" if h_rtl else "L"
            pdf.set_font(font_name, size=size)
            wrapped = _wrap_text_to_width(
                pdf, heading_text, content_w - 4.0, base_dir=base_dir, has_font=has_font
            )
            _ensure_space(pdf, len(wrapped) * line_h + 10.0)
            pdf.ln(1.5)
            for wline in wrapped:
                visual = pdf._shape_or_ascii(wline, base_dir=base_dir)
                _draw_bold_cell(
                    pdf,
                    x=left_x,
                    y=pdf.get_y(),
                    w=content_w,
                    h=line_h,
                    text=visual,
                    align="R" if h_rtl else "L",
                    rgb=_COLOR_TEAL_DARK,
                    stroke_w=0.18,
                )
                pdf.set_y(pdf.get_y() + line_h)
            pdf.ln(1.2)
            continue

        if kind == "code":
            pdf.set_font(font_name, size=9.8)
            line_h = 5.4
            pad_x = 5.0
            pad_y = 3.5
            wrapped_code: list[str] = []
            for cl in items:
                if not cl.strip():
                    wrapped_code.append("")
                else:
                    wrapped_code.extend(
                        _wrap_text_to_width(
                            pdf,
                            cl,
                            content_w - pad_x * 2,
                            base_dir="L",
                            has_font=has_font,
                            preserve_leading=True,
                        )
                    )
            tag_h = 4.5 if meta else 0.0
            # Render in chunks that fit cleanly across page breaks if very tall.
            idx = 0
            while idx < len(wrapped_code):
                avail_h = max(24.0, pdf.page_break_trigger - pdf.get_y() - 4.0)
                max_lines = max(1, int((avail_h - pad_y * 2 - (tag_h if idx == 0 else 0.0)) // line_h))
                chunk = wrapped_code[idx : idx + max_lines]
                box_h = pad_y * 2 + (tag_h if idx == 0 else 0.0) + len(chunk) * line_h
                y0 = pdf.get_y()
                pdf.set_fill_color(*_COLOR_CODE_BG)
                pdf.set_draw_color(*_COLOR_BORDER_STRONG)
                pdf.rect(left_x, y0, content_w, box_h, style="DF", round_corners=True, corner_radius=2.5)
                cur_y = y0 + pad_y
                if idx == 0 and meta:
                    pdf.set_font(font_name, size=8.0)
                    pdf.set_text_color(*_COLOR_MUTED)
                    pdf.set_xy(left_x + pad_x, cur_y)
                    pdf.cell(content_w - pad_x * 2, 4.0, meta, align="R")
                    cur_y += tag_h
                    pdf.set_font(font_name, size=9.8)
                pdf.set_text_color(*_COLOR_INK)
                for cline in chunk:
                    pdf.set_xy(left_x + pad_x, cur_y)
                    pdf.cell(
                        content_w - pad_x * 2,
                        line_h,
                        pdf._shape_or_ascii(cline, base_dir="L"),
                        align="L",
                    )
                    cur_y += line_h
                pdf.set_y(y0 + box_h + 2.5)
                idx += len(chunk)
                if idx < len(wrapped_code):
                    pdf.add_page()
            continue

        if kind == "quote":
            pdf.set_font(font_name, size=10.8)
            line_h = 6.2
            pad_x = 6.0
            pad_y = 3.0
            q_text = " ".join(items)
            q_rtl = bool(_ARABIC_RE.search(q_text)) or default_rtl
            base_dir = "R" if q_rtl else "L"
            wrapped_q: list[str] = []
            for ql in items:
                wrapped_q.extend(
                    _wrap_text_to_width(
                        pdf, ql, content_w - pad_x * 2 - 3.0, base_dir=base_dir, has_font=has_font
                    )
                )
            box_h = pad_y * 2 + len(wrapped_q) * line_h
            _ensure_space(pdf, box_h + 3.0)
            y0 = pdf.get_y()
            pdf.set_fill_color(*_COLOR_EXPR_BG)
            pdf.set_draw_color(*_COLOR_BORDER)
            pdf.rect(left_x, y0, content_w, box_h, style="DF", round_corners=True, corner_radius=2.0)
            bar_x = (left_x + content_w - 2.2) if q_rtl else left_x
            pdf.set_fill_color(*_COLOR_SKY)
            pdf.rect(bar_x, y0 + 1.0, 2.2, box_h - 2.0, style="F")
            pdf.set_text_color(*_COLOR_BODY)
            cur_y = y0 + pad_y
            for wline in wrapped_q:
                pdf.set_xy(left_x + pad_x, cur_y)
                pdf.cell(
                    content_w - pad_x * 2,
                    line_h,
                    pdf._shape_or_ascii(wline, base_dir=base_dir),
                    align="R" if q_rtl else "L",
                )
                cur_y += line_h
            pdf.set_y(y0 + box_h + 2.8)
            continue

        if kind == "table":
            rows = [row.split("\t") for row in items if row.strip()]
            if not rows:
                continue
            col_count = max(len(r) for r in rows)
            col_count = max(1, min(col_count, 6))
            col_w = content_w / col_count
            pdf.set_font(font_name, size=9.8)
            line_h = 5.6
            pad_x = 2.5
            pad_y = 2.2
            for r_idx, row in enumerate(rows):
                padded = (row + [""] * col_count)[:col_count]
                ordered = list(reversed(padded)) if default_rtl else padded
                wrapped_cells: list[tuple[list[str], bool]] = []
                max_cell_lines = 1
                for cell_text in ordered:
                    c_rtl = bool(_ARABIC_RE.search(cell_text)) or (default_rtl and not cell_text.isascii())
                    c_dir = "R" if c_rtl else "L"
                    c_lines = _wrap_text_to_width(
                        pdf, cell_text, col_w - pad_x * 2, base_dir=c_dir, has_font=has_font
                    )
                    wrapped_cells.append((c_lines, c_rtl))
                    max_cell_lines = max(max_cell_lines, len(c_lines))
                row_h = pad_y * 2 + max_cell_lines * line_h
                _ensure_space(pdf, row_h + 2.0)
                y0 = pdf.get_y()
                is_header_row = r_idx == 0
                fill_rgb = _COLOR_SECTION_TINT if is_header_row else (
                    (255, 255, 255) if r_idx % 2 == 1 else _COLOR_EXPR_BG
                )
                for c_idx, (c_lines, c_rtl) in enumerate(wrapped_cells):
                    cx = left_x + c_idx * col_w
                    pdf.set_fill_color(*fill_rgb)
                    pdf.set_draw_color(*_COLOR_BORDER_STRONG)
                    pdf.rect(cx, y0, col_w, row_h, style="DF")
                    c_dir = "R" if c_rtl else "L"
                    for l_idx, cl in enumerate(c_lines):
                        ly = y0 + pad_y + l_idx * line_h
                        visual = pdf._shape_or_ascii(cl, base_dir=c_dir)
                        if is_header_row:
                            _draw_bold_cell(
                                pdf,
                                x=cx + pad_x,
                                y=ly,
                                w=col_w - pad_x * 2,
                                h=line_h,
                                text=visual,
                                align="R" if c_rtl else "L",
                                rgb=_COLOR_TEAL_DARK,
                                stroke_w=0.14,
                            )
                        else:
                            pdf.set_text_color(*_COLOR_BODY)
                            pdf.set_xy(cx + pad_x, ly)
                            pdf.cell(
                                col_w - pad_x * 2,
                                line_h,
                                visual,
                                align="R" if c_rtl else "L",
                            )
                pdf.set_y(y0 + row_h)
            pdf.ln(3.0)
            continue

        if kind in {"bullet", "numbered"}:
            pdf.set_font(font_name, size=11.3)
            line_h = 7.0
            text_body = items[0]
            item_rtl = bool(_ARABIC_RE.search(text_body))
            base_dir = "R" if item_rtl else "L"
            marker = "•" if kind == "bullet" else meta
            marker_w = 5.5 if kind == "bullet" else max(7.5, pdf.get_string_width(marker) + 2.5)
            indent = 4.0
            body_w = content_w - indent - marker_w
            wrapped = _wrap_text_to_width(
                pdf, text_body, body_w, base_dir=base_dir, has_font=has_font
            )
            for l_idx, wline in enumerate(wrapped):
                _ensure_space(pdf, line_h + 1.0)
                y0 = pdf.get_y()
                if l_idx == 0:
                    pdf.set_text_color(*_COLOR_TEAL)
                    mx = (left_x + content_w - indent - marker_w) if item_rtl else (left_x + indent)
                    pdf.set_xy(mx, y0)
                    pdf.cell(
                        marker_w,
                        line_h,
                        pdf._shape_or_ascii(marker, base_dir=base_dir),
                        align="C" if kind == "bullet" else ("R" if item_rtl else "L"),
                    )
                pdf.set_text_color(*_COLOR_BODY)
                bx = (left_x) if item_rtl else (left_x + indent + marker_w)
                pdf.set_xy(bx, y0)
                pdf.cell(
                    body_w,
                    line_h,
                    pdf._shape_or_ascii(wline, base_dir=base_dir),
                    align="R" if item_rtl else "L",
                )
                pdf.set_y(y0 + line_h)
            pdf.ln(1.4)
            continue

        # Semantic callout pills for key answer/tip lines in lessons, quizzes, and Q&A
        p_text = items[0]
        is_answer_callout = p_text.startswith(_ANSWER_PREFIXES)
        is_tip_callout = p_text.startswith(_TIP_PREFIXES)
        if is_answer_callout or is_tip_callout:
            bg_rgb = _COLOR_SUCCESS_BG if is_answer_callout else _COLOR_TIP_BG
            bd_rgb = _COLOR_SUCCESS_BORDER if is_answer_callout else _COLOR_TIP_BORDER
            fg_rgb = _COLOR_SUCCESS_TEXT if is_answer_callout else _COLOR_TIP_TEXT
            pdf.set_font(font_name, size=11.0)
            line_h = 6.6
            pad_x = 5.0
            pad_y = 2.6
            p_rtl = bool(_ARABIC_RE.search(p_text))
            base_dir = "R" if p_rtl else "L"
            wrapped = _wrap_text_to_width(
                pdf, p_text, content_w - pad_x * 2, base_dir=base_dir, has_font=has_font
            )
            box_h = pad_y * 2 + len(wrapped) * line_h
            _ensure_space(pdf, box_h + 2.5)
            y0 = pdf.get_y()
            pdf.set_fill_color(*bg_rgb)
            pdf.set_draw_color(*bd_rgb)
            pdf.rect(left_x, y0, content_w, box_h, style="DF", round_corners=True, corner_radius=2.2)
            cur_y = y0 + pad_y
            for wline in wrapped:
                _draw_bold_cell(
                    pdf,
                    x=left_x + pad_x,
                    y=cur_y,
                    w=content_w - pad_x * 2,
                    h=line_h,
                    text=pdf._shape_or_ascii(wline, base_dir=base_dir),
                    align="R" if p_rtl else "L",
                    rgb=fg_rgb,
                    stroke_w=0.10,
                )
                cur_y += line_h
            pdf.set_y(y0 + box_h + 2.2)
            continue

        # Standard paragraph
        pdf.set_font(font_name, size=11.5)
        line_h = 7.2
        p_rtl = bool(_ARABIC_RE.search(p_text))
        base_dir = "R" if p_rtl else "L"
        wrapped = _wrap_text_to_width(
            pdf, p_text, content_w, base_dir=base_dir, has_font=has_font
        )
        for wline in wrapped:
            _ensure_space(pdf, line_h + 1.0)
            y0 = pdf.get_y()
            pdf.set_text_color(*_COLOR_BODY)
            pdf.set_xy(left_x, y0)
            pdf.cell(
                content_w,
                line_h,
                pdf._shape_or_ascii(wline, base_dir=base_dir),
                align="R" if p_rtl else "L",
            )
            pdf.set_y(y0 + line_h)
        pdf.ln(1.8)


def render_text_to_pdf_bytes(text: str) -> bytes:
    """Generates a clean UTF-8 A4 PDF with RTL Arabic shaping, Markdown clarity, and pagination."""
    doc_is_rtl = bool(_ARABIC_RE.search(text or ""))
    pdf = _create_tobi_pdf(
        doc_title="تطبيق توبي • مستند منسّق" if doc_is_rtl else "Tobi • Formatted Document",
        doc_is_rtl=doc_is_rtl,
        show_running_header=False,
    )
    # Subtle top accent rule on page 1
    pdf.set_fill_color(*_COLOR_SKY)
    pdf.rect(14, 14, 182, 1.3, style="F", round_corners=True, corner_radius=0.6)
    pdf.set_y(20.0)

    _render_rich_blocks(
        pdf,
        text or "",
        left_x=14.0,
        content_w=182.0,
        default_rtl=doc_is_rtl,
    )
    return bytes(pdf.output())


def render_structured_pdf_bytes(
    *,
    title: str,
    subtitle: str = "",
    sections: list[dict[str, str]] | None = None,
    body_fallback: str = "",
) -> bytes:
    """Renders a polished, multi-section editorial Arabic/Latin A4 PDF document."""
    clean_sections = [
        sec
        for sec in (sections or [])
        if any((sec.get(k) or "").strip() for k in ("heading", "expression", "body"))
    ]
    if not clean_sections and body_fallback.strip():
        clean_sections = [{"heading": "", "expression": "", "body": body_fallback.strip()}]

    clean_title = _clean_inline_markdown(title) or "تطبيق توبي الرسمي • مذكرة منسقة"
    clean_subtitle = _clean_inline_markdown(subtitle)

    combined_probe = " ".join(
        [
            clean_title,
            clean_subtitle,
            body_fallback,
            *[
                f"{s.get('heading', '')} {s.get('body', '')}"
                for s in clean_sections[:6]
            ],
        ]
    )
    doc_is_rtl = bool(_ARABIC_RE.search(combined_probe))

    pdf = _create_tobi_pdf(
        doc_title=clean_title,
        doc_is_rtl=doc_is_rtl,
        show_running_header=True,
    )
    has_font = pdf.has_arabic_font
    font_name = pdf._active_font_name()

    # Hero Header Card (measured dynamically so titles never clip or overflow)
    logo_bytes = _cached_logo_png()
    banner_x = 14.0
    banner_y = 14.0
    banner_w = 182.0
    pad_x = 7.0
    logo_size = 15.0 if logo_bytes else 0.0
    logo_gap = 6.0 if logo_bytes else 0.0
    text_w = banner_w - pad_x * 2 - logo_size - logo_gap

    title_rtl = bool(_ARABIC_RE.search(clean_title))
    title_dir = "R" if title_rtl else "L"
    pdf.set_font(font_name, size=15.0)
    title_lines = _wrap_text_to_width(
        pdf, clean_title, text_w, base_dir=title_dir, has_font=has_font
    )

    sub_lines: list[str] = []
    sub_rtl = doc_is_rtl
    if clean_subtitle:
        sub_rtl = bool(_ARABIC_RE.search(clean_subtitle))
        pdf.set_font(font_name, size=10.0)
        sub_lines = _wrap_text_to_width(
            pdf,
            clean_subtitle,
            text_w,
            base_dir="R" if sub_rtl else "L",
            has_font=has_font,
        )

    title_lh = 7.6
    sub_lh = 5.4
    inner_h = len(title_lines) * title_lh + (
        (2.0 + len(sub_lines) * sub_lh) if sub_lines else 0.0
    )
    banner_h = max(25.0, inner_h + 12.0)

    pdf.set_fill_color(*_COLOR_NAVY)
    pdf.rect(
        banner_x,
        banner_y,
        banner_w,
        banner_h,
        style="F",
        round_corners=True,
        corner_radius=3.5,
    )
    # Sleek sky accent strip at the bottom of the banner
    pdf.set_fill_color(*_COLOR_SKY)
    pdf.rect(banner_x + 2.0, banner_y + banner_h - 1.5, banner_w - 4.0, 1.5, style="F")

    if logo_bytes:
        logo_x = (
            banner_x + pad_x
            if doc_is_rtl
            else banner_x + banner_w - pad_x - logo_size
        )
        logo_y = banner_y + (banner_h - logo_size) / 2.0
        pdf.image(io.BytesIO(logo_bytes), x=logo_x, y=logo_y, w=logo_size, h=logo_size)

    text_x = (
        banner_x + pad_x + logo_size + logo_gap
        if doc_is_rtl
        else banner_x + pad_x
    )
    cur_y = banner_y + (banner_h - inner_h) / 2.0 - 0.5
    pdf.set_font(font_name, size=15.0)
    for tline in title_lines:
        _draw_bold_cell(
            pdf,
            x=text_x,
            y=cur_y,
            w=text_w,
            h=title_lh,
            text=pdf._shape_or_ascii(tline, base_dir=title_dir),
            align="R" if title_rtl else "L",
            rgb=(255, 255, 255),
            stroke_w=0.22,
        )
        cur_y += title_lh

    if sub_lines:
        cur_y += 2.0
        pdf.set_font(font_name, size=10.0)
        pdf.set_text_color(*_COLOR_SUBTITLE)
        sub_dir = "R" if sub_rtl else "L"
        for sline in sub_lines:
            pdf.set_xy(text_x, cur_y)
            pdf.cell(
                text_w,
                sub_lh,
                pdf._shape_or_ascii(sline, base_dir=sub_dir),
                align="R" if sub_rtl else "L",
            )
            cur_y += sub_lh

    pdf.set_y(banner_y + banner_h + 7.5)

    # Render each structured section
    for sec_idx, sec in enumerate(clean_sections):
        raw_heading = re.sub(r"^#{1,4}\s+", "", (sec.get("heading") or "").strip())
        heading = _clean_inline_markdown(raw_heading)
        expr = _normalize_text_symbols(sec.get("expression") or "").strip()
        body = (sec.get("body") or "").strip()

        if heading:
            h_rtl = bool(_ARABIC_RE.search(heading)) or (doc_is_rtl and not heading.isascii())
            h_dir = "R" if h_rtl else "L"
            pdf.set_font(font_name, size=12.2)
            h_lines = _wrap_text_to_width(
                pdf, heading, 168.0, base_dir=h_dir, has_font=has_font
            )
            h_lh = 6.8
            h_box_h = 5.0 + len(h_lines) * h_lh
            _ensure_space(pdf, h_box_h + 18.0)

            y0 = pdf.get_y()
            pdf.set_fill_color(*_COLOR_SECTION_TINT)
            pdf.set_draw_color(*_COLOR_SECTION_BORDER)
            pdf.rect(
                14.0,
                y0,
                182.0,
                h_box_h,
                style="DF",
                round_corners=True,
                corner_radius=2.5,
            )
            accent_x = (14.0 + 182.0 - 2.6) if h_rtl else 14.0
            pdf.set_fill_color(*_COLOR_TEAL)
            pdf.rect(accent_x, y0 + 1.0, 2.6, h_box_h - 2.0, style="F")

            hy = y0 + 2.5
            for hl in h_lines:
                _draw_bold_cell(
                    pdf,
                    x=19.0,
                    y=hy,
                    w=172.0,
                    h=h_lh,
                    text=pdf._shape_or_ascii(hl, base_dir=h_dir),
                    align="R" if h_rtl else "L",
                    rgb=_COLOR_TEAL_DARK,
                    stroke_w=0.18,
                )
                hy += h_lh
            pdf.set_y(y0 + h_box_h + 3.5)

        if expr:
            e_rtl = bool(_ARABIC_RE.search(expr))
            e_dir = "R" if e_rtl else "L"
            pdf.set_font(font_name, size=11.5)
            e_lines = _wrap_text_to_width(
                pdf, expr, 166.0, base_dir=e_dir, has_font=has_font
            )
            e_lh = 6.8
            e_box_h = 6.0 + len(e_lines) * e_lh
            _ensure_space(pdf, e_box_h + 6.0)

            ey0 = pdf.get_y()
            pdf.set_fill_color(*_COLOR_EXPR_BG)
            pdf.set_draw_color(*_COLOR_BORDER_STRONG)
            pdf.rect(
                14.0,
                ey0,
                182.0,
                e_box_h,
                style="DF",
                round_corners=True,
                corner_radius=2.5,
            )
            pdf.set_text_color(*_COLOR_INK)
            ey = ey0 + 3.0
            for el in e_lines:
                pdf.set_xy(20.0, ey)
                pdf.cell(
                    170.0,
                    e_lh,
                    pdf._shape_or_ascii(el, base_dir=e_dir),
                    align="C",
                )
                ey += e_lh
            pdf.set_y(ey0 + e_box_h + 3.5)

        if body:
            _render_rich_blocks(
                pdf,
                body,
                left_x=15.0,
                content_w=180.0,
                default_rtl=doc_is_rtl,
            )

        if sec_idx < len(clean_sections) - 1:
            if pdf.get_y() + 10.0 < pdf.page_break_trigger:
                pdf.ln(2.0)
                sep_y = pdf.get_y()
                pdf.set_draw_color(*_COLOR_BORDER)
                pdf.set_line_width(0.25)
                pdf.line(22.0, sep_y, 188.0, sep_y)
                pdf.set_line_width(0.20)
                pdf.set_y(sep_y + 4.0)
            else:
                pdf.ln(3.0)

    return bytes(pdf.output())
