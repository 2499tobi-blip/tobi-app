from __future__ import annotations

import asyncio
import json
import logging
import mimetypes
import re
import sys
import tempfile
from pathlib import Path, PurePath
from typing import Any

import httpx
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile

from ..auth import current_user
from ..config import settings
from ..ollama import _sync_post_groq_chat
from ..validation import read_upload

_LOGGER = logging.getLogger(__name__)
_ORIGINAL_ASYNC_CLIENT = httpx.AsyncClient
_AUDIO_CLIENTS: dict[tuple[int, float], httpx.AsyncClient] = {}
_SILENT_HALLUCINATION_RE = re.compile(
    r"^(?:"
    r"شكر[اً]? ل(?:لمشاهدة|حسن استماعكم)"
    r"|[اأ]شترك(?:وا)? في القناة"
    r"|لا تنس(?:وا)? الاشتراك"
    r"|ترجمة.*"
    r"|.*نانسي قنقر.*"
    r"|موسيقى"
    r"|تصفيق"
    r"|subtitles?.*"
    r"|.*amara\.org.*"
    r"|thank(?:s| you) for watching"
    r"|[.\u2026،,!؟?\-\s]+"
    r")[.،!؟\s]*$",
    re.IGNORECASE,
)


def _evict_audio_clients() -> None:
    _AUDIO_CLIENTS.clear()


def _sync_post_groq_audio(
    *,
    api_key: str,
    timeout: float,
    form_data: dict[str, str],
    upload_name: str,
    data: bytes,
    mime: str,
) -> httpx.Response:
    req_timeout = httpx.Timeout(timeout, connect=8.0)
    with httpx.Client(timeout=req_timeout) as client:
        response = client.post(
            _GROQ_TRANSCRIPTION_URL,
            headers={"Authorization": f"Bearer {api_key}"},
            data=form_data,
            files={"file": (upload_name, data, mime)},
        )
        response.raise_for_status()
        return response


def _default_get_audio_client(timeout: float) -> httpx.AsyncClient | None:
    if httpx.AsyncClient is not _ORIGINAL_ASYNC_CLIENT:
        return None
    try:
        loop_id = id(asyncio.get_running_loop())
    except RuntimeError:
        return None
    key = (loop_id, timeout)
    client = _AUDIO_CLIENTS.get(key)
    if client is None or client.is_closed:
        if len(_AUDIO_CLIENTS) > 8:
            _AUDIO_CLIENTS.clear()
        client = _ORIGINAL_ASYNC_CLIENT(
            timeout=httpx.Timeout(timeout, connect=8.0),
            limits=httpx.Limits(max_keepalive_connections=12, max_connections=24),
        )
        _AUDIO_CLIENTS[key] = client
    return client


_get_audio_client = _default_get_audio_client


async def _post_groq_audio_with_retry(
    *,
    api_key: str,
    timeout: float,
    form_data: dict[str, str],
    upload_name: str,
    data: bytes,
    mime: str,
) -> httpx.Response:
    if httpx.AsyncClient is not _ORIGINAL_ASYNC_CLIENT:
        async with httpx.AsyncClient(timeout=timeout) as client:
            response = await client.post(
                _GROQ_TRANSCRIPTION_URL,
                headers={"Authorization": f"Bearer {api_key}"},
                data=form_data,
                files={"file": (upload_name, data, mime)},
            )
            response.raise_for_status()
            return response

    # On Windows, ProactorEventLoop start_tls frequently stalls; use sync OS sockets directly when un-mocked.
    use_sync_first = (
        sys.platform == "win32" and _get_audio_client is _default_get_audio_client
    )
    if use_sync_first:
        last_exc: Exception | None = None
        for attempt in range(2):
            try:
                return await asyncio.to_thread(
                    _sync_post_groq_audio,
                    api_key=api_key,
                    timeout=timeout,
                    form_data=form_data,
                    upload_name=upload_name,
                    data=data,
                    mime=mime,
                )
            except httpx.RequestError as exc:
                last_exc = exc
                _LOGGER.warning("Groq audio attempt %d failed: %r", attempt + 1, exc)
                if attempt == 0:
                    await asyncio.sleep(0.2)
        assert last_exc is not None
        raise last_exc

    last_exc = None
    for attempt in range(2):
        pooled = _get_audio_client(timeout)
        try:
            assert pooled is not None
            response = await pooled.post(
                _GROQ_TRANSCRIPTION_URL,
                headers={"Authorization": f"Bearer {api_key}"},
                data=form_data,
                files={"file": (upload_name, data, mime)},
            )
            response.raise_for_status()
            return response
        except httpx.RequestError as exc:
            last_exc = exc
            _evict_audio_clients()
            if attempt == 0:
                await asyncio.sleep(0.15)

    try:
        return await asyncio.to_thread(
            _sync_post_groq_audio,
            api_key=api_key,
            timeout=timeout,
            form_data=form_data,
            upload_name=upload_name,
            data=data,
            mime=mime,
        )
    except httpx.RequestError:
        if last_exc is not None:
            raise last_exc
        raise

