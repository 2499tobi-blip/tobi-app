from __future__ import annotations

import io
import json
import subprocess
import zipfile
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from pypdf import PdfWriter

from local_backend.app import database
from local_backend.app import main as main_module
from local_backend.app.config import settings
from local_backend.app.routes import audio as audio_module
from local_backend.app.routes import documents, images, video


def _build_tiny_pdf_bytes() -> bytes:
    writer = PdfWriter()
    writer.add_blank_page(width=200, height=200)
    buf = io.BytesIO()
    writer.write(buf)
    return buf.getvalue()


def _build_tiny_mp4_bytes(tmp_path) -> bytes:
    ffmpeg = video._ffmpeg_bin()
    out = tmp_path / "sample.mp4"
    subprocess.run(
        [
            ffmpeg,
            "-y",
            "-nostdin",
            "-f",
            "lavfi",
            "-i",
            "color=c=blue:s=64x48:d=0.6",
            "-c:v",
            "libx264",
            "-pix_fmt",
            "yuv420p",
            str(out),
        ],
        check=True,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    return out.read_bytes()


def test_image_inspect_and_advanced_transform(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "img.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "img-data")
    )
    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[images.current_user] = lambda: {"id": "user-1"}

    src = io.BytesIO()
    Image.new("RGB", (40, 20), color=(200, 60, 30)).save(src, format="PNG")
    client = TestClient(app)

    inspected = client.post(
        "/images/inspect",
        files={"file": ("photo.png", src.getvalue(), "image/png")},
    )
    assert inspected.status_code == 200
    assert inspected.json()["width"] == 40
    assert inspected.json()["height"] == 20

    edited = client.post(
        "/images/transform",
        data={
            "operation": "edit",
            "rotate_degrees": "90",
            "flip_horizontal": "true",
            "filter_name": "grayscale",
            "brightness": "1.2",
            "contrast": "1.1",
            "saturation": "0.5",
            "text_overlay": "Sudan Studio",
            "output_format": "WEBP",
        },
        files={"file": ("photo.png", src.getvalue(), "image/png")},
    )
    assert edited.status_code == 200
    assert edited.headers["content-type"] == "image/webp"
    out_img = Image.open(io.BytesIO(edited.content))
    # 40x20 rotated 90 degrees -> 20x40
    assert out_img.size == (20, 40)


def test_universal_file_read_supports_pdf_json_zip_and_binary(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "docs.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "docs-data")
    )
    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[documents.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    # Blank PDF handled cleanly without crashing
    pdf_resp = client.post(
        "/documents/read",
        files={"file": ("scan.pdf", _build_tiny_pdf_bytes(), "application/pdf")},
    )
    assert pdf_resp.status_code == 200
    assert pdf_resp.json()["format"] == "pdf"
    assert "صفحة" in pdf_resp.json()["text"]

    # JSON file formatted cleanly
    json_resp = client.post(
        "/documents/read",
        files={"file": ("config.json", b'{"country":"Sudan","ok":true}', "application/json")},
    )
    assert json_resp.status_code == 200
    assert json.loads(json_resp.json()["text"])["country"] == "Sudan"

    # ZIP archive listing + text preview
    zip_buf = io.BytesIO()
    with zipfile.ZipFile(zip_buf, "w") as archive:
        archive.writestr("notes.py", "print('hello sudan')\n")
    zip_resp = client.post(
        "/documents/read",
        files={"file": ("bundle.zip", zip_buf.getvalue(), "application/zip")},
    )
    assert zip_resp.status_code == 200
    assert "notes.py" in zip_resp.json()["text"]
    assert "hello sudan" in zip_resp.json()["text"]

    # Arbitrary binary file extension accepted with safe inspection metadata
    bin_resp = client.post(
        "/documents/read",
        files={"file": ("firmware.custombin", b"\x00\x01\x02\xffTEST", "application/octet-stream")},
    )
    assert bin_resp.status_code == 200
    assert "custombin" in bin_resp.json()["text"]


def test_video_probe_and_edit_with_bundled_ffmpeg(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "vid.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "vid-data")
    )
    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[video.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    mp4_bytes = _build_tiny_mp4_bytes(tmp_path)
    probed = client.post(
        "/video/probe",
        files={"file": ("clip.mp4", mp4_bytes, "video/mp4")},
    )
    assert probed.status_code == 200
    assert probed.json()["width"] == 64
    assert probed.json()["height"] == 48

    edited = client.post(
        "/video/edit",
        data={
            "speed": "1.5",
            "rotate": "90",
            "flip_horizontal": "true",
            "filter_preset": "grayscale",
            "mute": "true",
            "crf": "28",
        },
        files={"file": ("clip.mp4", mp4_bytes, "video/mp4")},
    )
    assert edited.status_code == 200
    assert edited.headers["content-type"] == "video/mp4"
    assert len(edited.content) > 500


def test_video_probe_normalizes_ffprobe_json(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    import json
    import types

    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "vid-probe-data")
    )
    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[video.current_user] = lambda: {"id": "user-1"}
    monkeypatch.setattr(video, "_ffprobe_bin", lambda: "ffprobe")
    monkeypatch.setattr(
        video,
        "_run",
        lambda *_args, **_kwargs: types.SimpleNamespace(
            stdout=json.dumps(
                {
                    "streams": [{"codec_type": "video", "width": 1280, "height": 720}],
                    "format": {"duration": "3.5"},
                }
            ).encode("utf-8")
        ),
    )
    client = TestClient(app)
    probed = client.post(
        "/video/probe",
        files={"file": ("clip.mp4", b"fake-mp4-bytes", "video/mp4")},
    )
    assert probed.status_code == 200
    body = probed.json()
    assert body["width"] == 1280
    assert body["height"] == 720
    assert body["duration"] == 3.5
    assert body["has_audio"] is False


def test_audio_transcribe_uses_groq_whisper(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "aud.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "aud-data")
    )
    monkeypatch.setattr(
        audio_module,
        "settings",
        replace(settings, groq_api_key="test-whisper-key", data_dir=tmp_path / "aud-data"),
    )

    captured: dict = {}

    class FakeResp:
        status_code = 200

        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return {"text": "أهلاً يا زول كيفنك اليوم", "language": "ar", "duration": 2.1}

    class FakeClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, data, files):
            captured.update(url=url, headers=headers, data=data, file_name=files["file"][0])
            return FakeResp()

    monkeypatch.setattr(audio_module.httpx, "AsyncClient", FakeClient)

    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[audio_module.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    response = client.post(
        "/audio/transcribe",
        data={"language": "ar"},
        files={"file": ("voice.weba", b"RIFFfakeaudio", "audio/webm")},
    )
    assert response.status_code == 200
    assert response.json()["text"] == "أهلاً يا زول كيفنك اليوم"
    assert captured["data"]["model"] == "whisper-large-v3"
    assert captured["file_name"] == "voice.webm"


def test_audio_transcribe_recovers_from_transient_connect_error(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    import httpx

    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "aud2.sqlite3")
    )
    monkeypatch.setattr(
        audio_module,
        "settings",
        replace(settings, groq_api_key="test-whisper-key", data_dir=tmp_path / "aud2-data"),
    )

    calls = 0

    class FlakyPool:
        async def post(self, *args, **kwargs):
            nonlocal calls
            calls += 1
            raise httpx.ConnectError("transient tls reset")

    class SyncResp:
        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return {"text": "تم الاسترداد بنجاح", "language": "ar", "duration": 1.0}

    monkeypatch.setattr(audio_module, "_get_audio_client", lambda _t: FlakyPool())
    monkeypatch.setattr(audio_module, "_sync_post_groq_audio", lambda **_kw: SyncResp())

    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[audio_module.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    response = client.post(
        "/audio/transcribe",
        data={"language": "ar"},
        files={"file": ("voice.webm", b"RIFFfakeaudio", "audio/webm")},
    )
    assert response.status_code == 200
    assert response.json()["text"] == "تم الاسترداد بنجاح"
    assert calls == 2


def test_normalize_arabic_transcript_fixes_common_asr_typos() -> None:
    raw = "انشاء الله  كده  مافى مشكلة  طوالى"
    normalized = audio_module.normalize_arabic_transcript(raw)
    assert "إن شاء الله" in normalized
    assert "هكذا" in normalized
    assert "لا يوجد" in normalized
    assert "العربية الفصحى" in audio_module._ARABIC_WHISPER_PROMPT


def test_audio_transcribe_live_mode_uses_turbo_and_dialects_prompt(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "live.sqlite3")
    )
    monkeypatch.setattr(
        audio_module,
        "settings",
        replace(settings, groq_api_key="test-whisper-key", data_dir=tmp_path / "live-data"),
    )

    captured: dict = {}

    class FakeResp:
        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return {"text": "داير أشوف الملف يا زول", "language": "ar", "duration": 1.2}

    class FakeClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, data, files):
            captured.update(url=url, headers=headers, data=data, file_name=files["file"][0])
            return FakeResp()

    monkeypatch.setattr(audio_module.httpx, "AsyncClient", FakeClient)

    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[audio_module.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    response = client.post(
        "/audio/transcribe",
        data={"language": "ar", "mode": "live"},
        files={"file": ("live_chunk.webm", b"RIFFfakeaudio", "audio/webm")},
    )
    assert response.status_code == 200
    body = response.json()
    assert body["text"] == "داير أشوف الملف يا زول"
    assert body["mode"] == "live"
    assert body["model"] == "whisper-large-v3-turbo"
    assert captured["data"]["model"] == "whisper-large-v3-turbo"
    assert captured["data"]["language"] == "ar"
    assert "السودانية" in captured["data"]["prompt"]
    assert "المصرية" in captured["data"]["prompt"]
    assert "الخليجية" in captured["data"]["prompt"]
    assert "الشامية" in captured["data"]["prompt"]
    assert "المغاربية" in captured["data"]["prompt"]


def test_audio_transcribe_auto_language_omits_language_param(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "auto.sqlite3")
    )
    monkeypatch.setattr(
        audio_module,
        "settings",
        replace(settings, groq_api_key="test-whisper-key", data_dir=tmp_path / "auto-data"),
    )

    captured: dict = {}

    class FakeResp:
        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return {"text": "افتح لي GitHub repo", "language": "ar", "duration": 1.6}

    class FakeClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, data, files):
            captured.update(data=data)
            return FakeResp()

    monkeypatch.setattr(audio_module.httpx, "AsyncClient", FakeClient)

    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[audio_module.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    response = client.post(
        "/audio/transcribe",
        data={"language": "auto", "mode": "accurate"},
        files={"file": ("voice.webm", b"RIFFfakeaudio", "audio/webm")},
    )
    assert response.status_code == 200
    assert response.json()["text"] == "افتح لي GitHub repo"
    assert "language" not in captured["data"]
    assert "all Arabic dialects" in captured["data"]["prompt"]


def test_audio_transcribe_filters_silence_compression_and_hallucinations(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "hall.sqlite3")
    )
    monkeypatch.setattr(
        audio_module,
        "settings",
        replace(settings, groq_api_key="test-whisper-key", data_dir=tmp_path / "hall-data"),
    )

    responses = [
        {
            "text": "ترجمة نانسي قنقر",
            "language": "ar",
            "segments": [{"text": "ترجمة نانسي قنقر", "no_speech_prob": 0.1}],
        },
        {
            "text": "كلام مكرر مكرر مكرر",
            "language": "ar",
            "segments": [
                {"text": "كلام مكرر", "no_speech_prob": 0.1, "compression_ratio": 2.9}
            ],
        },
        {
            "text": "وشوشة",
            "language": "ar",
            "segments": [{"text": "وشوشة", "no_speech_prob": 0.91}],
        },
    ]

    class FakeResp:
        def __init__(self, payload: dict) -> None:
            self._payload = payload

        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return self._payload

    class FakeClient:
        def __init__(self, **_kwargs) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, _url, *, headers, data, files):
            return FakeResp(responses.pop(0))

    monkeypatch.setattr(audio_module.httpx, "AsyncClient", FakeClient)

    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[audio_module.current_user] = lambda: {"id": "user-1"}
    client = TestClient(app)

    for _ in range(3):
        response = client.post(
            "/audio/transcribe",
            data={"language": "ar"},
            files={"file": ("voice.webm", b"RIFFfakeaudio", "audio/webm")},
        )
        assert response.status_code == 200
        assert response.json()["text"] == ""
