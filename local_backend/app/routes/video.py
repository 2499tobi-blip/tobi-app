from __future__ import annotations

import asyncio
import base64
import io
import json
import re
import shutil
import subprocess
import tempfile
import zipfile
from pathlib import Path, PurePath
from typing import Any, Literal
from uuid import uuid4

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from fastapi.responses import Response

from ..auth import current_user
from ..config import settings
from ..ollama import plan_ai_video_edit
from ..validation import read_upload

router = APIRouter(prefix="/video", tags=["video"])
_VIDEO_TYPES = {".mp4", ".mov", ".mkv", ".webm", ".avi", ".m4v", ".3gp"}
_MAX_VIDEO_WORKSPACE_BYTES = 120 * 1024 * 1024


def _ffmpeg_bin() -> str:
    found = shutil.which("ffmpeg")
    if found:
        return found
    try:
        import imageio_ffmpeg

        return imageio_ffmpeg.get_ffmpeg_exe()
    except ImportError:
        return "ffmpeg"


def _ffprobe_bin() -> str | None:
    return shutil.which("ffprobe")


def _run(
    arguments: list[str], *, timeout: int = 180, check: bool = True
) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(
            arguments,
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            timeout=timeout,
            check=check,
            shell=False,
        )
    except FileNotFoundError as exc:
        raise HTTPException(
            status_code=503, detail=f"Required executable not found: {arguments[0]}"
        ) from exc
    except subprocess.TimeoutExpired as exc:
        raise HTTPException(
            status_code=504, detail=f"{arguments[0]} processing timed out"
        ) from exc
    except subprocess.CalledProcessError as exc:
        detail = exc.stderr.decode("utf-8", errors="replace")[-2000:]
        raise HTTPException(
            status_code=422, detail=f"ffmpeg processing failed: {detail}"
        ) from exc


def _probe_via_ffmpeg(path: Path) -> dict[str, Any]:
    proc = _run([_ffmpeg_bin(), "-hide_banner", "-i", str(path)], check=False)
    stderr = proc.stderr.decode("utf-8", errors="replace")
    duration_match = re.search(r"Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)", stderr)
    duration_sec: float | None = None
    if duration_match:
        h, m, s = duration_match.groups()
        duration_sec = int(h) * 3600 + int(m) * 60 + float(s)

    video_match = re.search(r"Video:.*?(\d{2,5})x(\d{2,5})", stderr)
    width = int(video_match.group(1)) if video_match else None
    height = int(video_match.group(2)) if video_match else None
    has_audio = bool(re.search(r"Stream #.*Audio:", stderr))
    return {
        "duration": duration_sec,
        "width": width,
        "height": height,
        "has_audio": has_audio,
    }


async def _save_upload(upload: UploadFile, directory: Path) -> Path:
    data, extension = await read_upload(
        upload, allowed_extensions=_VIDEO_TYPES, max_bytes=settings.max_video_bytes
    )
    path = directory / f"{uuid4().hex}{extension}"
    path.write_bytes(data)
    if sum(item.stat().st_size for item in directory.glob("*") if item.is_file()) > _MAX_VIDEO_WORKSPACE_BYTES:
        raise HTTPException(status_code=413, detail="Combined video inputs exceed 120 MiB")
    return path


async def _video_operation(
    upload: UploadFile, operation: str, extra: list[str], output_extension: str
) -> Response:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="video-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(upload, directory)
        output = directory / f"result.{output_extension}"
        _run([_ffmpeg_bin(), "-y", "-nostdin", "-i", str(source), *extra, str(output)])
        if not output.is_file():
            raise HTTPException(status_code=422, detail="ffmpeg produced no output")
        if output.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
            raise HTTPException(status_code=413, detail="Generated video exceeds 120 MiB")
        return Response(output.read_bytes(), media_type={
            "mp4": "video/mp4", "mp3": "audio/mpeg", "jpg": "image/jpeg"
        }.get(output_extension, "application/octet-stream"))


