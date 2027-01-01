from __future__ import annotations

from dataclasses import replace

import pytest
from fastapi.testclient import TestClient

from local_backend.app import database, qr_svg
from local_backend.app import main as main_module
from local_backend.app.config import settings
from local_backend.app.routes import features


def test_qr_encoder_generates_valid_finder_timing_and_png_for_short_and_long_urls() -> None:
    for url in (
        "https://tobi-api-0m9s.onrender.com/s/abc123XY",
        "https://tobi-api-0m9s.onrender.com/s/" + "z" * 110,
    ):
        matrix = qr_svg.encode_qr_matrix(url)
        size = len(matrix)
        assert size >= 21
        assert all(len(row) == size for row in matrix)
        # Top-left, top-right, bottom-left 7x7 finder cores and white separators
        for top, left in ((0, 0), (0, size - 7), (size - 7, 0)):
            assert matrix[top][left] is True
            assert matrix[top + 3][left + 3] is True
            assert matrix[top + 1][left + 1] is False
        # Timing strips
        for i in range(8, size - 8):
            assert matrix[6][i] is (i % 2 == 0)
            assert matrix[i][6] is (i % 2 == 0)
        # Fixed dark module at (size - 8, 8)
        assert matrix[size - 8][8] is True

        svg = qr_svg.render_qr_svg(url)
        assert "<svg" in svg and "<rect" in svg
        png = qr_svg.render_qr_png(url)
        assert png.startswith(b"\x89PNG")


def test_collaborative_shared_room_flow_and_qr_png(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "collab.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "collab-data")
    )
    monkeypatch.setattr(
        features.app_config,
        "settings",
        replace(settings, data_dir=tmp_path / "collab-data"),
    )
    database.initialize_database()

    captured_calls: list[dict] = []

    async def fake_generate_chat(prompt, history, lang, context="", persona_instructions=None):
        captured_calls.append(
            {"prompt": prompt, "history": history, "persona": persona_instructions}
        )
        return {
            "translation": "أهلاً سارة وأحمد! لنقسم المشروع إلى خطتين واضحتين.",
            "emotion": "helpful",
        }

    async def fake_stream_chat(prompt, history, lang, context="", persona_instructions=None, mode="fast"):
        captured_calls.append(
            {"prompt": prompt, "history": history, "persona": persona_instructions, "mode": mode}
        )
        yield "تم "
        yield "التنسيق بنجاح!"

    monkeypatch.setattr(features, "generate_chat", fake_generate_chat)
    monkeypatch.setattr(features, "stream_chat", fake_stream_chat)

    app = main_module.create_app(replace(settings, enable_file_tools=True))
    client = TestClient(app)

    reg = client.post(
        "/auth/register",
        json={
            "email": "ahmed@uni.edu",
            "password": "StrongPassword123",
            "display_name": "أحمد",
        },
    )
    assert reg.status_code == 201
    uh = {"Authorization": f"Bearer {reg.json()['access_token']}"}

    created_chat = client.post("/chats", headers=uh, json={"title": "مشروع التخرج"})
    assert created_chat.status_code == 201
    chat_id = created_chat.json()["chat"]["id"]

    share_res = client.post(
        f"/chats/{chat_id}/share",
        headers=uh,
        json={
            "title": "مشروع التخرج",
            "sender_name": "أحمد",
            "allow_continue": True,
            "messages": [
                {"role": "user", "content": "نريد بناء تطبيق إدارة مهام للجامعة."},
                {"role": "assistant", "content": "رائع يا أحمد! ابدأ بتحديد الأدوار."},
            ],
        },
    )
    assert share_res.status_code == 201
    share = share_res.json()["share"]
    tok = share["token"]
    assert share["owner_name"] == "أحمد"
    assert share["allow_continue"] is True
    assert len(share["qr_matrix"]) >= 21
    assert share["qr_png_url"].endswith(f"/s/{tok}/qr.png")

    # QR endpoints & HTML room
    png_res = client.get(f"/s/{tok}/qr.png")
    assert png_res.status_code == 200
    assert png_res.headers["content-type"].startswith("image/png")
    assert png_res.content.startswith(b"\x89PNG")

    svg_res = client.get(f"/s/{tok}/qr.svg")
    assert svg_res.status_code == 200 and "<svg" in svg_res.text

    html_res = client.get(f"/s/{tok}")
    assert html_res.status_code == 200
    assert "مشروع التخرج" in html_res.text
    assert "أحمد" in html_res.text
    assert "composerPill" in html_res.text

    # Polling does not increment view_count
    v_before = client.get(f"/shared/{tok}?poll=1").json()["view_count"]
    v_after_poll = client.get(f"/shared/{tok}?poll=1").json()["view_count"]
    assert v_after_poll == v_before

    # Teammate 2 (Sara) continues conversation via JSON POST without separate login
    sara_post = client.post(
        f"/shared/{tok}/messages",
        json={
            "message": "أنا سارة، سأتولى تصميم واجهة المهام.",
            "sender_name": "سارة",
            "mode": "fast",
            "ask_ai": True,
        },
    )
    assert sara_post.status_code == 201
    sara_body = sara_post.json()
    assert "سارة" in sara_body["participants"]
    assert "أحمد" in sara_body["participants"]
    assert sara_body["ai_message"]["reply_to_name"] == "سارة"
    assert len(sara_body["messages"]) == 4
    assert "[المشارك: أحمد]" in captured_calls[0]["history"][0]["content"]
    assert "[المشارك: سارة]" in captured_calls[0]["prompt"]
    assert "COLLABORATIVE WORKSPACE MODE" in captured_calls[0]["persona"]

    # Owner's persistent chat history also received the mirrored messages
    mirrored = client.get(f"/chats/{chat_id}/messages", headers=uh).json()["messages"]
    assert any("[سارة]: أنا سارة" in m["content"] for m in mirrored)

    # Team note without calling AI
    note_res = client.post(
        f"/shared/{tok}/messages",
        json={"message": "أحمد: ارفع الكود على GitHub", "sender_name": "سارة", "ask_ai": False},
    )
    assert note_res.status_code == 201
    assert note_res.json()["ai_message"] is None
    assert note_res.json()["messages"][-1]["is_note"] is True

    # SSE streaming turn in shared room
    stream_res = client.post(
        f"/shared/{tok}/messages/stream",
        json={"message": "لخّص مهامنا الآن", "sender_name": "أحمد", "mode": "deep"},
    )
    assert stream_res.status_code == 200
    assert "event: delta" in stream_res.text
    assert "event: done" in stream_res.text
    assert "التنسيق بنجاح" in stream_res.text

    # Owner locks continuing -> colleague receives 403
    lock_res = client.patch(
        f"/shared/{tok}",
        headers=uh,
        json={"allow_continue": False},
    )
    assert lock_res.status_code == 200
    assert lock_res.json()["share"]["allow_continue"] is False

    blocked = client.post(
        f"/shared/{tok}/messages",
        json={"message": "رسالة بعد القفل", "sender_name": "سارة"},
    )
    assert blocked.status_code == 403


