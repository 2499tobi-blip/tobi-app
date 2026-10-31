from __future__ import annotations

import io
import json
import uuid
from typing import Any, Literal

import httpx
from fastapi import APIRouter, File, Form, HTTPException, UploadFile
from fastapi import Depends
from fastapi.responses import Response
from PIL import Image, ImageOps, UnidentifiedImageError
from pydantic import BaseModel, Field

from ..config import settings
from ..auth import current_user
from ..validation import read_upload

router = APIRouter(prefix="/images", tags=["images"])
utility_router = APIRouter(prefix="/images", tags=["images"])
_IMAGE_TYPES = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".tif", ".tiff"}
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


@utility_router.post("/transform")
async def transform_image(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
    operation: Literal["resize", "crop", "convert"] = Form(...),
    width: int | None = Form(default=None, ge=1, le=8192),
    height: int | None = Form(default=None, ge=1, le=8192),
    left: int | None = Form(default=None, ge=0),
    top: int | None = Form(default=None, ge=0),
    right: int | None = Form(default=None, ge=8192),
    bottom: int | None = Form(default=None, ge=8192),
    output_format: Literal["PNG", "JPEG", "WEBP"] = Form(default="PNG"),
) -> Response:
    data, _ = await read_upload(file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes)
    image = _open_image(data)
    if operation == "resize":
        if width is None or height is None:
            raise HTTPException(status_code=422, detail="Resize requires width and height")
        if width * height > _MAX_IMAGE_PIXELS:
            raise HTTPException(status_code=413, detail="Resize dimensions exceed the pixel limit")
        image = image.resize((width, height), Image.Resampling.LANCZOS)
    elif operation == "crop":
        if None in (left, top, right, bottom) or left >= right or top >= bottom:
            raise HTTPException(status_code=422, detail="Crop requires a non-empty left,top,right,bottom box")
        if right > image.width or bottom > image.height:
            raise HTTPException(status_code=422, detail="Crop box exceeds image dimensions")
        image = image.crop((left, top, right, bottom))
    if output_format == "JPEG" and image.mode not in {"RGB", "L"}:
        image = image.convert("RGB")
    output = io.BytesIO()
    try:
        image.save(output, format=output_format)
    except OSError as exc:
        raise HTTPException(status_code=422, detail="Image could not be encoded") from exc
    mime = {"PNG": "image/png", "JPEG": "image/jpeg", "WEBP": "image/webp"}[output_format]
    return Response(output.getvalue(), media_type=mime)


@utility_router.post("/remove-background")
async def remove_background(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    data, _ = await read_upload(file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes)
    _open_image(data)
    if settings.rembg_model_path is None or not settings.rembg_model_path.is_file():
        raise HTTPException(
            status_code=503,
            detail="Set REMBG_MODEL_PATH to an already downloaded local ONNX model file.",
        )
    try:
        from rembg import new_session, remove
    except ImportError as exc:
        raise HTTPException(
            status_code=501,
            detail="Background removal is not installed. Install the optional 'rembg' package.",
        ) from exc
    try:
        session = new_session("u2net", model_path=str(settings.rembg_model_path))
        output = remove(data, session=session)
    except Exception as exc:
        raise HTTPException(status_code=502, detail=f"Local rembg processing failed: {exc}") from exc
    if not isinstance(output, bytes):
        raise HTTPException(status_code=502, detail="rembg returned an unsupported image result")
    return Response(output, media_type="image/png")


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
