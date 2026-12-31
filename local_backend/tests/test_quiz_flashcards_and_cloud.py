from __future__ import annotations

from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from local_backend.app import config as app_config
from local_backend.app import database, email_sender, feedback_notifier
from local_backend.app import main as main_module
from local_backend.app.routes import auth as auth_routes
from local_backend.app.routes import tutor


def test_cloud_readiness_health_capabilities_and_resend_from_sender(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setenv("RESEND_API_KEY", "re_test_token")
    monkeypatch.delenv("RESEND_FROM_EMAIL", raising=False)
    monkeypatch.setenv("DATABASE_URL", "postgresql://user:pass@db.example.com:5432/postgres")
    monkeypatch.setenv("TOBI_PUBLIC_BASE_URL", "https://tobi-api-0m9s.onrender.com/")
    monkeypatch.setenv("ULTRAMSG_INSTANCE_ID", "inst_123")
    monkeypatch.setenv("ULTRAMSG_TOKEN", "tok_456")

    cfg = app_config.Settings.from_env()
    assert cfg.resend_from_email == "Tobi AI <onboarding@resend.dev>"
    assert cfg.smtp_from_email == "2499tobi@gmail.com"
    assert cfg.public_base_url == "https://tobi-api-0m9s.onrender.com"
    assert email_sender.has_email_delivery_configured(cfg) is True
    assert feedback_notifier.has_whatsapp_auto_configured(cfg) is True

    captured_resend: dict[str, object] = {}

    class _FakeResponse:
        status_code = 200

    class _FakeAsyncClient:
        def __init__(self, **_kw) -> None:
            pass

        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args):
            return False

        async def post(self, url, *, headers=None, json=None):
            captured_resend["url"] = url
            captured_resend["headers"] = headers
            captured_resend["json"] = json
            return _FakeResponse()

    monkeypatch.setattr(email_sender.httpx, "AsyncClient", _FakeAsyncClient)

    import asyncio

    sent, channel = asyncio.run(
        email_sender.send_transactional_email(
            cfg,
            recipient="student@example.com",
            subject="OTP",
            text_body="123456",
            html_body="<p>123456</p>",
        )
    )
    assert sent is True
    assert channel == "resend"
    assert captured_resend["json"]["from"] == "Tobi AI <onboarding@resend.dev>"

    sqlite_cfg = replace(
        cfg,
        database_url=None,
        database_path=tmp_path / "cloud_check.sqlite3",
        data_dir=tmp_path / "cloud_data",
    )
    monkeypatch.setattr(app_config, "settings", sqlite_cfg)
    monkeypatch.setattr(database, "settings", sqlite_cfg)
    monkeypatch.setattr(main_module, "settings", sqlite_cfg)

    app = main_module.create_app(sqlite_cfg)
    client = TestClient(app)

    head_health = client.head("/health")
    assert head_health.status_code == 200

    health_data = client.get("/health").json()
    assert health_data["status"] == "ok"
    assert health_data["database_mode"] == "sqlite"
    assert health_data["email_delivery_enabled"] is True
    assert health_data["whatsapp_auto_enabled"] is True
    assert health_data["public_links_enabled"] is True
    assert "re_test_token" not in str(health_data)

    caps = client.get("/auth/capabilities").json()
    assert caps["otp_email_enabled"] is True
    assert caps["password_reset_enabled"] is True
    assert caps["whatsapp_auto_enabled"] is True
    assert caps["database_mode"] == "sqlite"
    assert caps["public_links_enabled"] is True


