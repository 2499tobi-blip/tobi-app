from __future__ import annotations

import base64
import io
import json
import math
import re
import uuid
from collections import deque
from pathlib import PurePath
from typing import Any, Callable, Literal

import httpx
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response
from PIL import (
    Image,
    ImageChops,
    ImageColor,
    ImageDraw,
    ImageEnhance,
    ImageFilter,
    ImageFont,
    ImageOps,
    UnidentifiedImageError,
)
from pydantic import BaseModel, Field

from ..arabic_pdf import bundled_arabic_font_path, shape_arabic_for_render
from ..auth import current_user
from ..config import settings
from ..ollama import plan_ai_image_edit
from ..validation import read_upload

router = APIRouter(prefix="/images", tags=["images"])
utility_router = APIRouter(prefix="/images", tags=["images"])
_IMAGE_TYPES = {
    ".jpg",
    ".jpeg",
    ".png",
    ".webp",
    ".bmp",
    ".tif",
    ".tiff",
    ".gif",
    ".ico",
}
_MAX_IMAGE_PIXELS = 40_000_000


def _open_image(data: bytes) -> Image.Image:
    try:
        image = Image.open(io.BytesIO(data))
        if image.width * image.height > _MAX_IMAGE_PIXELS:
            raise HTTPException(status_code=413, detail="Image dimensions exceed the pixel limit")
        image.load()
        return ImageOps.exif_transpose(image)
    except UnidentifiedImageError as exc:
        raise HTTPException(status_code=415, detail="Uploaded file is not a supported image") from exc
    except OSError as exc:
        raise HTTPException(status_code=422, detail="Image could not be decoded") from exc


def _apply_rgb_preserving_alpha(
    image: Image.Image, transform: Callable[[Image.Image], Image.Image]
) -> Image.Image:
    alpha = image.getchannel("A") if "A" in image.getbands() else None
    result = transform(image.convert("RGB"))
    if alpha is not None:
        result = result.convert("RGB")
        result.putalpha(alpha)
    return result


def _scale_channels(
    rgb: Image.Image,
    r_fn: Callable[[int], int],
    g_fn: Callable[[int], int],
    b_fn: Callable[[int], int],
) -> Image.Image:
    r, g, b = rgb.split()
    return Image.merge("RGB", (r.point(r_fn), g.point(g_fn), b.point(b_fn)))


