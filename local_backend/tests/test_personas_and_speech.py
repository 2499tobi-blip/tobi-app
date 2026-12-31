from __future__ import annotations

import io
import wave
from dataclasses import replace

import httpx
import pytest
from fastapi.testclient import TestClient

from local_backend.app import database
from local_backend.app import main as main_module
from local_backend.app import ollama as ollama_module
from local_backend.app import speech as speech_module
from local_backend.app.config import settings
from local_backend.app.personas import BUILTIN_PERSONAS, resolve_persona_instructions


def _make_wav_bytes(frames: bytes, *, rate: int = 24000) -> bytes:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as writer:
        writer.setnchannels(1)
        writer.setsampwidth(2)
        writer.setframerate(rate)
        writer.writeframes(frames)
    return buffer.getvalue()


def test_builtin_personas_and_custom_prompt_resolution() -> None:
    assert len(BUILTIN_PERSONAS) >= 8
    assert resolve_persona_instructions("tobi") is None
    assert resolve_persona_instructions(None) is None

    koda_prompt = resolve_persona_instructions("koda")
    assert koda_prompt is not None
    assert "Koda" in koda_prompt
    assert "Modern Standard Arabic" in koda_prompt

    custom_prompt = resolve_persona_instructions(
        "custom-1", "د. طارق", "أجب بأسلوب طبي مبسط ومشجع."
    )
    assert custom_prompt is not None
    assert "د. طارق" in custom_prompt
    assert "Modern Standard Arabic" in custom_prompt
    assert "أجب بأسلوب طبي مبسط ومشجع." in custom_prompt


def test_chat_endpoint_applies_selected_character_persona(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "persona.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "persona-data")
    )

    captured: list[dict] = []

    async def fake_groq_request(payload: dict) -> dict:
        captured.append(payload)
        return {
            "choices": [
                {
                    "message": {
                        "content": '{"translation":"تم اختيار الشخصية","emotion":"confident"}'
                    }
                }
            ]
        }

    monkeypatch.setattr(
        ollama_module,
        "settings",
        replace(settings, chat_provider="groq", groq_api_key="test-key"),
    )
    monkeypatch.setattr(ollama_module, "groq_request", fake_groq_request)

    with TestClient(main_module.app) as client:
        guest = client.post("/auth/guest", json={"device_id": "persona-device"}).json()
        headers = {"Authorization": f"Bearer {guest['access_token']}"}

        first = client.post(
            "/chat",
            json={"message": "راجع هذا الكود", "characterId": "koda"},
            headers=headers,
        )
        assert first.status_code == 200
        assert "Koda" in captured[0]["messages"][0]["content"]

        second = client.post(
            "/chat",
            json={
                "message": "اشرح لي الفكرة",
                "characterId": "custom-1",
                "characterName": "سارة",
                "characterPrompt": "تحدثي كأستاذة تاريخ شغوفة",
            },
            headers=headers,
        )
        assert second.status_code == 200
        assert "سارة" in captured[1]["messages"][0]["content"]
        assert "تحدثي كأستاذة تاريخ شغوفة" in captured[1]["messages"][0]["content"]


def test_hosted_app_exposes_speech_routes_without_local_tools() -> None:
    hosted_app = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=True)
    )
    paths = set(hosted_app.openapi()["paths"])
    assert "/speech/voices" in paths
    assert "/speech/synthesize" in paths


def test_speech_voices_endpoint_lists_multiple_arabic_and_english_voices() -> None:
    with TestClient(main_module.app) as client:
        response = client.get("/speech/voices")
    assert response.status_code == 200
    payload = response.json()
    voices = payload["voices"]
    voice_ids = {item["id"] for item in voices}
    assert {"fahad", "sultan", "abdullah", "lulwa", "noura", "aisha"}.issubset(voice_ids)
    assert {"troy", "daniel", "austin", "autumn", "diana", "hannah"}.issubset(voice_ids)


