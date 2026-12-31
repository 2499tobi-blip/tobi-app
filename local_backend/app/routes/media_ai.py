from __future__ import annotations

import asyncio
import base64
import io
import os
import subprocess
import sys
import tempfile
from pathlib import Path, PurePath
from typing import Any

import httpx
from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from PIL import Image, ImageStat, UnidentifiedImageError

from ..auth import current_user
from ..config import settings
from ..ollama import _structured_llm_json, ollama_request
from ..validation import read_upload
from ..web_search import search_duckduckgo
from .audio import _AUDIO_TYPES, transcribe_audio_bytes

router = APIRouter(tags=["media-ai"])
_IMAGE_TYPES = {".jpg", ".jpeg", ".png", ".webp", ".bmp"}


async def _query_itunes_tracks(query: str) -> list[dict[str, str]]:
    if not query.strip():
        return []
    try:
        def _sync_get() -> list[dict[str, str]]:
            with httpx.Client(timeout=httpx.Timeout(8.0, connect=4.0)) as client:
                resp = client.get(
                    "https://itunes.apple.com/search",
                    params={"term": query[:140], "media": "music", "limit": "5"},
                )
                resp.raise_for_status()
                items = resp.json().get("results", [])
                return [
                    {
                        "title": str(item.get("trackName") or ""),
                        "artist": str(item.get("artistName") or ""),
                        "collection": str(item.get("collectionName") or ""),
                        "year": str(item.get("releaseDate") or "")[:4],
                    }
                    for item in items
                    if isinstance(item, dict) and item.get("trackName")
                ]

        return await asyncio.to_thread(_sync_get)
    except Exception:
        return []


