from __future__ import annotations

import asyncio
import io
import json
import re
import wave
from dataclasses import asdict, dataclass

import httpx
from fastapi import HTTPException

from .config import settings

_ARABIC_CHAR_RE = re.compile(r"[\u0600-\u06FF]")
_MAX_CHUNK_CHARS = 180
_MAX_SPEECH_CHARS = 1600
_MAX_EDGE_SPEECH_CHARS = 2400

_BLOCKED_GROQ_MODELS: set[str] = set()


@dataclass(frozen=True)
class VoiceProfile:
    id: str
    name_ar: str
    name_en: str
    gender: str
    language: str
    model: str
    edge_voice: str
    description_ar: str


VOICE_CATALOG: tuple[VoiceProfile, ...] = (
    VoiceProfile(
        id="fahad",
        name_ar="فهد",
        name_en="Fahad",
        gender="male",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-SA-HamedNeural",
        description_ar="صوت عربي رجالي دافئ وواضح للفصحى",
    ),
    VoiceProfile(
        id="sultan",
        name_ar="سلطان",
        name_en="Sultan",
        gender="male",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-AE-HamdanNeural",
        description_ar="صوت رجالي رزين ومباشر",
    ),
    VoiceProfile(
        id="abdullah",
        name_ar="عبدالله",
        name_en="Abdullah",
        gender="male",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-OM-AbdullahNeural",
        description_ar="صوت رجالي هادئ وحكيم",
    ),
    VoiceProfile(
        id="lulwa",
        name_ar="لولوة",
        name_en="Lulwa",
        gender="female",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-KW-NouraNeural",
        description_ar="صوت نسائي لطيف ومريح",
    ),
    VoiceProfile(
        id="noura",
        name_ar="نورة",
        name_en="Noura",
        gender="female",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-SA-ZariyahNeural",
        description_ar="صوت نسائي واضح وموزون",
    ),
    VoiceProfile(
        id="aisha",
        name_ar="عائشة",
        name_en="Aisha",
        gender="female",
        language="ar",
        model="canopylabs/orpheus-arabic-saudi",
        edge_voice="ar-EG-SalmaNeural",
        description_ar="صوت نسائي دافئ وحيوي",
    ),
    VoiceProfile(
        id="troy",
        name_ar="تروي (إنجليزي)",
        name_en="Troy",
        gender="male",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-US-AndrewNeural",
        description_ar="صوت إنجليزي رجالي عميق",
    ),
    VoiceProfile(
        id="daniel",
        name_ar="دانيال (إنجليزي)",
        name_en="Daniel",
        gender="male",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-GB-OliverNeural",
        description_ar="صوت إنجليزي رجالي متزن",
    ),
    VoiceProfile(
        id="austin",
        name_ar="أوستن (إنجليزي)",
        name_en="Austin",
        gender="male",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-US-BrianNeural",
        description_ar="صوت إنجليزي رجالي نشيط",
    ),
    VoiceProfile(
        id="autumn",
        name_ar="أوتوم (إنجليزي)",
        name_en="Autumn",
        gender="female",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-US-AvaNeural",
        description_ar="صوت إنجليزي نسائي دافئ",
    ),
    VoiceProfile(
        id="diana",
        name_ar="ديانا (إنجليزي)",
        name_en="Diana",
        gender="female",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-US-EmmaNeural",
        description_ar="صوت إنجليزي نسائي واضح",
    ),
    VoiceProfile(
        id="hannah",
        name_ar="هانا (إنجليزي)",
        name_en="Hannah",
        gender="female",
        language="en",
        model="canopylabs/orpheus-v1-english",
        edge_voice="en-US-AriaNeural",
        description_ar="صوت إنجليزي نسائي ناعم",
    ),
)

_VOICE_BY_ID: dict[str, VoiceProfile] = {voice.id: voice for voice in VOICE_CATALOG}

_AR_TO_EN: dict[str, str] = {
    "fahad": "austin",
    "sultan": "troy",
    "abdullah": "daniel",
    "lulwa": "autumn",
    "noura": "diana",
    "aisha": "hannah",
}

_EN_TO_AR: dict[str, str] = {
    "austin": "fahad",
    "troy": "sultan",
    "daniel": "abdullah",
    "autumn": "lulwa",
    "diana": "noura",
    "hannah": "aisha",
}


def list_voices() -> list[dict[str, str]]:
    return [asdict(voice) for voice in VOICE_CATALOG]


