from __future__ import annotations

import hashlib
import hmac
import io
import math
import os
import secrets
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

from .arabic_pdf import bundled_arabic_font_path, shape_arabic_for_render

_RATING_TEXT = {
    5: "تقييم ممتاز واستثنائي (5 من 5 نجمات)",
    4: "تقييم رائع وجيد جداً (4 من 5 نجمات)",
    3: "تقييم جيد ومقبول (3 من 5 نجمات)",
    2: "يحتاج إلى تحسين (نجمتان من 5)",
    1: "تقييم منخفض يتطلب متابعة (نجمة واحدة)",
}


def load_brand_logo_bytes() -> bytes | None:
    app_dir = Path(__file__).resolve().parent
    candidates = [
        app_dir / "assets" / "tobi_logo.png",
        app_dir.parents[1] / "assets" / "branding" / "tobi_logo.png",
    ]
    for path in candidates:
        if path.is_file():
            try:
                return path.read_bytes()
            except OSError:
                continue
    return None


def _signing_secret(data_dir: Path) -> bytes:
    env_secret = (os.getenv("FEEDBACK_CARD_SECRET") or "").strip()
    if env_secret:
        return env_secret.encode("utf-8")
    data_dir.mkdir(parents=True, exist_ok=True)
    key_file = data_dir / ".feedback_card_key"
    if key_file.is_file():
        raw = key_file.read_bytes().strip()
        if len(raw) >= 16:
            return raw
    generated = secrets.token_hex(32).encode("ascii")
    try:
        key_file.write_bytes(generated)
    except OSError:
        pass
    return generated


def sign_card_token(data_dir: Path, feedback_id: str) -> str:
    secret = _signing_secret(data_dir)
    return hmac.new(secret, feedback_id.encode("utf-8"), hashlib.sha256).hexdigest()[:32]


def verify_card_token(data_dir: Path, feedback_id: str, token: str) -> bool:
    if not feedback_id or not token:
        return False
    expected = sign_card_token(data_dir, feedback_id)
    return hmac.compare_digest(expected, token.strip())


def save_feedback_card_png(data_dir: Path, feedback_id: str, png_bytes: bytes) -> Path:
    cards_dir = data_dir / "feedback_cards"
    cards_dir.mkdir(parents=True, exist_ok=True)
    safe_id = "".join(ch for ch in feedback_id if ch.isalnum() or ch in "-_")
    target = cards_dir / f"{safe_id}.png"
    target.write_bytes(png_bytes)
    return target


def load_feedback_card_png(data_dir: Path, feedback_id: str) -> bytes | None:
    safe_id = "".join(ch for ch in feedback_id if ch.isalnum() or ch in "-_")
    if not safe_id:
        return None
    target = data_dir / "feedback_cards" / f"{safe_id}.png"
    if not target.is_file():
        return None
    try:
        return target.read_bytes()
    except OSError:
        return None


def _load_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    font_path = bundled_arabic_font_path()
    if font_path is not None:
        try:
            return ImageFont.truetype(str(font_path), size=size)
        except OSError:
            pass
    return ImageFont.load_default()


def _wrap_for_width(
    text: str,
    font: ImageFont.FreeTypeFont | ImageFont.ImageFont,
    max_width: float,
) -> list[str]:
    lines: list[str] = []
    for para in text.replace("\r\n", "\n").splitlines():
        clean = para.strip()
        if not clean:
            lines.append("")
            continue
        words = clean.split(" ")
        current = ""
        for word in words:
            if not word:
                continue
            candidate = f"{current} {word}".strip() if current else word
            measured = font.getlength(shape_arabic_for_render(candidate))
            if measured <= max_width:
                current = candidate
                continue
            if current:
                lines.append(current)
                current = ""
            # Handle extra-long unbroken tokens character-by-character.
            if font.getlength(shape_arabic_for_render(word)) > max_width:
                chunk = ""
                for ch in word:
                    test_chunk = chunk + ch
                    if (
                        font.getlength(shape_arabic_for_render(test_chunk)) <= max_width
                        or not chunk
                    ):
                        chunk = test_chunk
                    else:
                        lines.append(chunk)
                        chunk = ch
                current = chunk
            else:
                current = word
        if current:
            lines.append(current)
    return lines or [""]


def _draw_star(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    outer_r: float,
    inner_r: float,
    *,
    fill: tuple[int, int, int, int],
    outline: tuple[int, int, int, int] | None = None,
) -> None:
    points: list[tuple[float, float]] = []
    for i in range(10):
        angle = -math.pi / 2 + i * (math.pi / 5)
        r = outer_r if i % 2 == 0 else inner_r
        points.append((cx + r * math.cos(angle), cy + r * math.sin(angle)))
    draw.polygon(points, fill=fill, outline=outline)