def test_tutor_quiz_evaluate_and_flashcards_flow(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    cfg = replace(
        app_config.settings,
        database_path=tmp_path / "tutor_study.sqlite3",
        data_dir=tmp_path / "tutor_data",
        enable_file_tools=True,
    )
    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(main_module, "settings", cfg)

    app = main_module.create_app(cfg)
    app.dependency_overrides[tutor.current_user] = lambda: {"id": "u_tutor"}

    async def fake_llm(*, schema_name: str, **_kw):
        if schema_name == "tobi_tutor_quiz":
            return {
                "title_ar": "اختبار المعادلات الخطية",
                "questions": [
                    {
                        "id": 1,
                        "type": "mcq",
                        "skill_tag": "نقل الحدود",
                        "question_ar": "ما قيمة س في المعادلة التالية؟",
                        "expression": "2x + 6 = 14",
                        "options": ["2", "4", "6", "8"],
                        "correct_index": 1,
                        "explanation_ar": "بطرح 6 ثم القسمة على 2 نحصل على 4.",
                    },
                    {
                        "id": 2,
                        "type": "tf",
                        "skill_tag": "التعويض والتحقق",
                        "question_ar": "القيمة س = 3 تحقق المعادلة 3x = 9.",
                        "expression": "3x = 9",
                        "options": ["صحيح", "خطأ"],
                        "correct_index": 0,
                        "explanation_ar": "لأن 3 × 3 = 9 بالفعل.",
                    },
                ],
            }
        return {
            "title_ar": "بطاقات مراجعة الجبر",
            "cards": [
                {
                    "id": 1,
                    "front_ar": "الخطوة الأولى في حل المعادلة",
                    "expression": "ax + b = c",
                    "back_ar": "نقل الثابت إلى الطرف الآخر بعكس الإشارة.",
                    "tip_ar": "تذكّر عكس الإشارة عند عبور علامة اليساوي.",
                },
                {
                    "id": 2,
                    "front_ar": "الخطوة الثانية بعد عزل المجهول",
                    "expression": "ax = d",
                    "back_ar": "قسمة الطرفين على معامل المجهول.",
                    "tip_ar": "المعامل الملاصق لـ س يُزال بالقسمة.",
                },
            ],
        }

    monkeypatch.setattr(tutor, "_structured_llm_json", fake_llm)
    client = TestClient(app)

    quiz_res = client.post(
        "/tutor/quiz",
        json={
            "subject": "math",
            "topic": "المعادلات الخطية",
            "level": "beginner",
            "lesson_context": "شرحنا نقل الثابت والقسمة على المعامل.",
            "question_count": 3,
        },
    )
    assert quiz_res.status_code == 200
    quiz_json = quiz_res.json()
    assert quiz_json["title_ar"] == "اختبار المعادلات الخطية"
    assert len(quiz_json["questions"]) == 2
    assert quiz_json["questions"][1]["type"] == "tf"

    eval_res = client.post(
        "/tutor/quiz/evaluate",
        json={
            "title_ar": quiz_json["title_ar"],
            "subject": "math",
            "questions": [
                {**quiz_json["questions"][0], "selected_index": 1},
                {**quiz_json["questions"][1], "selected_index": 1},
            ],
        },
    )
    assert eval_res.status_code == 200
    eval_json = eval_res.json()
    assert eval_json["correct_count"] == 1
    assert eval_json["total_questions"] == 2
    assert eval_json["score_percent"] == 50
    assert eval_json["strong_skills"] == ["نقل الحدود"]
    assert eval_json["weak_skills"] == ["التعويض والتحقق"]
    assert "التعويض والتحقق" in eval_json["advice_ar"]

    cards_res = client.post(
        "/tutor/flashcards",
        json={
            "subject": "math",
            "topic": "المعادلات الخطية",
            "level": "beginner",
            "card_count": 4,
        },
    )
    assert cards_res.status_code == 200
    cards_json = cards_res.json()
    assert len(cards_json["cards"]) == 2
    assert "عكس الإشارة" in cards_json["cards"][0]["tip_ar"]


def test_tutor_stage_catalog_large_quiz_and_flashcard_fallback(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    cfg = replace(
        app_config.settings,
        database_path=tmp_path / "tutor_fallback.sqlite3",
        data_dir=tmp_path / "tutor_fallback_data",
        enable_file_tools=True,
    )
    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(main_module, "settings", cfg)

    app = main_module.create_app(cfg)
    app.dependency_overrides[tutor.current_user] = lambda: {"id": "u_stage"}

    async def failing_llm(**_kw):
        raise RuntimeError("LLM temporarily unavailable")

    monkeypatch.setattr(tutor, "_structured_llm_json", failing_llm)

    client = TestClient(app)
    cards_res = client.post(
        "/tutor/flashcards",
        json={
            "subject": "medicine",
            "subject_label": "الطب البشري والجراحة",
            "stage": "المرحلة الجامعية",
            "major": "الطب البشري والجراحة",
            "topic": "الدورة الدموية الكبرى",
            "level": "advanced",
            "card_count": 8,
        },
    )
    assert cards_res.status_code == 200
    cards_data = cards_res.json()
    assert len(cards_data["cards"]) == 8

    quiz_res = client.post(
        "/tutor/quiz",
        json={
            "subject": "physics",
            "subject_label": "فيزياء",
            "stage": "المرحلة الثانوية",
            "track": "المسار العلمي",
            "topic": "قانون نيوتن الثاني",
            "level": "intermediate",
            "question_count": 15,
        },
    )
    assert quiz_res.status_code == 200
    quiz_data = quiz_res.json()
    assert len(quiz_data["questions"]) == 15

    # Primary manual subject also works without 422 validation errors.
    manual_res = client.post(
        "/tutor/flashcards",
        json={
            "subject": "general",
            "subject_label": "التربية الإسلامية",
            "stage": "المرحلة الابتدائية",
            "topic": "أركان الإسلام",
            "level": "beginner",
            "card_count": 6,
        },
    )
    assert manual_res.status_code == 200
    assert len(manual_res.json()["cards"]) == 6


def test_tutor_rag_upload_exam_flashcards_and_explain_more(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    from local_backend.app import rag_store

    cfg = replace(
        app_config.settings,
        database_path=tmp_path / "tutor_rag.sqlite3",
        data_dir=tmp_path / "tutor_rag_data",
        enable_file_tools=True,
    )
    monkeypatch.setattr(app_config, "settings", cfg)
    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(main_module, "settings", cfg)

    app = main_module.create_app(cfg)
    app.dependency_overrides[tutor.current_user] = lambda: {"id": "u_rag"}

    captured_prompts: list[str] = []

    async def failing_llm(*, user_content: str = "", **_kw):
        captured_prompts.append(user_content)
        raise RuntimeError("offline fallback check")

    monkeypatch.setattr(tutor, "_structured_llm_json", failing_llm)

    client = TestClient(app)

    sample_text = (
        "[صفحة 1]\n"
        "قانون أوم يصف العلاقة بين الجهد الكهربائي والتيار الكهربائي والمقاومة.\n"
        "تُكتب المعادلة الأساسية لقانون أوم بالصيغة V = I × R حيث يقاس الجهد بالفولت.\n\n"
        "[صفحة 2]\n"
        "في التوصيل على التوالي تتجمع المقاومات مباشرة بينما في التوازي تقل المقاومة المكافئة.\n"
        "القدرة الكهربائية تساوي حاصل ضرب الجهد في شدة التيار وتُقاس بوحدة الواط.\n"
    )
    upload_res = client.post(
        "/tutor/rag/upload",
        files={
            "file": (
                "physics_notes.txt",
                sample_text.encode("utf-8"),
                "text/plain",
            )
        },
    )
    assert upload_res.status_code == 200
    doc = upload_res.json()["document"]
    doc_id = doc["doc_id"]
    assert doc["filename"] == "physics_notes.txt"
    assert doc["chunk_count"] >= 2

    list_res = client.get("/tutor/rag/documents")
    assert list_res.status_code == 200
    assert any(d["doc_id"] == doc_id for d in list_res.json()["documents"])

    quiz_res = client.post(
        "/tutor/quiz",
        json={
            "subject": "physics",
            "subject_label": "فيزياء",
            "topic": "قانون أوم",
            "level": "intermediate",
            "question_count": 6,
            "rag_doc_id": doc_id,
        },
    )
    assert quiz_res.status_code == 200
    quiz_data = quiz_res.json()
    assert quiz_data["rag_source"] == "physics_notes.txt"
    assert len(quiz_data["questions"]) == 6
    assert any("قانون أوم" in p for p in captured_prompts)

    cards_res = client.post(
        "/tutor/flashcards",
        json={
            "subject": "physics",
            "subject_label": "فيزياء",
            "topic": "القدرة الكهربائية",
            "level": "intermediate",
            "card_count": 4,
            "rag_doc_id": doc_id,
        },
    )
    assert cards_res.status_code == 200
    cards_data = cards_res.json()
    assert cards_data["rag_source"] == "physics_notes.txt"
    assert len(cards_data["cards"]) == 4

    more_res = client.post(
        "/tutor/explain-more",
        json={
            "subject": "physics",
            "subject_label": "فيزياء",
            "target_text": "قانون أوم",
            "current_explanation": "V = I × R",
            "mode": "simpler",
            "rag_doc_id": doc_id,
        },
    )
    assert more_res.status_code == 200
    more_data = more_res.json()
    assert more_data["rag_source"] == "physics_notes.txt"
    assert more_data["explanation_ar"]
    assert len(more_data["key_points"]) >= 1

    # PDF upload via RAG also works end-to-end.
    from local_backend.app.arabic_pdf import render_text_to_pdf_bytes

    pdf_bytes = render_text_to_pdf_bytes("Ohm law connects voltage current and resistance.")
    pdf_up = client.post(
        "/tutor/rag/upload",
        files={"file": ("ohm.pdf", pdf_bytes, "application/pdf")},
    )
    assert pdf_up.status_code == 200
    assert pdf_up.json()["document"]["format"] == "pdf"

    # PPTX upload via RAG (regression test for python-pptx slides slicing crash).
    import io
    from pptx import Presentation

    prs = Presentation()
    slide = prs.slides.add_slide(prs.slide_layouts[1])
    slide.shapes.title.text = "مقدمة في هندسة البرمجيات"
    slide.placeholders[1].text = "مبادئ التصميم المعياري واختبار الوحدات البرمجية."
    pptx_buf = io.BytesIO()
    prs.save(pptx_buf)
    pptx_up = client.post(
        "/tutor/rag/upload",
        files={
            "file": (
                "lecture.pptx",
                pptx_buf.getvalue(),
                "application/vnd.openxmlformats-officedocument.presentationml.presentation",
            )
        },
    )
    assert pptx_up.status_code == 200
    assert pptx_up.json()["document"]["format"] == "presentation"
    assert pptx_up.json()["document"]["chunk_count"] >= 1

    del_res = client.delete(f"/tutor/rag/documents/{doc_id}")
    assert del_res.status_code == 200
    assert rag_store.load_rag_document("u_rag", doc_id) is None

    # Confirm default RAG limit is 100MB and streaming cap rejects oversized files with 413.
    assert tutor._MAX_RAG_FILE_BYTES == 100 * 1024 * 1024
    assert rag_store._MAX_CHUNKS_PER_DOC == 1200
    assert rag_store._MAX_RAW_CHARS == 1_200_000
    monkeypatch.setattr(tutor, "_MAX_RAG_FILE_BYTES", 512)
    too_big = client.post(
        "/tutor/rag/upload",
        files={"file": ("huge.txt", b"a" * 1024, "text/plain")},
    )
    assert too_big.status_code == 413
