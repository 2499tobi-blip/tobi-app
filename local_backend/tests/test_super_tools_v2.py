from __future__ import annotations

from fastapi.testclient import TestClient

from local_backend.app.main import create_app


def _guest_headers(client: TestClient, device_id: str = "super-v2-dev") -> dict[str, str]:
    resp = client.post("/auth/guest", json={"device_id": device_id})
    assert resp.status_code == 200
    token = resp.json()["access_token"]
    return {"Authorization": f"Bearer {token}"}


def test_super_tools_v2_endpoints(tmp_path, monkeypatch):
    from dataclasses import replace

    from local_backend.app import config as app_config
    from local_backend.app.routes import super_tools

    monkeypatch.setenv("DATA_DIR", str(tmp_path))
    monkeypatch.setattr(
        super_tools.app_config,
        "settings",
        replace(app_config.settings, groq_api_key=None),
    )
    app = create_app()
    with TestClient(app) as client:
        # 1. System Status (#42)
        st = client.get("/status")
        assert st.status_code == 200
        body = st.json()
        assert body["api"] == "online"
        assert "database" in body and "ai_provider" in body

        headers = _guest_headers(client)

        # 2. Prompt Enhancer (#8)
        ep = client.post(
            "/chat/enhance-prompt",
            headers=headers,
            json={"prompt": "اشرح الذكاء الاصطناعي", "language": "ar", "style": "detailed"},
        )
        assert ep.status_code == 200
        assert len(ep.json()["enhanced"]) > 15

        # 3. Interactive Mind Map (#13)
        mm = client.post(
            "/tutor/mindmap",
            headers=headers,
            json={"topic": "Newton Laws", "language": "en"},
        )
        assert mm.status_code == 200
        assert mm.json()["root"]["children"]

        # 4. AI Slide Deck (#25)
        sd = client.post(
            "/tutor/slide-deck",
            headers=headers,
            json={"topic": "الطاقة الشمسية", "slide_count": 5, "language": "ar"},
        )
        assert sd.status_code == 200
        assert len(sd.json()["slides"]) >= 3

        # 5. Feynman Evaluator (#20)
        fy = client.post(
            "/tutor/feynman",
            headers=headers,
            json={
                "topic": "Gravity",
                "explanation": "Gravity pulls objects with mass toward each other like Earth pulling apples down.",
                "language": "en",
            },
        )
        assert fy.status_code == 200
        assert 0 <= fy.json()["score"] <= 100

        # 6. A4 Cheat Sheet (#21)
        cs = client.post(
            "/tutor/cheatsheet",
            headers=headers,
            json={"topic": "الاشتقاق", "language": "ar"},
        )
        assert cs.status_code == 200
        assert cs.json()["sections"]

        # 7. Multi-Doc RAG query (#16)
        rag = client.post(
            "/tutor/rag/query-multi",
            headers=headers,
            json={"doc_ids": ["missing-doc-id"], "query": "test"},
        )
        assert rag.status_code == 200
        assert rag.json()["citations"] == []