def render_official_feedback_card_png(
    *,
    comment: str,
    sender_label: str,
    created_at: str,
    feedback_id: str,
    rating: int | None = None,
    kind: str = "feedback",
    logo_bytes: bytes | None = None,
) -> bytes:
    """Renders an official branded PNG card merging Tobi's logo, 5-star badge, and Arabic letter."""
    width = 900
    pad_x = 42
    content_w = width - (pad_x * 2)

    title_font = _load_font(28)
    subtitle_font = _load_font(19)
    heading_font = _load_font(22)
    body_font = _load_font(21)
    quote_font = _load_font(22)
    meta_font = _load_font(17)

    if kind == "complaint":
        accent = (242, 139, 130, 255)
        badge_bg = (62, 27, 30, 255)
        badge_label = "شكوى رسمية / طلب متابعة"
        intro = "نرفع إلى عنايتكم بلاغاً وشكوى رسمية وردت من أحد مستخدمي تطبيق توبي للمراجعة والمعالجة الفورية:"
        closing = "مع خالص الاحترام، إدارة تطبيق توبي الرسمي — Tobi AI"
    elif kind == "rating":
        accent = (250, 204, 21, 255)
        badge_bg = (45, 36, 16, 255)
        badge_label = "تقييم مستخدم رسمي"
        intro = "يسعدنا إحاطتكم بورود تقييم رسمي جديد من أحد مستخدمي تطبيق توبي عبر واجهة التقييم والملاحظات:"
        closing = "مع خالص التقدير والامتنان، إدارة تطبيق توبي الرسمي — Tobi AI"
    else:
        accent = (168, 199, 250, 255)
        badge_bg = (22, 42, 68, 255)
        badge_label = "ملاحظة رسمية واقتراح"
        intro = "تفضّل أحد مستخدمي تطبيق توبي بمشاركة هذه الملاحظة الرسمية للمراجعة والتطوير:"
        closing = "مع أطيب التحيات، إدارة تطبيق توبي الرسمي — Tobi AI"

    intro_lines = _wrap_for_width(intro, body_font, content_w - 10)
    quote_lines = _wrap_for_width(comment.strip(), quote_font, content_w - 56)
    sender_lines = _wrap_for_width(
        f"المُرسِل: {sender_label}", meta_font, content_w - 36
    )

    header_h = 128
    quote_line_h = 36
    body_line_h = 34
    stars_block_h = 54 if rating is not None else 0
    quote_box_h = max(72, 32 + len(quote_lines) * quote_line_h)
    meta_box_h = 26 + (len(sender_lines) + 2) * 28
    height = (
        header_h
        + 26  # pill row
        + 40  # salutation
        + len(intro_lines) * body_line_h
        + 14
        + stars_block_h
        + quote_box_h
        + 22
        + meta_box_h
        + 68  # closing + bottom padding
    )

    canvas = Image.new("RGBA", (width, height), (14, 23, 38, 255))
    draw = ImageDraw.Draw(canvas)

    # Outer subtle border
    draw.rounded_rectangle(
        (2, 2, width - 3, height - 3),
        radius=26,
        fill=(14, 23, 38, 255),
        outline=(56, 82, 112, 255),
        width=2,
    )

    # Official Gradient Header (Right: dark teal -> Left: vibrant cyan)
    header_img = Image.new("RGBA", (width, header_h), (4, 43, 62, 255))
    header_draw = ImageDraw.Draw(header_img)
    for x in range(width):
        t = 1.0 - (x / max(1, width - 1))
        if t < 0.5:
            lt = t * 2.0
            r = int(4 + (8 - 4) * lt)
            g = int(43 + (105 - 43) * lt)
            b = int(62 + (143 - 62) * lt)
        else:
            lt = (t - 0.5) * 2.0
            r = int(8 + (0 - 8) * lt)
            g = int(105 + (180 - 105) * lt)
            b = int(143 + (238 - 143) * lt)
        header_draw.line([(x, 0), (x, header_h)], fill=(r, g, b, 255))

    header_mask = Image.new("L", (width, header_h), 0)
    mask_draw = ImageDraw.Draw(header_mask)
    mask_draw.rounded_rectangle((2, 2, width - 3, header_h + 24), radius=24, fill=255)
    canvas.paste(header_img, (0, 0), header_mask)

    # Paste App Logo inside crisp white rounded square on right side (RTL)
    logo_raw = logo_bytes if logo_bytes is not None else load_brand_logo_bytes()
    logo_size = 82
    logo_x = width - pad_x - logo_size
    logo_y = (header_h - logo_size) // 2
    draw.rounded_rectangle(
        (logo_x - 3, logo_y - 3, logo_x + logo_size + 3, logo_y + logo_size + 3),
        radius=18,
        fill=(255, 255, 255, 255),
    )
    if logo_raw:
        try:
            with Image.open(io.BytesIO(logo_raw)) as opened_logo:
                logo_rgba = opened_logo.convert("RGBA").resize(
                    (logo_size, logo_size), Image.Resampling.LANCZOS
                )
            logo_mask = Image.new("L", (logo_size, logo_size), 0)
            ImageDraw.Draw(logo_mask).rounded_rectangle(
                (0, 0, logo_size - 1, logo_size - 1), radius=15, fill=255
            )
            canvas.paste(logo_rgba, (logo_x, logo_y), logo_mask)
        except Exception:
            pass

    # Header titles to the left of the logo (RTL)
    title_right_x = logo_x - 20
    draw.text(
        (title_right_x, 30),
        shape_arabic_for_render("تطبيق توبي الرسمي • TOBI AI"),
        font=title_font,
        fill=(255, 255, 255, 255),
        anchor="ra",
    )
    sub_text = (
        "خطاب شكوى رسمي" if kind == "complaint" else "خطاب تقييم وملاحظة رسمي"
    )
    draw.text(
        (title_right_x, 74),
        shape_arabic_for_render(sub_text),
        font=subtitle_font,
        fill=(224, 242, 254, 255),
        anchor="ra",
    )

    y = header_h + 24

    # Category Pill (Right-aligned RTL)
    pill_text = shape_arabic_for_render(badge_label)
    pill_w = int(meta_font.getlength(pill_text)) + 36
    draw.rounded_rectangle(
        (width - pad_x - pill_w, y, width - pad_x, y + 32),
        radius=16,
        fill=badge_bg,
        outline=accent,
        width=1,
    )
    draw.text(
        (width - pad_x - pill_w // 2, y + 16),
        pill_text,
        font=meta_font,
        fill=accent,
        anchor="mm",
    )

    # Stars in top-left if rating present
    if rating is not None:
        clamped = max(1, min(5, int(rating)))
        for idx in range(5):
            cx = pad_x + 14 + idx * 30
            cy = y + 16
            _draw_star(
                draw,
                cx,
                cy,
                11,
                5,
                fill=(250, 204, 21, 255)
                if idx < clamped
                else (71, 85, 105, 255),
            )

    y += 46

    # Salutation
    draw.text(
        (width - pad_x, y),
        shape_arabic_for_render("السلام عليكم ورحمة الله وبركاته،،"),
        font=heading_font,
        fill=(227, 232, 240, 255),
        anchor="ra",
    )
    y += 38

    # Intro lines
    for line in intro_lines:
        draw.text(
            (width - pad_x, y),
            shape_arabic_for_render(line),
            font=body_font,
            fill=(203, 213, 225, 255),
            anchor="ra",
        )
        y += body_line_h
    y += 10

    # Rating Highlight Bar
    if rating is not None:
        clamped = max(1, min(5, int(rating)))
        draw.rounded_rectangle(
            (pad_x, y, width - pad_x, y + 42),
            radius=12,
            fill=(45, 36, 16, 255),
            outline=(250, 204, 21, 140),
            width=1,
        )
        rate_str = _RATING_TEXT.get(clamped, f"التقييم: {clamped} من 5 نجمات")
        draw.text(
            (width - pad_x - 16, y + 21),
            shape_arabic_for_render(f"التقييم الممنوح: {rate_str}"),
            font=meta_font,
            fill=(253, 224, 71, 255),
            anchor="rm",
        )
        y += 54

    # Quoted Note Card
    draw.rounded_rectangle(
        (pad_x, y, width - pad_x, y + quote_box_h),
        radius=16,
        fill=(24, 34, 52, 255),
        outline=(51, 65, 85, 255),
        width=1,
    )
    draw.rounded_rectangle(
        (width - pad_x - 7, y + 10, width - pad_x - 1, y + quote_box_h - 10),
        radius=3,
        fill=accent,
    )
    qy = y + 18
    for idx, qline in enumerate(quote_lines):
        decorated = qline
        if idx == 0:
            decorated = f"«{decorated}"
        if idx == len(quote_lines) - 1:
            decorated = f"{decorated}»"
        draw.text(
            (width - pad_x - 24, qy),
            shape_arabic_for_render(decorated),
            font=quote_font,
            fill=(248, 250, 252, 255),
            anchor="ra",
        )
        qy += quote_line_h
    y += quote_box_h + 18

    # Metadata Block
    draw.rounded_rectangle(
        (pad_x, y, width - pad_x, y + meta_box_h),
        radius=14,
        fill=(18, 28, 45, 255),
        outline=(45, 62, 85, 255),
        width=1,
    )
    my = y + 16
    meta_rows = [*sender_lines, f"التاريخ: {created_at[:19].replace('T', ' ')}", f"المرجع: {feedback_id}"]
    for row_text in meta_rows:
        draw.text(
            (width - pad_x - 16, my),
            shape_arabic_for_render(row_text),
            font=meta_font,
            fill=(148, 163, 184, 255),
            anchor="ra",
        )
        my += 28
    y += meta_box_h + 22

    # Official Sign-off
    draw.text(
        (width - pad_x, y),
        shape_arabic_for_render(closing),
        font=subtitle_font,
        fill=(125, 211, 252, 255),
        anchor="ra",
    )

    out = io.BytesIO()
    canvas.convert("RGB").save(out, format="PNG", optimize=True)
    return out.getvalue()