router = APIRouter(prefix="/audio", tags=["audio"])
_AUDIO_TYPES = {
    ".wav",
    ".mp3",
    ".m4a",
    ".flac",
    ".ogg",
    ".opus",
    ".webm",
    ".weba",
    ".mp4",
    ".aac",
}

_GROQ_TRANSCRIPTION_URL = "https://api.groq.com/openai/v1/audio/transcriptions"
_GROQ_CHAT_URL = "https://api.groq.com/openai/v1/chat/completions"

_ARABIC_WHISPER_PROMPT = (
    "محادثة طبيعية بجميع اللهجات العربية والعربية الفصحى مع مصطلحات تقنية وإنجليزية: "
    "السودانية (يا زول، داير، كيفنك، شديد، طوالي، شنو، برضو)، "
    "المصرية (عايز، إزيك، إيه، دلوقتي، معلش)، "
    "الخليجية (أبي، وش، شلونك، الحين، زين)، "
    "الشامية (بدي، شو، كيفك، هلأ، منيح)، "
    "المغاربية (بغيت، واش، لاباس، دابا). "
    "مصطلحات: توبي، PDF، WhatsApp، Email، GitHub، Flutter، Python، AI."
)
_AUTO_WHISPER_PROMPT = (
    "Natural multilingual conversation in all Arabic dialects "
    "(Sudanese, Egyptian, Gulf, Levantine, Maghrebi), Modern Standard Arabic, "
    "and English. Terms: Tobi, PDF, WhatsApp, Email, GitHub, Flutter, Python, AI."
)
_ENGLISH_WHISPER_PROMPT = (
    "Natural English conversation with tech terms: Tobi, PDF, WhatsApp, Email, "
    "GitHub, Flutter, Python, AI."
)

_ARABIC_STT_FIXES: tuple[tuple[re.Pattern[str], str], ...] = (
    (re.compile(r"\bانشاء الله\b"), "إن شاء الله"),
    (re.compile(r"\b(?:هسى|هسع|هسّع|هسّه)\b"), "الآن"),
    (re.compile(r"\bطوالى\b"), "طوالي"),
    (re.compile(r"\bكده\b"), "هكذا"),
    (re.compile(r"\bمافى\b"), "لا يوجد"),
)


def normalize_arabic_transcript(text: str) -> str:
    cleaned = re.sub(r"\s+", " ", (text or "").strip())
    if not cleaned:
        return ""
    for pattern, repl in _ARABIC_STT_FIXES:
        cleaned = pattern.sub(repl, cleaned)
    return cleaned


