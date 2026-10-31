from __future__ import annotations

from typing import Any

from fastapi import APIRouter, File, Form, HTTPException, UploadFile

from ..config import settings
from ..validation import read_upload

router = APIRouter(prefix="/audio", tags=["audio"])
_AUDIO_TYPES = {".wav", ".mp3", ".m4a", ".flac", ".ogg", ".webm", ".mp4"}


@router.post("/transcribe")
async def transcribe(
    file: UploadFile = File(...), language: str | None = Form(default=None, max_length=20),
) -> dict[str, Any]:
    data, extension = await read_upload(
        file, allowed_extensions=_AUDIO_TYPES, max_bytes=settings.max_audio_bytes
    )
    if settings.whisper_model_path is None:
        raise HTTPException(
            status_code=503,
            detail="Set FASTER_WHISPER_MODEL_PATH to a local faster-whisper model directory.",
        )
    if not settings.whisper_model_path.is_dir():
        raise HTTPException(status_code=503, detail="Configured faster-whisper model path does not exist")
    try:
        from faster_whisper import WhisperModel
    except ImportError as exc:
        raise HTTPException(
            status_code=501,
            detail="Transcription is not installed. Install the optional 'faster-whisper' package.",
        ) from exc
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    import tempfile
    from pathlib import Path

    with tempfile.TemporaryDirectory(prefix="audio-", dir=settings.data_dir) as folder:
        audio_path = Path(folder) / f"input{extension}"
        audio_path.write_bytes(data)
        model = WhisperModel(str(settings.whisper_model_path), device="cpu", compute_type="int8")
        segments, info = model.transcribe(str(audio_path), language=language, vad_filter=True)
        transcript = " ".join(segment.text.strip() for segment in segments).strip()
    return {"text": transcript, "language": info.language, "duration": info.duration}
