from __future__ import annotations

import io
from dataclasses import replace

import pytest
from fastapi.testclient import TestClient
from PIL import Image

from local_backend.app import app_launcher, database, emotions
from local_backend.app import main as main_module
from local_backend.app.config import settings
from local_backend.app.routes import media_ai, tutor


def test_character_emotions_react_to_kindness_hurt_and_apology() -> None:
    warm = emotions.evaluate_user_sentiment("شكراً يا مبدع والله فنان!", current_affection=70)
    assert warm.sentiment == "warm"
    assert warm.affection_score > 70
    assert warm.emotion_override in {"happy", "loving"}

    hurt = emotions.evaluate_user_sentiment("أنت غبي وفاشل", current_affection=warm.affection_score)
    assert hurt.sentiment == "hurt"
    assert hurt.affection_score < warm.affection_score
    assert hurt.emotion_override in {"sad", "annoyed"}

    forgiving = emotions.evaluate_user_sentiment("آسف يا توبي حقك علي", current_affection=40)
    assert forgiving.sentiment == "forgiving"
    assert forgiving.affection_score > 55
    assert forgiving.emotion_override == "happy"


def test_live_device_commands_alarms_timers_and_controls() -> None:
    alarm_am = app_launcher.resolve_device_action("أضبط لي المنبه على الساعة 6:30 الصباح")
    assert alarm_am is not None
    assert alarm_am["type"] == "set_alarm"
    assert alarm_am["hour"] == 6 and alarm_am["minute"] == 30

    alarm_pm = app_launcher.resolve_device_action("صحيني الساعة ٧:١٥ مساء")
    assert alarm_pm is not None
    assert alarm_pm["type"] == "set_alarm"
    assert alarm_pm["hour"] == 19 and alarm_pm["minute"] == 15

    timer = app_launcher.resolve_device_action("اعمل مؤقت 5 دقائق")
    assert timer is not None
    assert timer["type"] == "set_timer"
    assert timer["seconds"] == 300

    shade = app_launcher.resolve_device_action("نزل لي الستارة")
    assert shade is not None and shade["command"] == "open_notifications"

    scroll = app_launcher.resolve_device_action("انزل لتحت")
    assert scroll is not None and scroll["command"] == "scroll_down"


def test_tutor_songs_and_vision_routes(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "sup.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "sup-data")
    )
    app = main_module.create_app(replace(settings, enable_file_tools=True))
    app.dependency_overrides[tutor.current_user] = lambda: {"id": "u1"}
    app.dependency_overrides[media_ai.current_user] = lambda: {"id": "u1"}

    async def fake_tutor_llm(*, schema_name: str, **_kwargs):
        if schema_name == "tobi_private_tutor_lesson":
            return {
                "title_ar": "حل معادلة من الدرجة الأولى",
                "intro_sd": "شوف الحكاية دي ببساطة يا بطل.",
                "steps": [
                    {
                        "step_number": 1,
                        "heading": "ننقل الثابت",
                        "expression": "2x = 10",
                        "explanation_sd": "نودي الرقم للطرف التاني.",
                    }
                ],
                "english_phrases": [
                    {
                        "english": "Step by step",
                        "arabic_meaning": "خطوة بخطوة",
                        "pronunciation_hint": "ستيب باي ستيب",
                    }
                ],
                "practice_question": "كم قيمة x في 3x = 15؟",
                "hint_sd": "اقسم على 3",
                "correct_answer": "5",
            }
        return {"is_correct": True, "feedback_sd": "برافو عليك يا بطل! إجابة 100% صحيحة."}

    monkeypatch.setattr(tutor, "_structured_llm_json", fake_tutor_llm)

    client = TestClient(app)
    lesson = client.post(
        "/tutor/lesson",
        json={"subject": "math", "topic": "حل المعادلة 2x + 4 = 14", "level": "beginner"},
    )
    assert lesson.status_code == 200
    assert lesson.json()["steps"][0]["expression"] == "2x = 10"

    graded = client.post(
        "/tutor/check",
        json={
            "question": "3x = 15",
            "correct_answer": "5",
            "student_answer": "5",
            "subject": "math",
        },
    )
    assert graded.status_code == 200 and graded.json()["is_correct"] is True

    async def fake_stt(_data: bytes, **_kw):
        return {"text": "يا بلدنا يا نيل يا خالدة", "language": "ar", "duration": 4.0}

    async def fake_itunes(_q: str):
        return [{"title": "أغنية سودانية", "artist": "فنان سوداني", "collection": "النيل", "year": "1990"}]

    async def fake_ddg(_q: str):
        return "أغنية يا بلدنا - فنان سوداني"

    async def fake_media_llm(*, schema_name: str, **_kwargs):
        if schema_name == "tobi_song_recognition":
            return {
                "recognized": True,
                "song_title": "أغنية سودانية",
                "artist": "فنان سوداني",
                "album_or_year": "النيل 1990",
                "confidence": "high",
                "youtube_query": "فنان سوداني أغنية سودانية",
                "summary_sd": "أبشر! دي أغنية سودانية معروفة.",
            }
        return {
            "answer_sd": "شايف قائمة أزرار في أعلى الشاشة وزر متابعة.",
            "emotion": "helpful",
            "suggested_command": "scroll_down",
        }

    monkeypatch.setattr(media_ai, "transcribe_audio_bytes", fake_stt)
    monkeypatch.setattr(media_ai, "_query_itunes_tracks", fake_itunes)
    monkeypatch.setattr(media_ai, "search_duckduckgo", fake_ddg)
    monkeypatch.setattr(media_ai, "_structured_llm_json", fake_media_llm)

    song = client.post(
        "/songs/recognize",
        files={"file": ("clip.webm", b"RIFFfakeaudio", "audio/webm")},
    )
    assert song.status_code == 200
    assert song.json()["recognized"] is True

    buf = io.BytesIO()
    Image.new("RGB", (120, 80), color=(20, 30, 50)).save(buf, format="JPEG")
    vis = client.post(
        "/vision/analyze",
        data={"question": "شايف شنو في شاشتي؟", "screen_text": "فيسبوك - الرئيسية"},
        files={"file": ("screen.jpg", buf.getvalue(), "image/jpeg")},
    )
    assert vis.status_code == 200
    assert vis.json()["suggested_command"] == "scroll_down"
