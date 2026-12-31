from __future__ import annotations

from dataclasses import replace

from fastapi.testclient import TestClient

from local_backend.app import config as app_config
from local_backend.app.database import initialize_database
from local_backend.app.main import create_app


def _make_client(tmp_path, monkeypatch, *, admin_password: str = "secret-admin-pass-123"):
    cfg = replace(
        app_config.settings,
        data_dir=tmp_path,
        database_path=tmp_path / "admin_test.sqlite3",
        database_url=None,
        enable_local_tools=True,
        enable_file_tools=False,
        admin_password=admin_password,
        admin_emails=("admin@tobi.test",),
    )
    monkeypatch.setattr(app_config, "settings", cfg)
    from local_backend.app import database, telemetry
    from local_backend.app.routes import admin as admin_routes

    monkeypatch.setattr(database, "settings", cfg)
    monkeypatch.setattr(admin_routes, "app_config", app_config)
    monkeypatch.setattr(telemetry, "connect", database.connect)
    monkeypatch.setattr(admin_routes, "connect", database.connect)

    initialize_database(cfg.database_path)
    app = create_app(cfg)
    return TestClient(app)


def test_admin_dashboard_end_to_end(tmp_path, monkeypatch):
    with _make_client(tmp_path, monkeypatch) as client:
        # 1. Admin HTML page loads cleanly
        page = client.get("/admin")
        assert page.status_code == 200
        assert "Tobi Admin" in page.text

        # 2. Unauthorized access blocked
        assert client.get("/api/admin/overview").status_code == 401
        bad = client.post("/api/admin/login", json={"access_key": "wrong-key"})
        assert bad.status_code == 401

        # 3. Create registered user, guest user, feedback, and client error
        reg = client.post(
            "/auth/register",
            json={
                "email": "user@example.com",
                "password": "StrongPassword123!",
                "display_name": "Mohammed",
            },
        )
        assert reg.status_code == 201
        user_token = reg.json()["access_token"]
        user_id = reg.json()["user"]["id"]
        user_headers = {"Authorization": f"Bearer {user_token}"}

        guest = client.post("/auth/guest", json={"device_id": "dev-123"})
        assert guest.status_code == 200

        fb = client.post(
            "/feedback",
            headers=user_headers,
            json={
                "comment": "تواجهني مشكلة في تحميل الملفات الكبيرة",
                "rating": 2,
                "category": "complaint",
            },
        )
        assert fb.status_code == 201
        fb_id = fb.json()["feedback"]["id"]

        err = client.post(
            "/telemetry/client-error",
            json={
                "level": "error",
                "source": "flutter-client",
                "route": "tutor",
                "message": "RenderFlex overflowed by 12 pixels",
                "details": "Fake stack trace",
            },
        )
        assert err.status_code == 202

        # 4. Admin logs in with valid key
        login = client.post("/api/admin/login", json={"access_key": "secret-admin-pass-123"})
        assert login.status_code == 200
        admin_headers = {"Authorization": f"Bearer {login.json()['access_token']}"}

        # 5. Overview telemetry reflects real DB data
        ov = client.get("/api/admin/overview", headers=admin_headers)
        assert ov.status_code == 200
        data = ov.json()
        assert data["users"]["total"] == 2
        assert data["users"]["registered"] == 1
        assert data["users"]["guests"] == 1
        assert data["feedback"]["open_complaints"] == 1
        assert data["feedback"]["avg_rating"] == 2.0
        assert data["issues"]["open"] >= 1
        assert len(data["charts"]["days"]) == 14

        # 6. Users listing & disable enforcement
        ulist = client.get("/api/admin/users?kind=registered", headers=admin_headers)
        assert ulist.status_code == 200
        assert ulist.json()["total_matched"] == 1

        detail = client.get(f"/api/admin/users/{user_id}", headers=admin_headers)
        assert detail.status_code == 200
        assert len(detail.json()["feedback"]) == 1

        disable = client.patch(
            f"/api/admin/users/{user_id}",
            headers=admin_headers,
            json={"is_disabled": True},
        )
        assert disable.status_code == 200
        # Disabled user sessions are cleared
        assert client.get("/feedback", headers=user_headers).status_code == 401

        # 7. Feedback triage & admin note update
        fblist = client.get("/api/admin/feedback?category=complaint", headers=admin_headers)
        assert fblist.status_code == 200
        assert fblist.json()["feedback"][0]["id"] == fb_id

        upd_fb = client.patch(
            f"/api/admin/feedback/{fb_id}",
            headers=admin_headers,
            json={"status": "resolved", "admin_note": "تمت زيادة الحد إلى 100MB"},
        )
        assert upd_fb.status_code == 200
        assert upd_fb.json()["status"] == "resolved"

        # 8. Issue monitor resolve & purge
        iss = client.get("/api/admin/issues?status=open", headers=admin_headers)
        assert iss.status_code == 200
        flutter_issue = next(
            i for i in iss.json()["issues"] if i["source"] == "flutter-client"
        )
        res_iss = client.patch(
            f"/api/admin/issues/{flutter_issue['id']}",
            headers=admin_headers,
            json={"status": "resolved"},
        )
        assert res_iss.status_code == 200
        purged = client.delete("/api/admin/issues/resolved", headers=admin_headers)
        assert purged.status_code == 200
        assert purged.json()["deleted"] >= 1