@router.post("/songs/recognize")
async def recognize_song(
    file: UploadFile = File(...),
    hint: str = Form(default="", max_length=250),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Identifies a song from recorded audio using optional AudD fingerprinting + Whisper lyric matching."""
    data, extension = await read_upload(
        file, allowed_extensions=_AUDIO_TYPES, max_bytes=settings.max_audio_bytes
    )

    # 1. Optional acoustic fingerprinting when AUDD_API_TOKEN is configured
    audd_token = os.getenv("AUDD_API_TOKEN", "").strip()
    if audd_token:
        try:
            def _post_audd() -> dict[str, Any]:
                with httpx.Client(timeout=15.0) as client:
                    resp = client.post(
                        "https://api.audd.io/",
                        data={"api_token": audd_token, "return": "apple_music,spotify"},
                        files={"file": (f"clip{extension or '.webm'}", data)},
                    )
                    resp.raise_for_status()
                    return resp.json()

            audd_payload = await asyncio.to_thread(_post_audd)
            matched = audd_payload.get("result")
            if isinstance(matched, dict) and matched.get("title"):
                title = str(matched["title"])
                artist = str(matched.get("artist") or "فنان غير معروف")
                album = str(matched.get("album") or "")
                year = str(matched.get("release_date") or "")[:4]
                return {
                    "recognized": True,
                    "song_title": title,
                    "artist": artist,
                    "album_or_year": f"{album} {year}".strip(),
                    "confidence": "high",
                    "lyrics_snippet": hint,
                    "youtube_query": f"{artist} {title}",
                    "summary_sd": f"بكل سرور! هذه أغنية «{title}» للفنان {artist}.",
                }
        except Exception:
            pass

    # 2. Extract vocal/lyric snippet using Groq Whisper
    transcript = ""
    try:
        stt = await transcribe_audio_bytes(
            data,
            extension=extension,
            filename=PurePath(file.filename or "song.webm").name,
        )
        transcript = (stt.get("text") or "").strip()
    except HTTPException:
        transcript = ""

    combined_query = " ".join(part for part in (transcript, hint.strip()) if part).strip()
    if len(combined_query) < 4:
        return {
            "recognized": False,
            "song_title": "",
            "artist": "",
            "album_or_year": "",
            "confidence": "low",
            "lyrics_snippet": transcript,
            "youtube_query": "",
            "summary_sd": (
                "التقطت إيقاعاً أو مقطعاً قصيراً لكن لم تكن الكلمات واضحة بما يكفي لتحديد اسم الأغنية بدقة. "
                "قرّب الميكروفون من مصدر الصوت أكثر، أو اكتب كلمتين من الأغنية وسأتعرف عليها فوراً."
            ),
        }

    # 3. Search iTunes + DuckDuckGo with multi-window clean queries (resilient to minor Whisper noise)
    clean_words = [
        w.strip(".,!?;:\"'()[]؟،")
        for w in transcript.split()
        if len(w.strip(".,!?;:\"'()[]؟،")) >= 2 and not w.strip().isdigit()
    ]
    itunes_queries: list[str] = []
    if hint.strip():
        itunes_queries.append(hint.strip()[:120])
    if clean_words:
        itunes_queries.append(" ".join(clean_words[:4]))
        if len(clean_words) > 4:
            itunes_queries.append(" ".join(clean_words[-4:]))
        itunes_queries.append(clean_words[0])
    if not itunes_queries:
        itunes_queries.append(combined_query[:100])
    # Deduplicate preserving order
    unique_itunes = list(dict.fromkeys(q for q in itunes_queries if q.strip()))[:3]

    ddg_query = (
        f"{hint.strip()} {' '.join(clean_words[:6])} song lyrics".strip()
        if hint.strip()
        else f"أغنية كلمات {' '.join(clean_words[:6]) or combined_query[:80]}"
    )

    itunes_lists, web_hits = await asyncio.gather(
        asyncio.gather(*(_query_itunes_tracks(q) for q in unique_itunes)),
        search_duckduckgo(ddg_query),
    )
    seen_tracks: set[tuple[str, str]] = set()
    itunes_hits: list[dict[str, str]] = []
    for batch in itunes_lists:
        for item in batch:
            key = (item.get("title", "").lower(), item.get("artist", "").lower())
            if key not in seen_tracks:
                seen_tracks.add(key)
                itunes_hits.append(item)
                if len(itunes_hits) >= 6:
                    break
        if len(itunes_hits) >= 6:
            break

    properties = {
        "recognized": {"type": "boolean"},
        "song_title": {"type": "string"},
        "artist": {"type": "string"},
        "album_or_year": {"type": "string"},
        "confidence": {"type": "string", "enum": ["high", "medium", "low"]},
        "youtube_query": {"type": "string"},
        "summary_sd": {"type": "string"},
    }
    plan = await _structured_llm_json(
        system=(
            "You are an Arabic & International Music Expert. Identify the song matching "
            "the heard lyrics snippet or user hint using the supplied iTunes hits and DuckDuckGo search context "
            "(note that voice transcription may contain slight phonetic/word errors). "
            "If an iTunes hit or web result clearly matches the phonetic lyrics or hint, set recognized=true. "
            "Only if the input is completely unidentifiable noise with no plausible match, set recognized=false "
            "honestly. Respond in fluent Modern Standard Arabic in summary_sd."
        ),
        user_content=(
            f"Transcribed lyrics/vocals: {transcript}\n"
            f"User hint: {hint}\n"
            f"iTunes hits: {itunes_hits}\n"
            f"Web results:\n{web_hits[:2500]}"
        ),
        schema_name="tobi_song_recognition",
        properties=properties,
        required=list(properties.keys()),
        max_tokens=600,
    )
    return {
        **plan,
        "lyrics_snippet": transcript,
    }


def _extract_windows_ocr(image_bytes: bytes) -> str:
    if sys.platform != "win32":
        return ""
    try:
        settings.data_dir.mkdir(parents=True, exist_ok=True)
        with tempfile.NamedTemporaryFile(
            suffix=".png", dir=settings.data_dir, delete=False
        ) as tmp:
            tmp_path = Path(tmp.name)
        Image.open(io.BytesIO(image_bytes)).convert("RGB").save(tmp_path, format="PNG")
        ps_script = (
            "$ErrorActionPreference='Stop';"
            "Add-Type -AssemblyName System.Runtime.WindowsRuntime;"
            "$asTaskGeneric=([System.WindowsRuntimeSystemExtensions].GetMethods()|Where-Object{$_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1'})[0];"
            "function Await($op,$res){$t=$asTaskGeneric.MakeGenericMethod($res).Invoke($null,@($op));$t.Wait();return $t.Result};"
            "[Windows.Storage.StorageFile,Windows.Storage,ContentType=WindowsRuntime]|Out-Null;"
            "[Windows.Graphics.Imaging.BitmapDecoder,Windows.Graphics.Imaging,ContentType=WindowsRuntime]|Out-Null;"
            "[Windows.Media.Ocr.OcrEngine,Windows.Foundation,ContentType=WindowsRuntime]|Out-Null;"
            f"$file=Await ([Windows.Storage.StorageFile]::GetFileFromPathAsync('{tmp_path}')) ([Windows.Storage.StorageFile]);"
            "$stream=Await ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream]);"
            "$dec=Await ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($stream)) ([Windows.Graphics.Imaging.BitmapDecoder]);"
            "$bmp=Await ($dec.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap]);"
            "$eng=[Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages();"
            "if($eng -ne $null){$res=Await ($eng.RecognizeAsync($bmp)) ([Windows.Media.Ocr.OcrResult]); Write-Output $res.Text};"
            "$stream.Dispose()"
        )
        proc = subprocess.run(
            ["powershell", "-NoProfile", "-Command", ps_script],
            capture_output=True,
            text=True,
            encoding="utf-8",
            errors="replace",
            timeout=8,
            shell=False,
        )
        try:
            tmp_path.unlink(missing_ok=True)
        except OSError:
            pass
        if proc.returncode == 0:
            return proc.stdout.strip()[:4000]
    except Exception:
        pass
    return ""


@router.post("/vision/analyze")
async def analyze_screen(
    file: UploadFile = File(...),
    question: str = Form(default="ماذا يظهر على الشاشة وكيف يمكنك مساعدتي؟", max_length=1500),
    screen_text: str = Form(default="", max_length=6000),
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Analyzes a live shared screen frame or screenshot using optional VLM, Windows OCR, or UI tree text."""
    data, _ = await read_upload(
        file, allowed_extensions=_IMAGE_TYPES, max_bytes=settings.max_image_bytes
    )
    try:
        img = Image.open(io.BytesIO(data)).convert("RGB")
    except (UnidentifiedImageError, OSError) as exc:
        raise HTTPException(status_code=415, detail="Screenshot image is invalid") from exc

    mean = ImageStat.Stat(img).mean
    brightness = sum(mean) / 3.0
    theme_tone = "واجهة داكنة (Dark Mode)" if brightness < 105 else "واجهة فاتحة (Light Mode)"

    vision_model = os.getenv("OLLAMA_VISION_MODEL", "").strip()
    if vision_model:
        try:
            b64 = base64.b64encode(data).decode("ascii")
            res = await ollama_request(
                "/api/chat",
                {
                    "model": vision_model,
                    "messages": [
                        {
                            "role": "user",
                            "content": (
                                "Describe what is visible on this screen and answer the user's "
                                f"question in fluent Modern Standard Arabic: {question}"
                            ),
                            "images": [b64],
                        }
                    ],
                    "stream": False,
                },
            )
            vision_answer = str(res.get("message", {}).get("content") or "").strip()
            if vision_answer:
                return {
                    "answer_sd": vision_answer,
                    "emotion": "helpful",
                    "suggested_command": "none",
                    "detected_text": screen_text,
                }
        except HTTPException:
            pass

    ocr_text = screen_text.strip()
    if not ocr_text:
        ocr_text = await asyncio.to_thread(_extract_windows_ocr, data)

    properties = {
        "answer_sd": {"type": "string"},
        "emotion": {"type": "string"},
        "suggested_command": {
            "type": "string",
            "enum": [
                "none",
                "scroll_down",
                "scroll_up",
                "open_notifications",
                "back",
                "home",
            ],
        },
    }
    context_blob = (
        f"Screen dimensions: {img.width}x{img.height}, appearance: {theme_tone}.\n"
        f"Visible text captured from screen/UI:\n{ocr_text or '(لم يظهر نص مقروء أو الشاشة صورية بالكامل)'}\n\n"
        f"User question: {question}"
    )
    plan = await _structured_llm_json(
        system=(
            "You are Tobi Live Screen Assistant ('توبي لايف'). You are viewing the user's live shared screen "
            "data (UI text, OCR text, screen dimensions & theme). Help the user step-by-step in fluent Modern Standard "
            "Arabic! Mention specific visible text/buttons you see in the screen text when explaining where to click "
            "or what is happening. If no text was detected at all, be honest that you see the frame appearance but "
            "need clearer text or an Android Accessibility/local vision model for visual-only graphics. "
            "Pick 'suggested_command' only if the user asked to scroll/navigate."
        ),
        user_content=context_blob,
        schema_name="tobi_live_screen_vision",
        properties=properties,
        required=list(properties.keys()),
        max_tokens=900,
    )
    return {
        **plan,
        "detected_text": ocr_text[:1500],
    }
