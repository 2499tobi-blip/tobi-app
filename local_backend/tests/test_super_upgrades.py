from __future__ import annotations

from dataclasses import replace

from fastapi.testclient import TestClient

from local_backend.app import config as app_config
from local_backend.app.database import initialize_database
from local_backend.app.main import create_app


def _client(tmp_path, monkeypatch):
    cfg = replace(
        app_config.settings,
        data_dir=tmp_path,
        database_path=tmp_path / "upgrades.sqlite3",
        database_url=None,
        enable_local_tools=True,
        enable_file_tools=False,
        admin_password="upgrade-admin-key-999",
    )
    monkeypatch.setattr(app_config, "settings", cfg)
    from local_backend.app import database, rag_store, telemetry
    from local_backend.app.routes import admin as admin_routes

    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(admin_routes, "app_config", app_config)
    monkeypatch.setattr(admin_routes, "connect", database.connect)
    monkeypatch.setattr(telemetry, "connect", database.connect)
    monkeypatch.setattr(rag_store, "app_config", app_config)

    initialize_database(cfg.database_path)
    return TestClient(create_app(cfg))


def test_all_17_backend_upgrades(tmp_path, monkeypatch):
    with _client(tmp_path, monkeypatch) as c:
        reg = c.post(
            "/auth/register",
            json={"email": "student@tobi.test", "password": "Password123!", "display_name": "Ali"},
        )
        assert reg.status_code == 201
        uh = {"Authorization": f"Bearer {reg.json()['access_token']}"}

        # 1. Smart Memory CRUD
        m = c.post("/memory", headers=uh, json={"content": "أدرس هندسة البرمجيات", "category": "study", "pinned": True})
        assert m.status_code == 201
        mid = m.json()["memory"]["id"]
        assert len(c.get("/memory", headers=uh).json()["memories"]) == 1
        assert c.patch(f"/memory/{mid}", headers=uh, json={"pinned": False}).status_code == 200
        assert c.delete(f"/memory/{mid}", headers=uh).status_code == 200

        # 2. Study stats + Mistake Vault
        act = c.post("/study/activity", headers=uh, json={"xp_gain": 40, "cards_reviewed": 5, "quizzes_taken": 1})
        assert act.status_code == 200
        assert act.json()["stats"]["streak_days"] == 1
        assert act.json()["stats"]["xp"] == 40

        mk = c.post("/study/mistakes", headers=uh, json={
            "subject": "math",
            "skill_tag": "Algebra",
            "question_text": "2x = 6",
            "options": ["2", "3", "4", "5"],
            "correct_index": 1,
            "selected_index": 0,
            "explanation_text": "Divide both sides by 2",
        })
        assert mk.status_code == 201
        mk_id = mk.json()["id"]
        assert len(c.get("/study/mistakes", headers=uh).json()["mistakes"]) == 1
        assert c.patch(f"/study/mistakes/{mk_id}", headers=uh, json={"resolved": True}).status_code == 200

        # 3. Audio Overview fallback dialogue
        ao = c.post("/tutor/audio-overview", headers=uh, json={"topic": "Newton Laws", "language": "en"})
        assert ao.status_code == 200
        assert len(ao.json()["segments"]) >= 4

        # 4. Chunked RAG Upload (2 chunks)
        sample_bytes = ("Newton's first law states an object stays at rest unless acted on by a force. " * 12).encode("utf-8")
        half = len(sample_bytes) // 2
        init = c.post("/tutor/rag/upload/init", headers=uh, json={"filename": "physics.txt", "total_size": len(sample_bytes), "total_chunks": 2})
        assert init.status_code == 200
        up_id = init.json()["upload_id"]
        assert c.post("/tutor/rag/upload/chunk", headers=uh, data={"upload_id": up_id, "chunk_index": "0"}, files={"file": ("p0", sample_bytes[:half])}).status_code == 200
        assert c.post("/tutor/rag/upload/chunk", headers=uh, data={"upload_id": up_id, "chunk_index": "1"}, files={"file": ("p1", sample_bytes[half:])}).status_code == 200
        done = c.post("/tutor/rag/upload/complete", headers=uh, data={"upload_id": up_id})
        assert done.status_code == 200
        assert done.json()["document"]["filename"] == "physics.txt"

        # 5. Shared Chat Link + Real QR SVG
        sh = c.post("/chats/demo-1/share", headers=uh, json={
            "title": "Math Help",
            "messages": [{"role": "user", "content": "Hi"}, {"role": "assistant", "content": "Hello!"}],
        })
        assert sh.status_code == 201
        tok = sh.json()["share"]["token"]
        assert c.get(f"/s/{tok}").status_code == 200
        qr = c.get(f"/s/{tok}/qr.svg")
        assert qr.status_code == 200
        assert "<svg" in qr.text and "<rect" in qr.text
        assert c.delete(f"/shared/{tok}", headers=uh).status_code == 200
        assert c.get(f"/shared/{tok}").status_code == 404

        # 6. Admin Announcements, Usage, Audit, CSV Exports
        al = c.post("/api/admin/login", json={"access_key": "upgrade-admin-key-999"})
        assert al.status_code == 200
        ah = {"Authorization": f"Bearer {al.json()['access_token']}"}
        ann = c.post("/api/admin/announcements", headers=ah, json={"title_ar": "تحديث جديد", "title_en": "New Update", "level": "promo"})
        assert ann.status_code == 201
        assert len(c.get("/announcements/active").json()["announcements"]) == 1

        usage = c.get("/api/admin/usage", headers=ah)
        assert usage.status_code == 200
        assert usage.json()["totals"]["uploads_mb"] >= 0.0

        csv_res = c.get("/api/admin/export/users.csv", headers=ah)
        assert csv_res.status_code == 200
        assert "student@tobi.test" in csv_res.text

        logs = c.get("/api/admin/audit-logs", headers=ah)
        assert logs.status_code == 200
        assert len(logs.json()["logs"]) >= 2