def test_speech_cleaning_chunking_and_model_resolution() -> None:
    raw = "**مرحباً!** زر [الموقع](https://example.com) لقراءة الشرح. " + ("كلمة مهمة جداً، " * 25)
    cleaned = speech_module.clean_text_for_speech(raw)
    assert "**" not in cleaned
    assert "https://example.com" not in cleaned
    assert "الموقع" in cleaned

    chunks = speech_module.split_speech_chunks(cleaned)
    assert len(chunks) >= 2
    assert all(len(chunk) <= 180 for chunk in chunks)

    model_ar, voice_ar = speech_module.resolve_model_and_voice("أهلاً بكم", "noura")
    assert model_ar == "canopylabs/orpheus-arabic-saudi"
    assert voice_ar == "noura"

    model_en, voice_en = speech_module.resolve_model_and_voice("Hello world", "noura")
    assert model_en == "canopylabs/orpheus-v1-english"
    assert voice_en == "diana"

    tts_ready = speech_module.prepare_arabic_tts_text("مرحباً بكم ✨ اليوم سنبدأ العمل.")
    assert "✨" not in tts_ready
    assert tts_ready == "مرحباً بكم اليوم سنبدأ العمل."


def test_speech_synthesize_chunks_and_merges_wav(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "speech.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "speech-data")
    )
    monkeypatch.setattr(
        speech_module,
        "settings",
        replace(settings, groq_api_key="test-speech-key"),
    )

    calls: list[dict] = []
    part_a = b"\x01\x00" * 100
    part_b = b"\x02\x00" * 120

    class FakeResponse:
        def __init__(self, content: bytes) -> None:
            self.status_code = 200
            self.content = content

        def raise_for_status(self) -> None:
            pass

    class FakeAsyncClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, json):
            calls.append({"url": url, "headers": headers, "json": json})
            payload_bytes = part_a if len(calls) == 1 else part_b
            return FakeResponse(_make_wav_bytes(payload_bytes))

    speech_module._BLOCKED_GROQ_MODELS.clear()
    monkeypatch.setattr(speech_module.httpx, "AsyncClient", FakeAsyncClient)

    long_arabic = ("هذا اختبار واضح للصوت المتعدد في تطبيق توبي. " * 6).strip()

    with TestClient(main_module.app) as client:
        guest = client.post("/auth/guest", json={"device_id": "speech-device"}).json()
        headers = {"Authorization": f"Bearer {guest['access_token']}"}
        response = client.post(
            "/speech/synthesize",
            json={"text": long_arabic, "voice": "noura", "language": "auto"},
            headers=headers,
        )

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("audio/wav")
    assert response.headers["x-speech-voice"] == "noura"
    assert len(calls) >= 2
    assert all(call["url"] == "https://api.groq.com/openai/v1/audio/speech" for call in calls)
    assert all(call["headers"]["Authorization"] == "Bearer test-speech-key" for call in calls)
    assert all(call["json"]["model"] == "canopylabs/orpheus-arabic-saudi" for call in calls)
    assert all(call["json"]["voice"] == "noura" for call in calls)

    with wave.open(io.BytesIO(response.content), "rb") as reader:
        assert reader.getnchannels() == 1
        assert reader.getframerate() == 24000
        assert reader.getnframes() >= 220


def test_speech_synthesize_falls_back_to_edge_tts_on_groq_terms_error(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "terms.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "terms-data")
    )
    monkeypatch.setattr(
        speech_module,
        "settings",
        replace(settings, groq_api_key="secret-should-not-leak"),
    )
    speech_module._BLOCKED_GROQ_MODELS.clear()

    class FakeErrorClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, json):
            request = httpx.Request("POST", url)
            return httpx.Response(
                400,
                request=request,
                json={"error": {"message": "Please accept model terms in Groq Console"}},
            )

    edge_calls: list[tuple[str, str]] = []

    async def fake_edge_speech(text: str, edge_voice: str) -> bytes:
        edge_calls.append((text, edge_voice))
        return b"ID3-fake-mp3-audio"

    monkeypatch.setattr(speech_module.httpx, "AsyncClient", FakeErrorClient)
    monkeypatch.setattr(speech_module, "edge_speech_request", fake_edge_speech)

    with TestClient(main_module.app) as client:
        guest = client.post("/auth/guest", json={"device_id": "terms-device"}).json()
        headers = {"Authorization": f"Bearer {guest['access_token']}"}
        response = client.post(
            "/speech/synthesize",
            json={"text": "مرحباً", "voice": "fahad"},
            headers=headers,
        )

    assert response.status_code == 200
    assert response.headers["content-type"].startswith("audio/mpeg")
    assert response.headers["x-speech-voice"] == "fahad"
    assert edge_calls == [("مرحباً", "ar-SA-HamedNeural")]
    assert response.content == b"ID3-fake-mp3-audio"
    assert "canopylabs/orpheus-arabic-saudi" in speech_module._BLOCKED_GROQ_MODELS
    speech_module._BLOCKED_GROQ_MODELS.clear()