def _execute_video_edit_pipeline(
    source: Path,
    meta: dict[str, Any],
    output: Path,
    *,
    start: float | None,
    duration: float | None,
    speed: float,
    rotate: int,
    flip_horizontal: bool,
    flip_vertical: bool,
    scale_height: int | None,
    filter_preset: str,
    mute: bool,
    crf: int,
) -> Path:
    vf_parts: list[str] = []
    if rotate == 90:
        vf_parts.append("transpose=1")
    elif rotate == 180:
        vf_parts.append("transpose=2,transpose=2")
    elif rotate == 270:
        vf_parts.append("transpose=2")
    if flip_horizontal:
        vf_parts.append("hflip")
    if flip_vertical:
        vf_parts.append("vflip")
    if scale_height is not None:
        even_height = max(144, scale_height - (scale_height % 2))
        vf_parts.append(f"scale=-2:{even_height}")
    if filter_preset == "grayscale":
        vf_parts.append("hue=s=0")
    elif filter_preset == "warm":
        vf_parts.append("eq=saturation=1.22:gamma_r=1.08")
    elif filter_preset == "vivid":
        vf_parts.append("eq=contrast=1.14:saturation=1.36")
    elif filter_preset == "blur":
        vf_parts.append("boxblur=2:1")
    if abs(speed - 1.0) > 0.01:
        vf_parts.append(f"setpts=PTS/{speed}")
    if vf_parts and scale_height is None:
        vf_parts.append("scale=trunc(iw/2)*2:trunc(ih/2)*2")

    args = [_ffmpeg_bin(), "-y", "-nostdin"]
    if start is not None and start > 0:
        args.extend(["-ss", str(start)])
    args.extend(["-i", str(source)])
    if duration is not None:
        args.extend(["-t", str(duration)])
    if vf_parts:
        args.extend(["-vf", ",".join(vf_parts)])
    args.extend(
        ["-c:v", "libx264", "-crf", str(crf), "-preset", "medium", "-pix_fmt", "yuv420p"]
    )
    if mute or not meta["has_audio"]:
        args.append("-an")
    else:
        if abs(speed - 1.0) > 0.01:
            args.extend(["-af", f"atempo={speed}"])
        args.extend(["-c:a", "aac"])
    args.extend(["-movflags", "+faststart", str(output)])

    _run(args)
    if not output.is_file():
        raise HTTPException(status_code=422, detail="ffmpeg produced no output")
    if output.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
        raise HTTPException(status_code=413, detail="Generated video exceeds 120 MiB")
    return output