def clean_text_for_speech(text: str) -> str:
    cleaned = re.sub(r"```[\s\S]*?```", " ", text)
    cleaned = re.sub(r"\[([^\]]+)\]\((?:https?://|mailto:)[^)]+\)", r"\1", cleaned)
    cleaned = re.sub(r"https?://\S+", "", cleaned)
    cleaned = re.sub(r"`([^`]*)`", r"\1", cleaned)
    cleaned = re.sub(r"^#{1,6}\s+", "", cleaned, flags=re.MULTILINE)
    cleaned = re.sub(r"^\s*[-*•]+\s+", "", cleaned, flags=re.MULTILINE)
    cleaned = re.sub(r"[*_~>|]+", " ", cleaned)
    cleaned = re.sub(r"\s+", " ", cleaned)
    return cleaned.strip()


def prepare_arabic_tts_text(text: str) -> str:
    """Strips emojis and normalizes whitespace so Arabic neural voices read MSA cleanly."""
    result = re.sub(r"[\U00010000-\U0010FFFF\u2600-\u27BF]", " ", text)
    return re.sub(r"\s+", " ", result).strip()


def resolve_model_and_voice(
    text: str, voice_id: str | None = None, language: str = "auto"
) -> tuple[str, str]:
    normalized_voice = (voice_id or "fahad").strip().lower()
    if normalized_voice not in _VOICE_BY_ID:
        normalized_voice = "fahad"

    if language == "ar":
        use_arabic = True
    elif language == "en":
        use_arabic = False
    else:
        use_arabic = bool(_ARABIC_CHAR_RE.search(text))

    profile = _VOICE_BY_ID[normalized_voice]
    if use_arabic:
        resolved_voice = (
            profile.id if profile.language == "ar" else _EN_TO_AR.get(profile.id, "fahad")
        )
        return "canopylabs/orpheus-arabic-saudi", resolved_voice

    resolved_voice = (
        profile.id if profile.language == "en" else _AR_TO_EN.get(profile.id, "troy")
    )
    return "canopylabs/orpheus-v1-english", resolved_voice


def split_speech_chunks(text: str, max_chars: int = _MAX_CHUNK_CHARS) -> list[str]:
    normalized = text.strip()
    if not normalized:
        return []
    if len(normalized) <= max_chars:
        return [normalized]

    sentences = [
        segment.strip()
        for segment in re.split(r"(?<=[.!?؟؛\n])\s+", normalized)
        if segment.strip()
    ]
    chunks: list[str] = []
    current = ""

    def flush() -> None:
        nonlocal current
        if current.strip():
            chunks.append(current.strip())
        current = ""

    for sentence in sentences:
        if len(sentence) <= max_chars:
            candidate = f"{current} {sentence}".strip() if current else sentence
            if len(candidate) <= max_chars:
                current = candidate
            else:
                flush()
                current = sentence
            continue

        flush()
        parts = [
            part.strip()
            for part in re.split(r"(?<=[،,:;])\s+", sentence)
            if part.strip()
        ]
        for part in parts:
            if len(part) <= max_chars:
                candidate = f"{current} {part}".strip() if current else part
                if len(candidate) <= max_chars:
                    current = candidate
                else:
                    flush()
                    current = part
                continue

            flush()
            for word in part.split():
                if len(word) > max_chars:
                    flush()
                    for index in range(0, len(word), max_chars):
                        chunks.append(word[index : index + max_chars])
                    continue
                candidate = f"{current} {word}".strip() if current else word
                if len(candidate) <= max_chars:
                    current = candidate
                else:
                    flush()
                    current = word

    flush()
    return chunks


def merge_wav_chunks(wav_chunks: list[bytes]) -> bytes:
    if not wav_chunks:
        raise HTTPException(status_code=502, detail="Speech synthesis returned no audio.")
    if len(wav_chunks) == 1:
        return wav_chunks[0]

    frames_list: list[bytes] = []
    base_params: tuple[int, int, int, str, str] | None = None

    for chunk in wav_chunks:
        try:
            with wave.open(io.BytesIO(chunk), "rb") as reader:
                params = (
                    reader.getnchannels(),
                    reader.getsampwidth(),
                    reader.getframerate(),
                    reader.getcomptype(),
                    reader.getcompname(),
                )
                if base_params is None:
                    base_params = params
                elif params[:3] != base_params[:3]:
                    raise HTTPException(
                        status_code=502,
                        detail="Groq returned inconsistent audio parameters across chunks.",
                    )
                while True:
                    pcm = reader.readframes(8192)
                    if not pcm:
                        break
                    frames_list.append(pcm)
        except wave.Error as exc:
            raise HTTPException(
                status_code=502, detail="Groq returned an invalid WAV audio stream."
            ) from exc

    if base_params is None:
        raise HTTPException(status_code=502, detail="Speech synthesis returned empty audio.")

    output = io.BytesIO()
    with wave.open(output, "wb") as writer:
        writer.setnchannels(base_params[0])
        writer.setsampwidth(base_params[1])
        writer.setframerate(base_params[2])
        writer.setcomptype(base_params[3], base_params[4])
        writer.writeframes(b"".join(frames_list))
    return output.getvalue()