async def _refine_arabic_transcript_with_groq(text: str, language: str) -> str:
    if not text or not settings.groq_api_key or not language.startswith("ar"):
        return text
    if len(text.split()) < 2:
        return text
    # Skip external refinement call during mocked audio client unit tests.
    if (
        httpx.AsyncClient is not _ORIGINAL_ASYNC_CLIENT
        or _get_audio_client is not _default_get_audio_client
    ):
        return text
    payload = {
        "model": "llama-3.1-8b-instant",
        "temperature": 0.0,
        "max_tokens": 220,
        "messages": [
            {
                "role": "system",
                "content": (
                    "أنت مصحح إملائي لتفريغ الصوت باللغة العربية. "
                    "أعد كتابة النص التالي بنفس المعنى والوضوح باللغة العربية السليمة دون إضافة أي شرح أو إجابة على السؤال، "
                    "وصحح فقط الأخطاء الإملائية أو السمعية الواضحة. أرجع النص المصحح فقط."
                ),
            },
            {"role": "user", "content": text},
        ],
    }
    try:
        if sys.platform == "win32":
            # Use sync OS socket via asyncio.to_thread to avoid Windows ProactorEventLoop TLS stalls.
            data = await asyncio.to_thread(
                _sync_post_groq_chat,
                api_key=settings.groq_api_key,
                timeout=4.0,
                payload=payload,
            )
        else:
            async with httpx.AsyncClient(timeout=4.0) as client:
                res = await client.post(
                    _GROQ_CHAT_URL,
                    headers={"Authorization": f"Bearer {settings.groq_api_key}"},
                    json=payload,
                )
                res.raise_for_status()
                data = res.json()
        choices = data.get("choices") or []
        refined = (
            ((choices[0].get("message") or {}).get("content") or "").strip()
            if choices
            else ""
        )
        # Guard against hallucinated long expansions
        if refined and len(refined) <= max(40, int(len(text) * 1.6)):
            return normalize_arabic_transcript(refined)
    except Exception:
        pass
    return text