@router.post("/edit")
async def edit_video(
    file: UploadFile = File(...),
    start: float | None = Form(default=None, ge=0),
    duration: float | None = Form(default=None, gt=0, le=3600),
    speed: float = Form(default=1.0, ge=0.5, le=2.0),
    rotate: int = Form(default=0),
    flip_horizontal: bool = Form(default=False),
    flip_vertical: bool = Form(default=False),
    scale_height: int | None = Form(default=None, ge=144, le=2160),
    filter_preset: Literal["none", "grayscale", "warm", "vivid", "blur"] = Form(default="none"),
    mute: bool = Form(default=False),
    crf: int = Form(default=26, ge=18, le=40),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    if rotate not in {0, 90, 180, 270}:
        raise HTTPException(status_code=422, detail="rotate must be 0, 90, 180, or 270")
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="video-edit-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(file, directory)
        meta = _probe_via_ffmpeg(source)
        output = _execute_video_edit_pipeline(
            source,
            meta,
            directory / "edited.mp4",
            start=start,
            duration=duration,
            speed=speed,
            rotate=rotate,
            flip_horizontal=flip_horizontal,
            flip_vertical=flip_vertical,
            scale_height=scale_height,
            filter_preset=filter_preset,
            mute=mute,
            crf=crf,
        )
        return Response(output.read_bytes(), media_type="video/mp4")


@router.post("/ai-edit")
async def ai_edit_video(
    file: UploadFile = File(...),
    instruction: str = Form(..., min_length=1, max_length=2000),
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="video-ai-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(file, directory)
        meta = _probe_via_ffmpeg(source)
        plan = await plan_ai_video_edit(
            instruction,
            duration=meta["duration"],
            width=meta["width"],
            height=meta["height"],
            has_audio=bool(meta["has_audio"]),
        )
        raw_start = float(plan.get("start") or 0.0)
        raw_duration = float(plan.get("duration") or 0.0)
        speed = max(0.5, min(2.0, float(plan.get("speed") or 1.0)))
        rotate = int(plan.get("rotate") or 0)
        if rotate not in {0, 90, 180, 270}:
            rotate = 0
        raw_scale = int(plan.get("scale_height") or 0)
        scale_height = raw_scale if 144 <= raw_scale <= 2160 else None
        filter_preset = str(plan.get("filter_preset") or "none")
        if filter_preset not in {"none", "grayscale", "warm", "vivid", "blur"}:
            filter_preset = "none"
        crf = max(18, min(40, int(plan.get("crf") or 26)))

        output = _execute_video_edit_pipeline(
            source,
            meta,
            directory / "ai_edited.mp4",
            start=raw_start if raw_start > 0 else None,
            duration=raw_duration if raw_duration > 0 else None,
            speed=speed,
            rotate=rotate,
            flip_horizontal=bool(plan.get("flip_horizontal", False)),
            flip_vertical=bool(plan.get("flip_vertical", False)),
            scale_height=scale_height,
            filter_preset=filter_preset,
            mute=bool(plan.get("mute", False)),
            crf=crf,
        )
        summary = str(
            plan.get("summary_ar") or "تم مونتاج وتعديل الفيديو بالذكاء الاصطناعي بنجاح."
        )
        stem = re.sub(r"[^A-Za-z0-9._-]+", "_", PurePath(file.filename or "video").stem)[:60] or "video"
        summary_b64 = base64.b64encode(summary.encode("utf-8")).decode("ascii")
        return Response(
            output.read_bytes(),
            media_type="video/mp4",
            headers={
                "Content-Disposition": f'attachment; filename="{stem}_ai.mp4"',
                "X-Edit-Summary-B64": summary_b64,
            },
        )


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
        _run([_ffmpeg_bin(), "-y", "-nostdin", "-i", str(source), "-vf",
              f"fps=1/{interval_seconds}", "-frames:v", "100", str(pattern)])
        output = io.BytesIO()
        with zipfile.ZipFile(output, "w", zipfile.ZIP_DEFLATED) as archive:
            for frame in sorted(directory.glob("frame-*.jpg")):
                if output.tell() + frame.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
                    raise HTTPException(status_code=413, detail="Extracted frames exceed 120 MiB")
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
        _run([_ffmpeg_bin(), "-y", "-nostdin", "-f", "concat", "-safe", "0", "-i",
              str(manifest), "-c", "copy", str(output)])
        if output.stat().st_size > _MAX_VIDEO_WORKSPACE_BYTES:
            raise HTTPException(status_code=413, detail="Generated video exceeds 120 MiB")
        return Response(output.read_bytes(), media_type="video/mp4")


@router.post("/probe")
async def probe(
    file: UploadFile = File(...),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="probe-", dir=settings.data_dir) as folder:
        path = await _save_upload(file, Path(folder))
        ffprobe_exe = _ffprobe_bin()
        if ffprobe_exe is not None:
            result = _run(
                [ffprobe_exe, "-v", "error", "-show_format", "-show_streams", "-of", "json", str(path)]
            )
            try:
                payload = json.loads(result.stdout)
            except json.JSONDecodeError as exc:
                raise HTTPException(status_code=502, detail="ffprobe returned invalid JSON") from exc
            streams = payload.get("streams") or []
            video_stream = next((s for s in streams if s.get("codec_type") == "video"), {})
            has_audio = any(s.get("codec_type") == "audio" for s in streams)
            raw_dur = (payload.get("format") or {}).get("duration") or video_stream.get("duration")
            try:
                duration_val = float(raw_dur) if raw_dur is not None else None
            except (TypeError, ValueError):
                duration_val = None
            payload.setdefault("duration", duration_val)
            payload.setdefault("width", video_stream.get("width"))
            payload.setdefault("height", video_stream.get("height"))
            payload.setdefault("has_audio", has_audio)
            return payload
        info = _probe_via_ffmpeg(path)
        return {
            "format": {
                "duration": str(info["duration"]) if info["duration"] is not None else None,
                "size": str(path.stat().st_size),
            },
            "streams": [
                {
                    "codec_type": "video",
                    "width": info["width"],
                    "height": info["height"],
                },
                *(
                    [{"codec_type": "audio"}]
                    if info["has_audio"]
                    else []
                ),
            ],
            **info,
        }


@router.post("/preview-strip")
async def video_preview_strip(
    file: UploadFile = File(...),
    max_frames: int = Form(default=8, ge=3, le=12),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Extracts compact filmstrip keyframes + duration for the visual video timeline trimmer."""
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="strip-", dir=settings.data_dir) as folder:
        directory = Path(folder)
        source = await _save_upload(file, directory)
        info = _probe_via_ffmpeg(source)
        duration = float(info.get("duration") or 0.0)
        if duration <= 0.1:
            duration = 10.0
        interval = max(duration / float(max_frames), 0.25)
        pattern = directory / "thumb-%02d.jpg"
        _run(
            [
                _ffmpeg_bin(),
                "-y",
                "-nostdin",
                "-i",
                str(source),
                "-vf",
                f"fps=1/{interval:.3f},scale=320:-2",
                "-q:v",
                "6",
                "-frames:v",
                str(max_frames),
                str(pattern),
            ],
            timeout=60,
        )
        thumbs = sorted(directory.glob("thumb-*.jpg"))[:max_frames]
        frames: list[dict[str, Any]] = []
        count = max(1, len(thumbs))
        for idx, frame_path in enumerate(thumbs):
            t_sec = round((idx / max(1, count - 1)) * duration, 2) if count > 1 else 0.0
            encoded = base64.b64encode(frame_path.read_bytes()).decode("ascii")
            frames.append({"time": t_sec, "image_b64": encoded})
        return {
            "duration": round(float(info.get("duration") or duration), 2),
            "width": info.get("width"),
            "height": info.get("height"),
            "has_audio": bool(info.get("has_audio")),
            "frames": frames,
        }
