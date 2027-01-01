from __future__ import annotations

import base64
import io
import subprocess
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient
from PIL import Image
from pypdf import PdfReader

from local_backend.app import app_launcher, arabic_pdf, database
from local_backend.app import main as main_module
from local_backend.app.config import settings
from local_backend.app.routes import actions, chat, documents, images, video


def _make_sample_mp4(tmp_path) -> bytes:
    out = tmp_path / "sample.mp4"
    subprocess.run(
        [
            video._ffmpeg_bin(),
            "-y",
            "-nostdin",
            "-f",
            "lavfi",
            "-i",
            "color=c=teal:s=64x48:d=0.5",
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


def test_pdf_edit_and_preview_return_real_pdf(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "doc.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "doc-data")
    )
    app = main_module.create_app(replace(settings, enable_file_tools=True))
    app.dependency_overrides[documents.current_user] = lambda: {"id": "u1"}

    async def fake_generate_document_text(instruction: str, document_text: str, *, editing: bool) -> str:
        assert editing is True
        return "تقرير السودان المحدّث\nالخرطوم - 2026\nReviewed Summary Line"

    monkeypatch.setattr(documents, "generate_document_text", fake_generate_document_text)

    source_pdf = arabic_pdf.render_text_to_pdf_bytes("Initial contract draft\nالسودان")
    client = TestClient(app)

    edited = client.post(
        "/documents/edit",
        data={"instruction": "حدّث التقرير وخلي التاريخ 2026"},
        files={"file": ("report.pdf", source_pdf, "application/pdf")},
    )
    assert edited.status_code == 200
    assert edited.headers["content-type"].startswith("application/pdf")
    assert 'filename="report_edited.pdf"' in edited.headers["content-disposition"]
    reader = PdfReader(io.BytesIO(edited.content))
    extracted = "\n".join(page.extract_text() or "" for page in reader.pages)
    assert "Reviewed Summary Line" in extracted

    preview = client.post(
        "/documents/ai-edit-preview",
        data={"instruction": "لخص وعدّل التقرير"},
        files={"file": ("report.pdf", source_pdf, "application/pdf")},
    )
    assert preview.status_code == 200
    body = preview.json()
    assert body["filename"] == "report_edited.pdf"
    assert body["mime_type"] == "application/pdf"
    assert body["format"] == "pdf"
    assert "Reviewed Summary Line" in body["preview_text"]
    raw_pdf = base64.b64decode(body["file_base64"])
    assert raw_pdf.startswith(b"%PDF-")


def test_ai_image_edit_and_new_filters(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "img.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "img-data")
    )
    app = main_module.create_app(replace(settings, enable_file_tools=True))
    app.dependency_overrides[images.current_user] = lambda: {"id": "u1"}

    async def fake_plan(instruction: str, *, width: int, height: int, current_format: str):
        assert width == 80 and height == 60
        return {
            "rotate_degrees": 0,
            "flip_horizontal": False,
            "flip_vertical": False,
            "crop_preset": "center_square",
            "target_width": 0,
            "target_height": 0,
            "filter_name": "grayscale",
            "brightness": 1.1,
            "contrast": 1.15,
            "saturation": 1.0,
            "vignette": 0.4,
            "border_px": 4,
            "border_color": "#F5B841",
            "text_overlay": "الخرطوم",
            "output_format": "PNG",
            "summary_ar": "حوّلت الصورة لأبيض وأسود وقصيتها مربع وأضفت إطار ذهبي.",
        }

    monkeypatch.setattr(images, "plan_ai_image_edit", fake_plan)

    src = io.BytesIO()
    Image.new("RGB", (80, 60), color=(180, 90, 40)).save(src, format="PNG")
    client = TestClient(app)

    res = client.post(
        "/images/ai-edit",
        data={"instruction": "خليها أبيض وأسود ومربعة واكتب عليها الخرطوم"},
        files={"file": ("nile.png", src.getvalue(), "image/png")},
    )
    assert res.status_code == 200
    payload = res.json()
    assert payload["filename"] == "nile_ai.png"
    assert payload["width"] == payload["height"] == 68  # 60 square + 4*2 border
    assert "أبيض وأسود" in payload["summary"]
    decoded_img = Image.open(io.BytesIO(base64.b64decode(payload["image_base64"])))
    assert decoded_img.size == (68, 68)

    for filter_name in (
        "warm",
        "cool",
        "invert",
        "cartoon",
        "sketch",
        "oil_paint",
        "neon",
        "hdr",
        "cinematic",
        "emboss",
        "pixelate",
    ):
        f_res = client.post(
            "/images/transform",
            data={"operation": "filter", "filter_name": filter_name},
            files={"file": ("nile.png", src.getvalue(), "image/png")},
        )
        assert f_res.status_code == 200

    # Test built-in background removal (no rembg ONNX required) + portrait blur & circle avatar
    from PIL import ImageDraw

    subject_img = Image.new("RGB", (100, 100), color=(240, 240, 240))
    ImageDraw.Draw(subject_img).ellipse([(28, 25), (72, 75)], fill=(20, 45, 160))
    sub_buf = io.BytesIO()
    subject_img.save(sub_buf, format="PNG")

    app.dependency_overrides[images.current_user] = lambda: {"id": "u1"}
    rm_res = client.post(
        "/images/remove-background",
        files={"file": ("subject.png", sub_buf.getvalue(), "image/png")},
    )
    assert rm_res.status_code == 200
    assert rm_res.headers["content-type"] == "image/png"
    rm_out = Image.open(io.BytesIO(rm_res.content)).convert("RGBA")
    assert rm_out.getpixel((2, 2))[3] < 40
    assert rm_out.getpixel((50, 50))[3] > 200

    async def fake_studio_plan(instruction: str, *, width: int, height: int, current_format: str):
        return {
            "remove_background": True,
            "bg_color": "studio_dark",
            "portrait_blur": False,
            "auto_enhance": True,
            "denoise": False,
            "upscale_factor": 1.5,
            "rotate_degrees": 0,
            "flip_horizontal": False,
            "flip_vertical": False,
            "crop_preset": "circle_avatar",
            "rounded_radius": 0,
            "target_width": 0,
            "target_height": 0,
            "filter_name": "cartoon",
            "brightness": 1.0,
            "contrast": 1.0,
            "saturation": 1.15,
            "vignette": 0.0,
            "border_px": 0,
            "border_color": "#F5B841",
            "top_text": "توبي",
            "text_overlay": "السودان",
            "text_color": "#F8FAFC",
            "output_format": "PNG",
            "summary_ar": "أزلت الخلفية وحوّلتها كرتون مع خلفية أستوديو داكنة.",
        }

    monkeypatch.setattr(images, "plan_ai_image_edit", fake_studio_plan)
    ai_rm = client.post(
        "/images/ai-edit",
        data={"instruction": "شيل الخلفية وخليها كرتون أستوديو دائري مع تكبير الجودة"},
        files={"file": ("subject.png", sub_buf.getvalue(), "image/png")},
    )
    assert ai_rm.status_code == 200
    ai_body = ai_rm.json()
    assert ai_body["width"] == 150
    assert ai_body["height"] == 150
    assert "أزلت الخلفية" in ai_body["summary"]


def test_ai_video_edit_route(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "vid.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "vid-data")
    )
    monkeypatch.setattr(
        video, "settings", replace(settings, data_dir=tmp_path / "vid-data")
    )
    app = main_module.create_app(replace(settings, enable_file_tools=True))
    app.dependency_overrides[video.current_user] = lambda: {"id": "u1"}

    async def fake_video_plan(instruction: str, *, duration, width, height, has_audio):
        return {
            "start": 0.0,
            "duration": 0.3,
            "speed": 1.25,
            "rotate": 0,
            "flip_horizontal": False,
            "flip_vertical": False,
            "scale_height": 0,
            "filter_preset": "warm",
            "mute": True,
            "crf": 26,
            "summary_ar": "قصّيت الفيديو وسرعته شوية وأضفت لون دافئ.",
        }

    monkeypatch.setattr(video, "plan_ai_video_edit", fake_video_plan)
    sample_mp4 = _make_sample_mp4(tmp_path)
    client = TestClient(app)

    res = client.post(
        "/video/ai-edit",
        data={"instruction": "خليه أسرع ودافئ واكتم الصوت"},
        files={"file": ("clip.mp4", sample_mp4, "video/mp4")},
    )
    assert res.status_code == 200
    assert res.headers["content-type"] == "video/mp4"
    assert 'filename="clip_ai.mp4"' in res.headers["content-disposition"]
    summary_b64 = res.headers["x-edit-summary-b64"]
    summary = base64.b64decode(summary_b64).decode("utf-8")
    assert "لون دافئ" in summary
    assert len(res.content) > 200


def test_open_app_intent_and_routes(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    yt = app_launcher.resolve_open_intent("افتح يوتيوب")
    assert yt is not None
    assert yt["id"] == "youtube"
    assert yt["url"] == "https://www.youtube.com"
    assert "com.google.android.youtube" in yt["android_packages"]

    yt_search = app_launcher.resolve_open_intent("افتح لي يوتيوب وشغل سورة الكهف")
    assert yt_search is not None
    assert yt_search["url"].startswith("https://www.youtube.com/results?search_query=")

    wa = app_launcher.resolve_open_intent("افتح واتساب")
    assert wa is not None and wa["id"] == "whatsapp"

    calc = app_launcher.resolve_open_intent("افتح الحاسبة")
    assert calc is not None
    assert calc["supports_local"] is True
    assert calc["windows_executable"] == "calc.exe"

    custom = app_launcher.resolve_open_intent("افتح openai.com")
    assert custom is not None and custom["url"] == "https://openai.com"

    assert app_launcher.resolve_open_intent("كيف الجو اليوم في الخرطوم؟") is None

    # Test /chat returns direct open action and /actions/open-local-app respects allowlist
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "act.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "act-data")
    )
    app = main_module.create_app(replace(settings, enable_local_tools=True))
    app.dependency_overrides[chat.current_user] = lambda: {"id": "u1"}
    app.dependency_overrides[actions.current_user] = lambda: {"id": "u1"}
    client = TestClient(app)

    chat_res = client.post("/chat", json={"message": "افتح يوتيوب"})
    assert chat_res.status_code == 200
    body = chat_res.json()
    assert body["action"]["id"] == "youtube"
    assert "يوتيوب" in body["translation"]

    launched: list[list[str]] = []

    def fake_popen(cmd, **kwargs):
        launched.append(cmd)
        return None

    monkeypatch.setattr(app_launcher.subprocess, "Popen", fake_popen)

    ok_res = client.post("/actions/open-local-app", json={"target": "notepad.exe"})
    assert ok_res.status_code == 200
    assert ok_res.json()["opened"] is True
    assert launched == [["notepad.exe"]]

    bad_res = client.post("/actions/open-local-app", json={"target": "powershell.exe -enc AAAA"})
    assert bad_res.status_code == 200
    assert bad_res.json()["opened"] is False
    assert launched == [["notepad.exe"]]

    # Verify enable_local_tools=False disables /actions/open-local-app
    restricted = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=False)
    )
    restricted.dependency_overrides[actions.current_user] = lambda: {"id": "u1"}
    restricted_client = TestClient(restricted)
    assert restricted_client.post("/actions/open-local-app", json={"target": "calc.exe"}).status_code == 404


