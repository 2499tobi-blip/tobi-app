from __future__ import annotations

from typing import Any, Literal

from fastapi import APIRouter, Depends
from fastapi.responses import Response
from pydantic import BaseModel, Field

from ..auth import current_user
from ..speech import list_voices, synthesize_speech

router = APIRouter(prefix="/speech", tags=["speech"])


class SpeechSynthesizeRequest(BaseModel):
    text: str = Field(min_length=1, max_length=10_000)
    voice: str | None = Field(default="fahad", max_length=50)
    language: Literal["auto", "ar", "en"] = "auto"


@router.get("/voices")
def get_voices() -> dict[str, Any]:
    return {"default_voice": "fahad", "voices": list_voices()}


@router.post("/synthesize")
async def synthesize(
    request: SpeechSynthesizeRequest,
    _user: dict[str, Any] = Depends(current_user),
) -> Response:
    audio_bytes, resolved_voice, model, media_type = await synthesize_speech(
        request.text,
        voice_id=request.voice,
        language=request.language,
    )
    return Response(
        audio_bytes,
        media_type=media_type,
        headers={
            "X-Speech-Voice": resolved_voice,
            "X-Speech-Model": model,
            "Cache-Control": "no-store",
        },
    )
