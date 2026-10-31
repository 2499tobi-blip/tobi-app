from __future__ import annotations

import asyncio
import io
import json
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path
from typing import Any
from uuid import uuid4

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response

from ..config import settings
from ..auth import current_user
from ..validation import read_upload

router = APIRouter(prefix="/video", tags=["video"])
_VIDEO_TYPES = {".mp4", ".mov", ".mkv", ".webm", ".avi", ".m4v"}
_MAX_VIDEO_WORKSPACE_BYTES = 100 * 1024 * 1024


def _run(arguments: list[str], timeout: int = 120) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(
            arguments, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE,
            stderr=subprocess.PIPE, timeout=timeout, check=True, shell=False,
        )
    except FileNotFoundError as exc:
        raise HTTPException(status_code=503, detail=f"Required executable not found: {arguments[0]}") from exc
    except subprocess.TimeoutExpired as exc:
        raise HTTPException(status_code=504, detail=f"{arguments[0]} processing timed out") from exc
    except subprocess.CalledProcessError as exc:
        detail = exc.stderr.decode("utf-8", errors="replace")[-2000:]
        raise HTTPException(status_code=422, detail=f"ffmpeg processing failed: {detail}") from exc


async def _save_upload(upload: UploadFile, directory: Path) -> Path:
    data, extension = await read_upload(
        upload, allowed_extensions=_VIDEO_TYPES, max_bytes=settings.max_video_bytes
    )
    path = directory / f"{uuid4().hex}{extension}"
    path.write_bytes(data)
    if sum(item.stat().st_size for item in directory.glob("*") if item.is_file()) > _MAX_VIDEO_WORKSPACE_BYTES:
        raise HTTPException(status_code=413, detail="Combined video inputs exceed 100 MiB")
    return path


async def _video_operation(
    upload: UploadFile, operation: str, extra: list[str], output_extension: str
) -> Response:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="video-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(upload, directory)
        output = directory / f"result.{output_extension}"
        _run(["ffmpeg", "-y", "-nostdin", "-i", str(source), *extra, str(output)])
        if not output.is_file():
            raise HTTPException(status_code=422, detail="ffmpeg produced no output")
        if output.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
            raise HTTPException(status_code=413, detail="Generated video exceeds 100 MiB")
        return Response(output.read_bytes(), media_type={
            "mp4": "video/mp4", "mp3": "audio/mpeg", "jpg": "image/jpeg"
        }.get(output_extension, "application/octet-stream"))


@router.post("/trim")
async def trim(
    file: UploadFile = File(...), start: float = Form(..., ge=0),
    duration: float = Form(..., gt=0, le=3600),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    return await _video_operation(
        file, "trim", ["-ss", str(start), "-t", str(duration), "-c:v", "libx264",
                       "-c:a", "aac"], "mp4"
    )


@router.post("/compress")
async def compress(
    file: UploadFile = File(...),
    crf: int = Form(default=28, ge=18, le=40),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    return await _video_operation(
        file, "compress", ["-c:v", "libx264", "-crf", str(crf), "-preset", "medium",
                           "-c:a", "aac", "-movflags", "+faststart"], "mp4"
    )


@router.post("/extract-audio")
async def extract_audio(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    return await _video_operation(file, "extract audio", ["-vn", "-c:a", "libmp3lame"], "mp3")


@router.post("/extract-frames")
async def extract_frames(
    file: UploadFile = File(...), interval_seconds: float = Form(default=1, gt=0, le=3600),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="frames-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(file, directory)
        pattern = directory / "frame-%03d.jpg"
        _run(["ffmpeg", "-y", "-nostdin", "-i", str(source), "-vf",
              f"fps=1/{interval_seconds}", "-frames:v", "100", str(pattern)])
        output = io.BytesIO()
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
            for frame in sorted(directory.glob("frame-*.jpg")):
                if output.tell() + frame.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
                    raise HTTPException(status_code=413, detail="Extracted frames exceed 100 MiB")
                archive.write(frame, frame.name)
        return Response(output.getvalue(), media_type="application/zip")


@router.post("/concat")
async def concat(
    files: list[UploadFile] = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    if not 2 <= len(files) <= 10:
        raise HTTPException(status_code=422, detail="Provide between 2 and 10 video files")
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="concat-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        paths = [await _save_upload(item, directory) for item in files]
        if len({path.suffix for path in paths}) != 1:
            raise HTTPException(status_code=422, detail="All videos must have the same file extension")
        manifest = directory / "inputs.txt"
        manifest.write_text(
            "".join(f"file '{path.name}'\n" for path in paths), encoding="utf-8"
        )
        output = directory / "result.mp4"
        _run(["ffmpeg", "-y", "-nostdin", "-f", "concat", "-safe", "0", "-i",
              str(manifest), "-c", "copy", str(output)])
        if output.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
            raise HTTPException(status_code=413, detail="Generated video exceeds 100 MiB")
        return Response(output.read_bytes(), media_type="video/mp4")


@router.post("/probe")
async def probe(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="probe-", dir=settings.data_dir) as folder:
        path = await _save_upload(file, Path(folder))
        result = _run(["ffprobe", "-v", "error", "-show_format", "-show_streams", "-of",
                       "json", str(path)])
        try:
            return json.loads(result.stdout)
        except json.JSONDecodeError as exc:
            raise HTTPException(status_code=502, detail="ffprobe returned invalid JSON") from exc