def _extract_groq_error_message(response: httpx.Response) -> str:
    try:
        payload = response.json()
    except (ValueError, json.JSONDecodeError):
        return ""
    if isinstance(payload, dict):
        err = payload.get("error")
        if isinstance(err, dict) and isinstance(err.get("message"), str):
            return err["message"]
        if isinstance(payload.get("message"), str):
            return payload["message"]
    return ""


async def groq_speech_request(
    client: httpx.AsyncClient,
    *,
    text_chunk: str,
    model: str,
    voice: str,
) -> bytes:
    api_key = settings.groq_api_key
    if not api_key:
        raise HTTPException(
            status_code=503,
            detail="GROQ_API_KEY is not configured in the Tobi backend environment.",
        )
    try:
        response = await client.post(
            "https://api.groq.com/openai/v1/audio/speech",
            headers={"Authorization": f"Bearer {api_key}"},
            json={
                "model": model,
                "voice": voice,
                "input": text_chunk,
                "response_format": "wav",
            },
        )
        response.raise_for_status()
        if not response.content:
            raise HTTPException(status_code=502, detail="Groq returned empty speech audio.")
        return response.content
    except httpx.TimeoutException as exc:
        raise HTTPException(status_code=504, detail="Groq speech synthesis timed out.") from exc
    except httpx.HTTPStatusError as exc:
        message = _extract_groq_error_message(exc.response)
        lowered = message.lower()
        if exc.response.status_code == 401:
            raise HTTPException(
                status_code=503,
                detail="Groq rejected the API key. Check GROQ_API_KEY.",
            ) from exc
        if exc.response.status_code == 403 or (
            exc.response.status_code == 400
            and ("terms" in lowered or "accept" in lowered or "model" in lowered)
        ):
            _BLOCKED_GROQ_MODELS.add(model)
            raise HTTPException(
                status_code=503,
                detail=(
                    "Groq requires accepting the Orpheus speech model terms in the Groq Console "
                    "for this API key."
                ),
            ) from exc
        if exc.response.status_code == 429:
            raise HTTPException(
                status_code=429,
                detail="Groq API quota or rate limit reached for speech synthesis.",
            ) from exc
        if exc.response.status_code >= 500:
            raise HTTPException(
                status_code=502, detail="Groq speech service is temporarily unavailable."
            ) from exc
        raise HTTPException(
            status_code=502,
            detail=message or "Groq rejected the speech synthesis request.",
        ) from exc
    except httpx.RequestError as exc:
        raise HTTPException(
            status_code=503,
            detail="Cannot connect to the Groq API for speech synthesis.",
        ) from exc


async def edge_speech_request(text: str, edge_voice: str) -> bytes:
    import edge_tts

    last_error: Exception | None = None
    for attempt in range(2):
        try:
            communicate = edge_tts.Communicate(text, edge_voice)
            buffer = io.BytesIO()
            async for chunk in communicate.stream():
                if chunk.get("type") == "audio":
                    data = chunk.get("data")
                    if data:
                        buffer.write(data)
            audio = buffer.getvalue()
            if audio:
                return audio
        except Exception as exc:
            last_error = exc
        if attempt == 0:
            await asyncio.sleep(0.2)

    raise HTTPException(
        status_code=503,
        detail=f"Neural speech synthesis failed: {last_error or 'empty audio'}",
    )


async def synthesize_speech(
    text: str,
    voice_id: str | None = None,
    language: str = "auto",
) -> tuple[bytes, str, str, str]:
    cleaned = clean_text_for_speech(text)
    if not cleaned:
        raise HTTPException(status_code=422, detail="No speakable text provided.")

    model, resolved_voice = resolve_model_and_voice(cleaned, voice_id, language)
    profile = _VOICE_BY_ID[resolved_voice]
    spoken_text = prepare_arabic_tts_text(cleaned) or cleaned

    if settings.groq_api_key and model not in _BLOCKED_GROQ_MODELS:
        bounded = spoken_text[:_MAX_SPEECH_CHARS]
        chunks = split_speech_chunks(bounded)
        if chunks:
            try:
                wav_parts: list[bytes] = []
                async with httpx.AsyncClient(timeout=settings.groq_timeout_seconds) as client:
                    for chunk in chunks:
                        wav_parts.append(
                            await groq_speech_request(
                                client,
                                text_chunk=chunk,
                                model=model,
                                voice=resolved_voice,
                            )
                        )
                return merge_wav_chunks(wav_parts), resolved_voice, model, "audio/wav"
            except HTTPException:
                pass

    mp3_bytes = await edge_speech_request(
        spoken_text[:_MAX_EDGE_SPEECH_CHARS],
        profile.edge_voice,
    )
    return mp3_bytes, resolved_voice, profile.edge_voice, "audio/mpeg"