def _apply_filter(image: Image.Image, filter_name: str) -> Image.Image:
    if filter_name == "none":
        return image
    if filter_name == "grayscale":
        return _apply_rgb_preserving_alpha(
            image, lambda rgb: ImageOps.grayscale(rgb).convert("RGB")
        )
    if filter_name == "sepia":
        return _apply_rgb_preserving_alpha(
            image,
            lambda rgb: ImageOps.colorize(
                ImageOps.grayscale(rgb), black="#2A180D", white="#F6E2C4"
            ).convert("RGB"),
        )
    if filter_name == "vintage":
        def _vintage(rgb: Image.Image) -> Image.Image:
            toned = ImageEnhance.Contrast(
                ImageEnhance.Color(rgb).enhance(0.72)
            ).enhance(1.16)
            return _scale_channels(
                toned,
                lambda p: min(255, int(p * 1.08 + 8)),
                lambda p: p,
                lambda p: max(0, int(p * 0.88)),
            )

        return _apply_rgb_preserving_alpha(image, _vintage)
    if filter_name == "warm":
        return _apply_rgb_preserving_alpha(
            image,
            lambda rgb: _scale_channels(
                rgb,
                lambda p: min(255, int(p * 1.10 + 10)),
                lambda p: min(255, int(p * 1.03 + 2)),
                lambda p: max(0, int(p * 0.88)),
            ),
        )
    if filter_name == "cool":
        return _apply_rgb_preserving_alpha(
            image,
            lambda rgb: _scale_channels(
                rgb,
                lambda p: max(0, int(p * 0.88)),
                lambda p: min(255, int(p * 1.02)),
                lambda p: min(255, int(p * 1.12 + 8)),
            ),
        )
    if filter_name == "invert":
        return _apply_rgb_preserving_alpha(image, ImageOps.invert)
    if filter_name == "blur":
        return image.filter(ImageFilter.GaussianBlur(radius=2.6))
    if filter_name == "sharpen":
        return image.filter(ImageFilter.SHARPEN)
    if filter_name == "edge":
        return image.filter(ImageFilter.EDGE_ENHANCE_MORE)
    if filter_name == "emboss":
        return _apply_rgb_preserving_alpha(image, lambda rgb: rgb.filter(ImageFilter.EMBOSS))
    if filter_name == "hdr":
        def _hdr(rgb: Image.Image) -> Image.Image:
            balanced = ImageOps.autocontrast(rgb, cutoff=1)
            crisp = balanced.filter(
                ImageFilter.UnsharpMask(radius=2.0, percent=145, threshold=3)
            )
            return ImageEnhance.Color(
                ImageEnhance.Contrast(crisp).enhance(1.12)
            ).enhance(1.22)

        return _apply_rgb_preserving_alpha(image, _hdr)
    if filter_name == "cinematic":
        def _cinematic(rgb: Image.Image) -> Image.Image:
            graded = _scale_channels(
                rgb,
                lambda p: min(255, int(p * 1.06 + 6)) if p > 128 else max(0, int(p * 0.90)),
                lambda p: p,
                lambda p: max(0, int(p * 0.92)) if p > 128 else min(255, int(p * 1.08 + 10)),
            )
            return ImageEnhance.Contrast(graded).enhance(1.16)

        return _apply_rgb_preserving_alpha(image, _cinematic)
    if filter_name == "cartoon":
        def _cartoon(rgb: Image.Image) -> Image.Image:
            smooth = rgb.filter(ImageFilter.MedianFilter(size=3))
            poster = ImageOps.posterize(smooth, 4)
            edges = ImageOps.grayscale(smooth).filter(ImageFilter.FIND_EDGES)
            ink = edges.point(lambda p: 30 if p > 46 else 255).convert("RGB")
            vibrant = ImageEnhance.Color(poster).enhance(1.24)
            return ImageChops.multiply(vibrant, ink)

        return _apply_rgb_preserving_alpha(image, _cartoon)
    if filter_name == "sketch":
        def _sketch(rgb: Image.Image) -> Image.Image:
            gray = ImageOps.grayscale(rgb)
            inv = ImageOps.invert(gray)
            blurred = inv.filter(ImageFilter.GaussianBlur(radius=7))
            sketch_bytes = bytes(
                255 if b == 255 else min(255, (g * 255) // max(1, 255 - b))
                for g, b in zip(gray.tobytes(), blurred.tobytes())
            )
            return Image.frombytes("L", gray.size, sketch_bytes).convert("RGB")

        return _apply_rgb_preserving_alpha(image, _sketch)
    if filter_name == "oil_paint":
        def _oil(rgb: Image.Image) -> Image.Image:
            painted = rgb.filter(ImageFilter.ModeFilter(size=5))
            return ImageEnhance.Contrast(
                ImageEnhance.Color(painted).enhance(1.18)
            ).enhance(1.10)

        return _apply_rgb_preserving_alpha(image, _oil)
    if filter_name == "neon":
        def _neon(rgb: Image.Image) -> Image.Image:
            edges = rgb.filter(ImageFilter.FIND_EDGES)
            glow = _scale_channels(
                edges,
                lambda p: min(255, int(p * 1.4)),
                lambda p: min(255, int(p * 1.9)),
                lambda p: min(255, int(p * 2.2 + 25)),
            ).filter(ImageFilter.GaussianBlur(radius=0.8))
            base = ImageEnhance.Brightness(rgb).enhance(0.45)
            return ImageChops.screen(base, glow)

        return _apply_rgb_preserving_alpha(image, _neon)
    if filter_name == "pixelate":
        def _pixel(rgb: Image.Image) -> Image.Image:
            block = max(6, min(rgb.width, rgb.height) // 28)
            small_w = max(8, rgb.width // block)
            small_h = max(8, rgb.height // block)
            return rgb.resize((small_w, small_h), Image.Resampling.BILINEAR).resize(
                rgb.size, Image.Resampling.NEAREST
            )

        return _apply_rgb_preserving_alpha(image, _pixel)
    return image


def _load_overlay_font(size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    font_path = bundled_arabic_font_path()
    if font_path is not None:
        try:
            return ImageFont.truetype(str(font_path), size=size)
        except OSError:
            pass
    return ImageFont.load_default(size=size)


def _apply_text_overlay(
    image: Image.Image,
    text: str,
    *,
    position: Literal["bottom", "top"] = "bottom",
    text_color: str = "#F8FAFC",
) -> Image.Image:
    cleaned = text.strip()
    if not cleaned:
        return image
    shaped = shape_arabic_for_render(cleaned)
    base = image.convert("RGBA")
    overlay = Image.new("RGBA", base.size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(overlay)
    bar_height = max(44, int(base.height * 0.13))
    top_y = 0 if position == "top" else base.height - bar_height
    draw.rectangle(
        [(0, top_y), (base.width, top_y + bar_height)],
        fill=(10, 16, 30, 185),
    )
    font_size = max(16, int(bar_height * 0.46))
    font = _load_overlay_font(font_size)
    bbox = draw.textbbox((0, 0), shaped, font=font)
    text_w = bbox[2] - bbox[0]
    while text_w > max(60, base.width - 24) and font_size > 12:
        font_size -= 2
        font = _load_overlay_font(font_size)
        bbox = draw.textbbox((0, 0), shaped, font=font)
        text_w = bbox[2] - bbox[0]
    text_h = bbox[3] - bbox[1]
    x = max(12, (base.width - text_w) // 2)
    y = top_y + max(4, (bar_height - text_h) // 2) - bbox[1]
    try:
        rgb = ImageColor.getrgb(text_color)
        fill_rgba = (rgb[0], rgb[1], rgb[2], 245)
    except ValueError:
        fill_rgba = (248, 250, 252, 245)
    draw.text((x, y), shaped, fill=fill_rgba, font=font)
    return Image.alpha_composite(base, overlay)


def _smart_foreground_alpha(image: Image.Image) -> Image.Image:
    """Fast border-seeded foreground cutout mask in pure Pillow."""
    max_side = 150
    w0, h0 = image.size
    if max(w0, h0) > max_side:
        scale = max_side / float(max(w0, h0))
        aw = max(12, int(round(w0 * scale)))
        ah = max(12, int(round(h0 * scale)))
        small = image.convert("RGB").resize((aw, ah), Image.Resampling.BILINEAR)
    else:
        aw, ah = w0, h0
        small = image.convert("RGB")

    px = list(
        small.get_flattened_data()
        if hasattr(small, "get_flattened_data")
        else small.getdata()
    )
    border_indices: list[int] = []
    for x in range(aw):
        border_indices.append(x)
        border_indices.append((ah - 1) * aw + x)
    for y in range(1, ah - 1):
        border_indices.append(y * aw)
        border_indices.append(y * aw + (aw - 1))

    br = sum(px[i][0] for i in border_indices) / len(border_indices)
    bg = sum(px[i][1] for i in border_indices) / len(border_indices)
    bb = sum(px[i][2] for i in border_indices) / len(border_indices)

    border_dists = sorted(
        math.sqrt((px[i][0] - br) ** 2 + (px[i][1] - bg) ** 2 + (px[i][2] - bb) ** 2)
        for i in border_indices
    )
    median_border_spread = border_dists[len(border_dists) // 2]
    tol = min(82.0, max(32.0, median_border_spread * 2.1 + 32.0))
    step_tol = 46.0

    visited = bytearray(aw * ah)
    queue: deque[int] = deque()
    for idx in border_indices:
        if visited[idx]:
            continue
        p = px[idx]
        dist = math.sqrt((p[0] - br) ** 2 + (p[1] - bg) ** 2 + (p[2] - bb) ** 2)
        if dist <= tol * 1.15:
            visited[idx] = 1
            queue.append(idx)

    while queue:
        cur = queue.popleft()
        cx = cur % aw
        cy = cur // aw
        cp = px[cur]
        for nx, ny in ((cx - 1, cy), (cx + 1, cy), (cx, cy - 1), (cx, cy + 1)):
            if nx < 0 or nx >= aw or ny < 0 or ny >= ah:
                continue
            nidx = ny * aw + nx
            if visited[nidx]:
                continue
            np = px[nidx]
            step_dist = math.sqrt(
                (np[0] - cp[0]) ** 2 + (np[1] - cp[1]) ** 2 + (np[2] - cp[2]) ** 2
            )
            bg_dist = math.sqrt((np[0] - br) ** 2 + (np[1] - bg) ** 2 + (np[2] - bb) ** 2)
            if bg_dist <= tol and step_dist <= step_tol:
                visited[nidx] = 1
                queue.append(nidx)

    fg_count = (aw * ah) - sum(visited)
    if fg_count < int(aw * ah * 0.03):
        # Fallback soft oval focus if background matches border almost everywhere
        mask_small = Image.new("L", (aw, ah), 0)
        draw = ImageDraw.Draw(mask_small)
        draw.ellipse(
            [(int(aw * 0.14), int(ah * 0.08)), (int(aw * 0.86), int(ah * 0.92))],
            fill=255,
        )
    else:
        mask_bytes = bytes(0 if visited[i] else 255 for i in range(aw * ah))
        mask_small = Image.frombytes("L", (aw, ah), mask_bytes)
        mask_small = mask_small.filter(ImageFilter.MaxFilter(3)).filter(
            ImageFilter.MinFilter(3)
        )

    mask_small = mask_small.filter(ImageFilter.GaussianBlur(radius=1.1))
    mask = mask_small.resize((w0, h0), Image.Resampling.BICUBIC)
    if "A" in image.getbands():
        mask = ImageChops.darker(mask, image.getchannel("A"))
    return mask


def _studio_backdrop(size: tuple[int, int], spec: str) -> Image.Image:
    w, h = size
    cleaned = spec.strip().lower()
    gradients = {
        "studio_dark": ((24, 38, 69), (7, 11, 20)),
        "studio_gold": ((92, 66, 22), (14, 17, 28)),
        "studio_blue": ((30, 58, 138), (9, 15, 34)),
        "studio_light": ((248, 250, 252), (226, 232, 240)),
    }
    if cleaned in gradients:
        inner, outer = gradients[cleaned]
        bg = Image.new("RGBA", size, outer + (255,))
        glow = Image.new("RGBA", size, (0, 0, 0, 0))
        draw = ImageDraw.Draw(glow)
        draw.ellipse(
            [(int(w * 0.08), int(h * 0.05)), (int(w * 0.92), int(h * 0.95))],
            fill=inner + (235,),
        )
        glow = glow.filter(ImageFilter.GaussianBlur(radius=max(16, int(min(w, h) * 0.22))))
        return Image.alpha_composite(bg, glow)
    try:
        rgb = ImageColor.getrgb(spec)
    except ValueError:
        rgb = (255, 255, 255)
    return Image.new("RGBA", size, rgb + (255,))


def _apply_background_edit(
    image: Image.Image,
    *,
    remove_background: bool,
    bg_color: str,
    portrait_blur: bool,
) -> Image.Image:
    mask = _smart_foreground_alpha(image)
    rgba = image.convert("RGBA")
    if portrait_blur:
        blurred = rgba.filter(ImageFilter.GaussianBlur(radius=max(8, min(rgba.size) // 28)))
        blurred = ImageEnhance.Brightness(blurred.convert("RGB")).enhance(0.92).convert("RGBA")
        fg = rgba.copy()
        fg.putalpha(mask)
        return Image.alpha_composite(blurred, fg)

    cleaned_bg = bg_color.strip().lower()
    if cleaned_bg and cleaned_bg not in {"none", "transparent"}:
        backdrop = _studio_backdrop(rgba.size, bg_color)
        fg = rgba.copy()
        fg.putalpha(mask)
        return Image.alpha_composite(backdrop, fg)

    if remove_background:
        rgba.putalpha(mask)
        return rgba
    return image


def _apply_rounded_corners(image: Image.Image, radius: int) -> Image.Image:
    px = max(0, min(min(image.size) // 2, radius))
    if px <= 0:
        return image
    rgba = image.convert("RGBA")
    rounded = Image.new("L", rgba.size, 0)
    draw = ImageDraw.Draw(rounded)
    draw.rounded_rectangle([(0, 0), (rgba.width - 1, rgba.height - 1)], radius=px, fill=255)
    rgba.putalpha(ImageChops.darker(rgba.getchannel("A"), rounded))
    return rgba


def _apply_crop_preset(image: Image.Image, preset: str) -> Image.Image:
    w, h = image.width, image.height
    if preset == "center_square":
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        return image.crop((left, top, left + side, top + side))
    if preset == "portrait_4_5":
        target_w = min(w, int(h * 0.8))
        target_h = int(target_w / 0.8)
        left = (w - target_w) // 2
        top = (h - target_h) // 2
        return image.crop((left, top, left + target_w, top + target_h))
    if preset == "landscape_16_9":
        target_h = min(h, int(w * 9 / 16))
        target_w = int(target_h * 16 / 9)
        left = (w - target_w) // 2
        top = (h - target_h) // 2
        return image.crop((left, top, left + target_w, top + target_h))
    if preset == "circle_avatar":
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        cropped = image.crop((left, top, left + side, top + side)).convert("RGBA")
        circle_mask = Image.new("L", (side, side), 0)
        ImageDraw.Draw(circle_mask).ellipse([(0, 0), (side - 1, side - 1)], fill=255)
        cropped.putalpha(ImageChops.darker(cropped.getchannel("A"), circle_mask))
        return cropped
    if preset == "top_half" and h > 4:
        return image.crop((0, 0, w, h // 2))
    if preset == "bottom_half" and h > 4:
        return image.crop((0, h // 2, w, h))
    return image


def _apply_vignette(image: Image.Image, strength: float) -> Image.Image:
    clamped = max(0.0, min(1.0, strength))
    if clamped <= 0.02:
        return image
    w, h = image.size
    mask = Image.new("L", (w, h), 0)
    draw = ImageDraw.Draw(mask)
    inset_x = int(w * 0.08)
    inset_y = int(h * 0.08)
    draw.ellipse([(inset_x, inset_y), (w - inset_x, h - inset_y)], fill=255)
    mask = mask.filter(ImageFilter.GaussianBlur(radius=max(12, int(min(w, h) * 0.14))))
    dark = Image.new("RGBA", (w, h), (6, 8, 16, int(190 * clamped)))
    inv_mask = ImageOps.invert(mask)
    dark.putalpha(inv_mask.point(lambda p: int(p * clamped * 0.78)))
    return Image.alpha_composite(image.convert("RGBA"), dark)


def _apply_border(image: Image.Image, border_px: int, color: str) -> Image.Image:
    px = max(0, min(64, border_px))
    if px == 0:
        return image
    try:
        rgb = ImageColor.getrgb(color)
    except ValueError:
        rgb = (245, 184, 65)
    return ImageOps.expand(image.convert("RGB"), border=px, fill=rgb)


def _apply_image_adjustments(
    image: Image.Image,
    *,
    rotate_degrees: float = 0.0,
    flip_horizontal: bool = False,
    flip_vertical: bool = False,
    filter_name: str = "none",
    brightness: float = 1.0,
    contrast: float = 1.0,
    saturation: float = 1.0,
    output_format: str = "PNG",
) -> Image.Image:
    if rotate_degrees % 360 != 0:
        working = image.convert("RGBA") if output_format != "JPEG" else image.convert("RGB")
        image = working.rotate(-rotate_degrees, expand=True, resample=Image.Resampling.BICUBIC)
    if flip_horizontal:
        image = ImageOps.mirror(image)
    if flip_vertical:
        image = ImageOps.flip(image)
    if filter_name != "none":
        image = _apply_filter(image, filter_name)

    if any(abs(v - 1.0) > 0.01 for v in (brightness, contrast, saturation)):
        alpha = image.getchannel("A") if "A" in image.getbands() else None
        rgb = image.convert("RGB")
        if abs(brightness - 1.0) > 0.01:
            rgb = ImageEnhance.Brightness(rgb).enhance(max(0.2, min(2.5, brightness)))
        if abs(contrast - 1.0) > 0.01:
            rgb = ImageEnhance.Contrast(rgb).enhance(max(0.2, min(2.5, contrast)))
        if abs(saturation - 1.0) > 0.01:
            rgb = ImageEnhance.Color(rgb).enhance(max(0.0, min(2.5, saturation)))
        if alpha is not None:
            rgb.putalpha(alpha)
        image = rgb
    return image


@utility_router.post("/inspect")
async def inspect_image(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    data, _ = await read_upload(
        file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes
    )
    image = _open_image(data)
    return {
        "width": image.width,
        "height": image.height,
        "format": image.format or "PNG",
        "mode": image.mode,
        "size_bytes": len(data),
    }


@utility_router.post("/transform")
async def transform_image(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
    operation: Literal[
        "resize", "crop", "convert", "edit", "rotate", "flip", "filter", "adjust"
    ] = Form(default="edit"),
    width: int | None = Form(default=None, ge=1, le=8192),
    height: int | None = Form(default=None, ge=1, le=8192),
    left: int | None = Form(default=None, ge=0),
    top: int | None = Form(default=None, ge=0),
    right: int | None = Form(default=None, ge=1, le=8192),
    bottom: int | None = Form(default=None, ge=1, le=8192),
    rotate_degrees: float = Form(default=0.0, ge=-360.0, le=360.0),
    flip_horizontal: bool = Form(default=False),
    flip_vertical: bool = Form(default=False),
    filter_name: Literal[
        "none",
        "grayscale",
        "sepia",
        "blur",
        "sharpen",
        "edge",
        "vintage",
        "warm",
        "cool",
        "invert",
        "cartoon",
        "sketch",
        "oil_paint",
        "neon",
        "hdr",
        "cinematic",
        "emboss",
        "pixelate",
    ] = Form(default="none"),
    brightness: float = Form(default=1.0, ge=0.2, le=2.5),
    contrast: float = Form(default=1.0, ge=0.2, le=2.5),
    saturation: float = Form(default=1.0, ge=0.0, le=2.5),
    text_overlay: str | None = Form(default=None, max_length=120),
    output_format: Literal["PNG", "JPEG", "WEBP"] = Form(default="PNG"),
) -> Response:
    data, _ = await read_upload(
        file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes
    )
    image = _open_image(data)

    if operation == "resize":
        if width is None or height is None:
            raise HTTPException(status_code=422, detail="Resize requires width and height")
        if width * height > _MAX_IMAGE_PIXELS:
            raise HTTPException(status_code=413, detail="Resize dimensions exceed the pixel limit")
        image = image.resize((width, height), Image.Resampling.LANCZOS)
    elif operation == "crop":
        if None in (left, top, right, bottom) or left >= right or top >= bottom:
            raise HTTPException(
                status_code=422, detail="Crop requires a non-empty left,top,right,bottom box"
            )
        if right > image.width or bottom > image.height:
            raise HTTPException(status_code=422, detail="Crop box exceeds image dimensions")
        image = image.crop((left, top, right, bottom))
    else:
        if all(value is not None for value in (left, top, right, bottom)):
            if left >= right or top >= bottom:
                raise HTTPException(
                    status_code=422, detail="Crop requires a non-empty left,top,right,bottom box"
                )
            if right > image.width or bottom > image.height:
                raise HTTPException(status_code=422, detail="Crop box exceeds image dimensions")
            image = image.crop((left, top, right, bottom))

    image = _apply_image_adjustments(
        image,
        rotate_degrees=rotate_degrees,
        flip_horizontal=flip_horizontal,
        flip_vertical=flip_vertical,
        filter_name=filter_name,
        brightness=brightness,
        contrast=contrast,
        saturation=saturation,
        output_format=output_format,
    )

    if operation != "resize" and width is not None and height is not None:
        if width * height > _MAX_IMAGE_PIXELS:
            raise HTTPException(status_code=413, detail="Resize dimensions exceed the pixel limit")
        image = image.resize((width, height), Image.Resampling.LANCZOS)

    if text_overlay and text_overlay.strip():
        image = _apply_text_overlay(image, text_overlay)

    if output_format == "JPEG" and image.mode not in {"RGB", "L"}:
        image = image.convert("RGB")
    output = io.BytesIO()
    try:
        image.save(output, format=output_format)
    except OSError as exc:
        raise HTTPException(status_code=422, detail="Image could not be encoded") from exc
    mime = {"PNG": "image/png", "JPEG": "image/jpeg", "WEBP": "image/webp"}[output_format]
    return Response(
        output.getvalue(),
        media_type=mime,
        headers={
            "X-Image-Width": str(image.width),
            "X-Image-Height": str(image.height),
        },
    )


@utility_router.post("/ai-edit")
async def ai_edit_image(
    file: UploadFile = File(...),
    instruction: str = Form(..., min_length=1, max_length=2000),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    data, _ = await read_upload(
        file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes
    )
    image = _open_image(data)
    plan = await plan_ai_image_edit(
        instruction,
        width=image.width,
        height=image.height,
        current_format=image.format or "PNG",
    )

    out_fmt = str(plan.get("output_format") or "PNG").upper()
    if out_fmt not in {"PNG", "JPEG", "WEBP"}:
        out_fmt = "PNG"

    remove_bg = bool(plan.get("remove_background", False))
    bg_color = str(plan.get("bg_color") or "").strip()
    portrait_blur = bool(plan.get("portrait_blur", False))
    crop_preset = str(plan.get("crop_preset") or "none")
    rounded_radius = int(plan.get("rounded_radius") or 0)
    needs_alpha = (
        remove_bg
        or crop_preset == "circle_avatar"
        or rounded_radius > 0
        or bg_color.lower() == "transparent"
    )
    if needs_alpha and out_fmt == "JPEG":
        out_fmt = "PNG"

    tw = int(plan.get("target_width") or 0)
    th = int(plan.get("target_height") or 0)
    upscale_factor = max(1.0, min(2.2, float(plan.get("upscale_factor") or 1.0)))

    # Keep ultra-large photos crisp and super responsive when no explicit larger size requested
    if max(image.width, image.height) > 1920 and tw <= 0 and th <= 0 and upscale_factor <= 1.01:
        image.thumbnail((1920, 1920), Image.Resampling.LANCZOS)

    if crop_preset != "none":
        image = _apply_crop_preset(image, crop_preset)

    if remove_bg or portrait_blur or (bg_color and bg_color.lower() != "none"):
        image = _apply_background_edit(
            image,
            remove_background=remove_bg,
            bg_color=bg_color,
            portrait_blur=portrait_blur,
        )

    if bool(plan.get("denoise", False)):
        image = _apply_rgb_preserving_alpha(
            image, lambda rgb: rgb.filter(ImageFilter.MedianFilter(size=3))
        )

    if bool(plan.get("auto_enhance", False)):
        image = _apply_rgb_preserving_alpha(
            image,
            lambda rgb: ImageEnhance.Sharpness(
                ImageEnhance.Brightness(ImageOps.autocontrast(rgb, cutoff=1)).enhance(1.04)
            ).enhance(1.16),
        )

    image = _apply_image_adjustments(
        image,
        rotate_degrees=float(plan.get("rotate_degrees") or 0.0),
        flip_horizontal=bool(plan.get("flip_horizontal", False)),
        flip_vertical=bool(plan.get("flip_vertical", False)),
        filter_name=str(plan.get("filter_name") or "none"),
        brightness=float(plan.get("brightness") or 1.0),
        contrast=float(plan.get("contrast") or 1.0),
        saturation=float(plan.get("saturation") or 1.0),
        output_format=out_fmt,
    )

    vignette = float(plan.get("vignette") or 0.0)
    if vignette > 0.02:
        image = _apply_vignette(image, vignette)

    if upscale_factor > 1.05 and tw <= 0 and th <= 0:
        uw = min(4096, max(1, int(round(image.width * upscale_factor))))
        uh = min(4096, max(1, int(round(image.height * upscale_factor))))
        if uw * uh <= _MAX_IMAGE_PIXELS:
            image = image.resize((uw, uh), Image.Resampling.LANCZOS)
            image = _apply_rgb_preserving_alpha(
                image,
                lambda rgb: rgb.filter(
                    ImageFilter.UnsharpMask(radius=1.3, percent=95, threshold=2)
                ),
            )
    elif tw > 0 or th > 0:
        if tw > 0 and th <= 0:
            th = max(1, int(round(image.height * (tw / image.width))))
        elif th > 0 and tw <= 0:
            tw = max(1, int(round(image.width * (th / image.height))))
        tw = min(4096, max(1, tw))
        th = min(4096, max(1, th))
        if tw * th <= _MAX_IMAGE_PIXELS:
            image = image.resize((tw, th), Image.Resampling.LANCZOS)

    border_px = int(plan.get("border_px") or 0)
    if border_px > 0:
        image = _apply_border(
            image, border_px, str(plan.get("border_color") or "#F5B841")
        )

    if rounded_radius > 0:
        image = _apply_rounded_corners(image, rounded_radius)

    txt_color = str(plan.get("text_color") or "#F8FAFC")
    top_text = str(plan.get("top_text") or "").strip()[:120]
    if top_text:
        image = _apply_text_overlay(
            image, top_text, position="top", text_color=txt_color
        )

    overlay_text = str(plan.get("text_overlay") or "").strip()[:120]
    if overlay_text:
        image = _apply_text_overlay(
            image, overlay_text, position="bottom", text_color=txt_color
        )

    if out_fmt == "JPEG" and image.mode not in {"RGB", "L"}:
        image = image.convert("RGB")
    output = io.BytesIO()
    try:
        image.save(output, format=out_fmt)
    except OSError as exc:
        raise HTTPException(status_code=422, detail="Image could not be encoded") from exc

    mime = {"PNG": "image/png", "JPEG": "image/jpeg", "WEBP": "image/webp"}[out_fmt]
    ext = {"PNG": ".png", "JPEG": ".jpg", "WEBP": ".webp"}[out_fmt]
    stem = re.sub(r"[^A-Za-z0-9._-]+", "_", PurePath(file.filename or "image").stem)[:60] or "image"
    return {
        "filename": f"{stem}_ai{ext}",
        "mime_type": mime,
        "format": out_fmt.lower(),
        "width": image.width,
        "height": image.height,
        "summary": str(plan.get("summary_ar") or "تم تعديل الصورة بالذكاء الاصطناعي بنجاح."),
        "plan": plan,
        "image_base64": base64.b64encode(output.getvalue()).decode("ascii"),
    }


@utility_router.post("/remove-background")
async def remove_background(
    file: UploadFile = File(...),
    bg_color: str = Form(default="transparent", max_length=40),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    data, _ = await read_upload(
        file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes
    )
    image = _open_image(data)
    if settings.rembg_model_path is not None and settings.rembg_model_path.is_file():
        try:
            from rembg import new_session, remove

            session = new_session("u2net", model_path=str(settings.rembg_model_path))
            output = remove(data, session=session)
            if isinstance(output, bytes):
                if bg_color.strip().lower() in {"", "transparent", "none"}:
                    return Response(output, media_type="image/png")
                image = _open_image(output)
        except Exception:
            pass

    cutout = _apply_background_edit(
        image,
        remove_background=True,
        bg_color=bg_color,
        portrait_blur=False,
    )
    buf = io.BytesIO()
    cutout.save(buf, format="PNG")
    return Response(
        buf.getvalue(),
        media_type="image/png",
        headers={"Content-Disposition": 'attachment; filename="no_bg.png"'},
    )


class ComfyRequest(BaseModel):
    mode: Literal["generate", "edit"]
    workflow: dict[str, Any] = Field(min_length=1)


@router.post("/comfy")
async def comfyui(request: ComfyRequest) -> dict[str, Any]:
    if len(json.dumps(request.workflow)) > 2_000_000:
        raise HTTPException(status_code=413, detail="ComfyUI workflow exceeds 2 MB")
    try:
        async with httpx.AsyncClient(timeout=30) as client:
            response = await client.post(
                f"{settings.comfyui_base_url}/prompt", json={"prompt": request.workflow}
            )
            response.raise_for_status()
            payload = response.json()
    except httpx.ConnectError as exc:
        raise HTTPException(status_code=503, detail="Cannot connect to local ComfyUI") from exc
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Local ComfyUI request timed out") from exc
    except httpx.HTTPStatusError as exc:
        raise HTTPException(status_code=502, detail=f"ComfyUI returned HTTP {exc.response.status_code}") from exc
    except (httpx.DecodingError, json.JSONDecodeError) as exc:
        raise HTTPException(status_code=502, detail="ComfyUI returned invalid JSON") from exc
    if not isinstance(payload, dict) or not payload.get("prompt_id"):
        raise HTTPException(status_code=502, detail="ComfyUI did not return a prompt_id")
    return {"mode": request.mode, **payload}


@router.post("/comfy/upload-image")
async def upload_comfy_image(file: UploadFile = File(...)) -> dict[str, Any]:
    data, extension = await read_upload(
        file, allowed_extensions={".jpg", ".jpeg", ".png", ".webp"},
        max_bytes=settings.max_image_bytes,
    )
    _open_image(data)
    content_type = {
        ".jpg": "image/jpeg", ".jpeg": "image/jpeg",
        ".png": "image/png", ".webp": "image/webp",
    }[extension]
    filename = f"local-{uuid.uuid4().hex}{extension}"
    try:
        async with httpx.AsyncClient(timeout=30) as client:
            response = await client.post(
                f"{settings.comfyui_base_url}/upload/image",
                files={"image": (filename, data, content_type)},
                data={"overwrite": "true"},
            )
            response.raise_for_status()
            payload = response.json()
    except httpx.ConnectError as exc:
        raise HTTPException(status_code=503, detail="Cannot connect to local ComfyUI") from exc
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Local ComfyUI upload timed out") from exc
    except httpx.HTTPStatusError as exc:
        raise HTTPException(status_code=502, detail=f"ComfyUI returned HTTP {exc.response.status_code}") from exc
    except (httpx.DecodingError, json.JSONDecodeError) as exc:
        raise HTTPException(status_code=502, detail="ComfyUI returned invalid JSON") from exc
    if not isinstance(payload, dict) or not isinstance(payload.get("name"), str):
        raise HTTPException(status_code=502, detail="ComfyUI did not return an uploaded image name")
    return payload