def test_per_phone_guest_isolation_history_delete_and_direct_registration(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    from local_backend.app import auth as auth_module
    from local_backend.app import routes as routes_pkg
    from local_backend.app.routes import auth as auth_routes

    cfg = replace(
        settings,
        database_path=tmp_path / "iso.sqlite3",
        data_dir=tmp_path / "iso-data",
        smtp_password=None,
        resend_api_key=None,
    )
    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(main_module, "settings", cfg)
    monkeypatch.setattr(auth_module.app_config, "settings", cfg)
    monkeypatch.setattr(auth_routes.app_config, "settings", cfg)
    monkeypatch.setattr(features.app_config, "settings", cfg)
    del routes_pkg
    database.initialize_database()

    app = main_module.create_app(cfg)
    client = TestClient(app)

    # Without SMTP/Resend, /auth/capabilities disables OTP and direct /auth/register still succeeds
    caps = client.get("/auth/capabilities")
    assert caps.status_code == 200
    assert caps.json()["otp_email_enabled"] is False

    direct_reg = client.post(
        "/auth/register",
        json={
            "email": "meshal.direct@example.com",
            "password": "StrongPassword123",
            "display_name": "meshal",
        },
    )
    assert direct_reg.status_code == 201
    assert direct_reg.json()["user"]["email"] == "meshal.direct@example.com"

    # Two distinct phones using guest mode get completely isolated chat catalogs
    phone_a = client.post("/auth/guest", json={"device_id": "phone-a-001"}).json()
    phone_b = client.post("/auth/guest", json={"device_id": "phone-b-002"}).json()
    assert phone_a["user"]["id"] != phone_b["user"]["id"]
    h_a = {"Authorization": f"Bearer {phone_a['access_token']}"}
    h_b = {"Authorization": f"Bearer {phone_b['access_token']}"}

    c_a = client.post("/chats", headers=h_a, json={"title": "محادثة جهاز A"}).json()["chat"]
    c_b = client.post("/chats", headers=h_b, json={"title": "محادثة جهاز B"}).json()["chat"]

    list_a = client.get("/chats", headers=h_a).json()["chats"]
    list_b = client.get("/chats", headers=h_b).json()["chats"]
    assert [c["id"] for c in list_a] == [c_a["id"]]
    assert [c["id"] for c in list_b] == [c_b["id"]]

    # Phone A shares its chat, Phone B sees Phone A's shared room without mixing catalogs
    share_a = client.post(
        f"/chats/{c_a['id']}/share",
        headers=h_a,
        json={
            "title": "محادثة جهاز A",
            "messages": [{"role": "user", "content": "مرحباً من جهاز A"}],
        },
    ).json()["share"]
    room_view = client.get(f"/shared/{share_a['token']}").json()
    assert room_view["messages"][0]["content"] == "مرحباً من جهاز A"

    # Phone A deletes its chat from sidebar catalog
    del_a = client.delete(f"/chats/{c_a['id']}", headers=h_a)
    assert del_a.status_code == 200
    assert client.get("/chats", headers=h_a).json()["chats"] == []
    assert [c["id"] for c in client.get("/chats", headers=h_b).json()["chats"]] == [c_b["id"]]