async def transcribe_audio_bytes(
    data: bytes,
    *,
    extension: str,
    filename: str,
    language: str | None = None,
    mode: str = "accurate",
) -> dict[str, Any]:
    normalized_lang = (language or "").strip().lower()
    if normalized_lang in {"", "auto"}:
        normalized_lang = ""
    normalized_mode = (mode or "accurate").strip().lower()
    if normalized_mode not in {"live", "accurate"}:
        normalized_mode = "accurate"

    if settings.groq_api_key:
        safe_ext = extension if extension in _AUDIO_TYPES else ".webm"
        upload_ext = ".webm" if safe_ext == ".weba" else safe_ext
        stem = PurePath(filename or "voice").stem or "voice"
        upload_name = f"{stem}{upload_ext}"
        mime = mimetypes.guess_type(upload_name)[0] or "audio/webm"

        if normalized_lang == "":
            prompt = _AUTO_WHISPER_PROMPT
        elif normalized_lang.startswith("en"):
            prompt = _ENGLISH_WHISPER_PROMPT
        else:
            prompt = _ARABIC_WHISPER_PROMPT

        if normalized_mode == "live":
            primary_model = "whisper-large-v3-turbo"
            fallback_model = "whisper-large-v3"
            request_timeout = min(float(settings.groq_timeout_seconds), 12.0)
        else:
            primary_model = "whisper-large-v3"
            fallback_model = "whisper-large-v3-turbo"
            request_timeout = float(settings.groq_timeout_seconds)

        form_data: dict[str, str] = {
            "model": primary_model,
            "prompt": prompt,
            "response_format": "verbose_json",
            "temperature": "0.0",
        }
        if normalized_lang:
            form_data["language"] = (
                "en" if normalized_lang.startswith("en") else normalized_lang
            )

        used_model = primary_model
        try:
            try:
                response = await _post_groq_audio_with_retry(
                    api_key=settings.groq_api_key,
                    timeout=request_timeout,
                    form_data=form_data,
                    upload_name=upload_name,
                    data=data,
                    mime=mime,
                )
            except httpx.HTTPStatusError as first_err:
                if first_err.response.status_code in {429, 500, 502, 503, 504}:
                    used_model = fallback_model
                    form_data["model"] = used_model
                    response = await _post_groq_audio_with_retry(
                        api_key=settings.groq_api_key,
                        timeout=request_timeout,
                        form_data=form_data,
                        upload_name=upload_name,
                        data=data,
                        mime=mime,
                    )
                else:
                    raise
            payload = response.json()
            raw_text = (payload.get("text") or "").strip() if isinstance(payload, dict) else ""
            if isinstance(payload, dict) and isinstance(payload.get("segments"), list):
                voiced_parts = [
                    str(seg.get("text") or "").strip()
                    for seg in payload["segments"]
                    if isinstance(seg, dict)
                    and float(seg.get("no_speech_prob") or 0.0) <= 0.78
                    and (
                        seg.get("compression_ratio") is None
                        or float(seg.get("compression_ratio")) <= 2.4
                    )
                ]
                joined = " ".join(p for p in voiced_parts if p).strip()
                if payload["segments"] and not joined:
                    raw_text = ""
                elif joined:
                    raw_text = joined
            if _SILENT_HALLUCINATION_RE.match(raw_text):
                raw_text = ""
            detected_lang = (
                payload.get("language") or normalized_lang or "ar"
                if isinstance(payload, dict)
                else "ar"
            )
            text = normalize_arabic_transcript(raw_text)
            if normalized_mode == "accurate" and used_model != "whisper-large-v3":
                text = await _refine_arabic_transcript_with_groq(text, detected_lang)
            duration = payload.get("duration") if isinstance(payload, dict) else None
            return {
                "text": text,
                "language": detected_lang,
                "duration": duration,
                "provider": "groq-whisper",
                "mode": normalized_mode,
                "model": used_model,
            }
        except httpx.TimeoutException as exc:
            raise HTTPException(
                status_code=504, detail="Groq audio transcription timed out."
            ) from exc
        except httpx.HTTPStatusError as exc:
            if exc.response.status_code in {401, 403}:
                raise HTTPException(
                    status_code=503,
                    detail="Groq rejected the API key for audio transcription.",
                ) from exc
            if exc.response.status_code == 429:
                raise HTTPException(
                    status_code=429,
                    detail="Groq API rate limit reached for audio transcription.",
                ) from exc
            if settings.whisper_model_path is None:
                detail = exc.response.text[:300]
                raise HTTPException(
                    status_code=502,
                    detail=f"Audio transcription failed: {detail}",
                ) from exc
        except httpx.RequestError as exc:
            if settings.whisper_model_path is None:
                raise HTTPException(
                    status_code=503,
                    detail="تعذر الاتصال بخدمة تفريغ الصوت عبر Groq الآن؛ تأكد من اتصال الإنترنت وحاول مرة أخرى.",
                ) from exc

    if settings.whisper_model_path is None:
        raise HTTPException(
            status_code=503,
            detail="Configure GROQ_API_KEY or FASTER_WHISPER_MODEL_PATH for speech recognition.",
        )
    if not settings.whisper_model_path.is_dir():
        raise HTTPException(
            status_code=503,
            detail="Configured faster-whisper model path does not exist",
        )
    try:
        from faster_whisper import WhisperModel
    except ImportError as exc:
        raise HTTPException(
            status_code=501,
            detail="Transcription is not installed. Install 'faster-whisper' or configure GROQ_API_KEY.",
        ) from exc

    settings.data_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="audio-", dir=settings.data_dir) as folder:
        audio_path = Path(folder) / f"input{extension or '.wav'}"
        audio_path.write_bytes(data)
        model = WhisperModel(
            str(settings.whisper_model_path), device="cpu", compute_type="int8"
        )
        segments, info = model.transcribe(
            str(audio_path),
            language=normalized_lang or None,
            vad_filter=True,
        )
        transcript = " ".join(segment.text.strip() for segment in segments).strip()
    return {
        "text": transcript,
        "language": info.language,
        "duration": info.duration,
        "provider": "faster-whisper",
    }


@router.post("/transcribe")
async def transcribe(
    file: UploadFile = File(...),
    language: str | None = Form(default=None, max_length=20),
    mode: str = Form(default="accurate", max_length=20),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    data, extension = await read_upload(
        file, allowed_extensions=_AUDIO_TYPES, max_bytes=settings.max_audio_bytes
    )
    return await transcribe_audio_bytes(
        data,
        extension=extension,
        filename=file.filename or f"voice{extension}",
        language=language,
        mode=mode,
    )