def test_whatsapp_contact_message_and_expanded_apps() -> None:
    wa_contact = app_launcher.resolve_device_action("أرسل رسالة إلى حسن في الواتساب")
    assert wa_contact is not None
    assert wa_contact["id"] == "whatsapp_chat"
    assert wa_contact["contact_name"] == "حسن"
    assert "com.whatsapp" in wa_contact["android_packages"]
    assert "api.whatsapp.com/send" in wa_contact["url"]

    wa_body = app_launcher.resolve_device_action(
        "ارسل رسالة إلى حسن في الواتساب نصها السلام عليكم يا هندسة"
    )
    assert wa_body is not None
    assert wa_body["id"] == "whatsapp_chat"
    assert wa_body["contact_name"] == "حسن"
    assert wa_body["prefill_text"] == "السلام عليكم يا هندسة"

    wa_num = app_launcher.resolve_device_action("ابعت رسالة واتساب إلى 0912345678")
    assert wa_num is not None
    assert wa_num["phone"] == "249912345678"
    assert wa_num["url"] == "https://wa.me/249912345678"

    cam = app_launcher.resolve_device_action("افتح لي الكاميرا")
    assert cam is not None and cam["id"] == "camera"

    settings_app = app_launcher.resolve_device_action("افتح الإعدادات")
    assert settings_app is not None and settings_app["id"] == "settings"
