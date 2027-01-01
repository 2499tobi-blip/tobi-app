from __future__ import annotations

import asyncio
import io

import pytest
from fastapi import HTTPException, UploadFile
from fastapi.testclient import TestClient

from local_backend.app import database
from local_backend.app import main as main_module
from local_backend.app import ollama as ollama_module
from local_backend.app.config import settings
from local_backend.app.ollama import (
    is_coding_query,
    reasoning_effort,
    requests_web_search,
)
from local_backend.app.validation import read_upload


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Help me debug this Python function", True),
        ("What is the latest weather today?", False),
        ("Explain photosynthesis", False),
        ("Write a SQL query to group sales", True),
    ],
)
def test_model_router(text: str, expected: bool) -> None:
    assert is_coding_query(text) is expected


def test_generate_chat_uses_focused_multilingual_model_prompt(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    captured: dict = {}

    async def fake_ollama_request(path, payload):
        captured["path"] = path
        captured["payload"] = payload
        return {
            "message": {
                "content": (
                    '{"translation":"إجابة واضحة","emotion":"friendly"}'
                )
            }
        }

    monkeypatch.setattr(
        ollama_module,
        "settings",
        replace(settings, chat_provider="ollama", ollama_general_model="qwen3:4b"),
    )
    monkeypatch.setattr(ollama_module, "ollama_request", fake_ollama_request)

    reply = asyncio.run(ollama_module.generate_chat("اشرح الفكرة", [], "Arabic"))

    assert reply["translation"] == "إجابة واضحة"
    assert captured["path"] == "/api/chat"
    payload = captured["payload"]
    assert payload["model"] == "qwen3:4b"
    assert payload["think"] is False
    assert payload["options"] == {"temperature": 0.7, "top_p": 0.8, "top_k": 20}
    system_prompt = payload["messages"][0]["content"]
    assert "eloquent Modern Standard Arabic" in system_prompt
    assert "Modern Standard Arabic" in system_prompt
    assert "without repeating or translating the question" in system_prompt
    assert '"japanese"' not in system_prompt
    assert "/no_think" in system_prompt


def test_generate_chat_uses_groq_chat_completions_for_multilingual_chat(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    captured: dict = {}

    async def fake_groq_request(payload):
        captured["payload"] = payload
        return {
            "choices": [
                {
                    "message": {
                        "content": (
                            '{"translation":"إجابة دقيقة","emotion":"friendly"}'
                        )
                    }
                }
            ]
        }

    monkeypatch.setattr(
        ollama_module,
        "settings",
        replace(
            settings,
            chat_provider="groq",
            groq_api_key="test-key",
            groq_model="openai/gpt-oss-120b",
        ),
    )
    monkeypatch.setattr(ollama_module, "groq_request", fake_groq_request)

    reply = asyncio.run(
        ollama_module.generate_chat(
            "ساعدني أراجع الكود وأصلح المشكلة خطوة بخطوة",
            [{"role": "user", "content": "سؤال سابق"}],
            "Arabic",
        )
    )

    assert reply["translation"] == "إجابة دقيقة"
    payload = captured["payload"]
    assert payload["model"] == "openai/gpt-oss-120b"
    assert payload["reasoning_effort"] == "high"
    assert payload["max_completion_tokens"] == 1800
    assert [message["role"] for message in payload["messages"]] == [
        "system",
        "user",
        "user",
    ]
    assert payload["messages"][1:] == [
        {"role": "user", "content": "سؤال سابق"},
        {"role": "user", "content": "ساعدني أراجع الكود وأصلح المشكلة خطوة بخطوة"},
    ]
    assert "eloquent Modern Standard Arabic" in payload["messages"][0]["content"]
    assert "Modern Standard Arabic" in payload["messages"][0]["content"]
    response_format = payload["response_format"]
    assert response_format["type"] == "json_schema"
    assert response_format["json_schema"]["strict"] is True
    assert set(response_format["json_schema"]["schema"]["properties"]) == {
        "translation",
        "emotion",
    }
    assert payload["messages"][0]["content"].endswith(
        "Requested answer language: Arabic."
    )


def test_groq_request_fails_clearly_when_api_key_is_missing(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    monkeypatch.setattr(
        ollama_module,
        "settings",
        replace(settings, chat_provider="groq", groq_api_key=None),
    )

    with pytest.raises(HTTPException) as error:
        asyncio.run(ollama_module.groq_request({}))

    assert error.value.status_code == 503
    assert "GROQ_API_KEY" in error.value.detail


def test_groq_request_uses_groq_api_endpoint_and_key(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    captured: dict = {}

    class FakeResponse:
        def raise_for_status(self) -> None:
            pass

        def json(self) -> dict:
            return {"choices": []}

    class FakeClient:
        async def __aenter__(self):
            return self

        async def __aexit__(self, *_args) -> None:
            pass

        async def post(self, url, *, headers, json):
            captured.update(url=url, headers=headers, payload=json)
            return FakeResponse()

    monkeypatch.setattr(
        ollama_module,
        "settings",
        replace(settings, groq_api_key="test-key"),
    )
    monkeypatch.setattr(
        ollama_module.httpx,
        "AsyncClient",
        lambda **_kwargs: FakeClient(),
    )

    result = asyncio.run(ollama_module.groq_request({"messages": []}))

    assert result == {"choices": []}
    assert captured["url"] == "https://api.groq.com/openai/v1/chat/completions"
    assert captured["headers"] == {"Authorization": "Bearer test-key"}
    assert captured["payload"] == {"messages": []}


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Search the web for current news", True),
        ("Please search online for the latest release", True),
        ("Tell me a story about the ocean", False),
    ],
)
def test_explicit_web_search_detection(text: str, expected: bool) -> None:
    assert requests_web_search(text) is expected


@pytest.mark.parametrize(
    ("text", "expected"),
    [
        ("Translate hello into Arabic", "medium"),
        ("اشرح لي معنى هذه الكلمة", "medium"),
        ("Compare these approaches and explain the trade-off", "high"),
        ("ساعدني أراجع الكود وأصلح المشكلة خطوة بخطوة", "high"),
        (
            "Please explain how this system works and compare the reliability, "
            "performance, security, and maintenance trade-offs for the proposed "
            "architecture, then recommend a migration plan.",
            "high",
        ),
    ],
)
def test_reasoning_effort_matches_question_complexity(
    text: str, expected: str
) -> None:
    assert reasoning_effort(text) == expected


def test_upload_extension_and_size_validation() -> None:
    upload = UploadFile(filename="report.pdf", file=io.BytesIO(b"data"))
    assert asyncio.run(read_upload(upload, allowed_extensions={".pdf"}, max_bytes=4)) == (
        b"data", ".pdf"
    )
    oversized = UploadFile(filename="large.pdf", file=io.BytesIO(b"12345"))
    with pytest.raises(HTTPException) as error:
        asyncio.run(read_upload(oversized, allowed_extensions={".pdf"}, max_bytes=4))
    assert error.value.status_code == 413
    unsupported = UploadFile(filename="image.exe", file=io.BytesIO(b"data"))
    with pytest.raises(HTTPException) as error:
        asyncio.run(read_upload(unsupported, allowed_extensions={".pdf"}, max_bytes=4))
    assert error.value.status_code == 415


def test_guest_token_chat_auth_and_persistence(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    from dataclasses import replace
    from local_backend.app.routes import chat as chat_routes

    from local_backend.app import config as app_config

    monkeypatch.setattr(
        app_config,
        "settings",
        replace(
            settings,
            database_path=tmp_path / "test.sqlite3",
            data_dir=tmp_path / "data",
            resend_api_key=None,
            smtp_password=None,
        ),
    )
    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "test.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "data")
    )

    async def fake_generate(message, history, translation_language, search_context=""):
        return {
            "translation": f"reply: {message}",
            "emotion": "neutral",
        }

    monkeypatch.setattr(chat_routes, "generate_chat", fake_generate)
    with TestClient(main_module.app) as client:
        registered = client.post(
            "/auth/register",
            json={"email": "User@Example.com", "password": "secure-password", "display_name": "User"},
        )
        assert registered.status_code == 201
        assert registered.json()["user"]["email"] == "user@example.com"
        assert client.post(
            "/auth/login", json={"email": "user@example.com", "password": "secure-password"}
        ).status_code == 200
        assert client.post("/auth/password-reset", json={"email": "user@example.com"}).status_code == 503

        first = client.post("/auth/guest", json={"device_id": "flutter-device-123"})
        assert first.status_code == 200
        token_data = first.json()
        assert token_data["user"]["is_anonymous"] is True
        headers = {"Authorization": f"Bearer {token_data['access_token']}"}

        assert client.get("/auth/me", headers=headers).json()["user"]["id"] == token_data["user"]["id"]
        assert client.post("/chat", json={"message": "Hello"}).status_code == 401
        created = client.post("/chats", json={"title": "Test"}, headers=headers)
        chat_id = created.json()["chat"]["id"]
        response = client.post("/chat", json={"message": "Hello"}, headers=headers)
        assert response.json()["translation"] == "reply: Hello"
        assert client.get(f"/chats/{chat_id}/messages", headers=headers).json()["messages"] == []
        saved = client.post(
            f"/chats/{chat_id}/messages", json={"message": "Remember me"}, headers=headers
        )
        assert saved.status_code == 201
        messages = client.get(f"/chats/{chat_id}/messages", headers=headers).json()["messages"]
        assert [message["role"] for message in messages] == ["user", "assistant"]
        assert messages[0]["emotion"] is None
        assert messages[1]["emotion"] == "neutral"
        first_page = client.get(
            f"/chats/{chat_id}/messages?limit=1&offset=0", headers=headers
        ).json()["messages"]
        second_page = client.get(
            f"/chats/{chat_id}/messages?limit=1&offset=1", headers=headers
        ).json()["messages"]
        assert [page[0]["role"] for page in (first_page, second_page)] == ["user", "assistant"]

        again = client.post("/auth/guest", json={"device_id": "flutter-device-123"}).json()
        assert again["user"]["id"] == token_data["user"]["id"]
        other = client.post("/auth/guest", json={"device_id": "another-device"}).json()
        other_headers = {"Authorization": f"Bearer {other['access_token']}"}
        assert client.get(f"/chats/{chat_id}/messages", headers=other_headers).status_code == 404


def test_configured_cors_preflight(monkeypatch: pytest.MonkeyPatch, tmp_path) -> None:
    from dataclasses import replace

    from local_backend.app import database
    from local_backend.app import main as main_module

    monkeypatch.setattr(
        database, "settings", replace(settings, database_path=tmp_path / "cors.sqlite3")
    )
    monkeypatch.setattr(
        main_module, "settings", replace(settings, data_dir=tmp_path / "cors-data")
    )
    cors_app = main_module.create_app(
        replace(settings, cors_allow_origins=("http://localhost:3000",))
    )
    with TestClient(cors_app) as client:
        response = client.options(
            "/chat",
            headers={
                "Origin": "http://localhost:3000",
                "Access-Control-Request-Method": "POST",
                "Access-Control-Request-Headers": "authorization,content-type",
            },
        )
    assert response.status_code == 200
    assert response.headers["access-control-allow-origin"] == "http://localhost:3000"
    assert "POST" in response.headers["access-control-allow-methods"]
    allowed_headers = response.headers["access-control-allow-headers"].lower()
    assert "authorization" in allowed_headers
    assert "content-type" in allowed_headers


def test_hosted_app_disables_local_tool_routes() -> None:
    from dataclasses import replace

    hosted_app = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=False)
    )
    paths = set(hosted_app.openapi()["paths"])

    assert "/auth/register" in paths
    assert "/chat" in paths
    assert "/images/transform" not in paths
    assert "/video/trim" not in paths
    assert "/pdf/upload" not in paths
    assert "/audio/transcribe" not in paths


def test_hosted_file_routes_and_shared_video_router_are_registered_once() -> None:
    from dataclasses import replace

    hosted_app = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=True)
    )
    paths = set(hosted_app.openapi()["paths"])

    assert "/images/transform" in paths
    assert "/documents/read" in paths
    assert "/documents/ask" in paths
    assert "/documents/edit" in paths
    assert "/audio/transcribe" in paths
    assert "/tutor/lesson" in paths
    assert "/songs/recognize" in paths


def test_combined_local_and_file_routes_register_video_once(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    from fastapi import FastAPI
    from local_backend.app.routes import video

    included_video_routers = []
    include_router = FastAPI.include_router

    def record_video_router(self, router, *args, **kwargs):
        if router is video.router:
            included_video_routers.append(router)
        return include_router(self, router, *args, **kwargs)

    monkeypatch.setattr(FastAPI, "include_router", record_video_router)
    combined_app = main_module.create_app(
        replace(settings, enable_local_tools=True, enable_file_tools=True)
    )

    assert included_video_routers == [video.router]
    assert "/documents/edit" in combined_app.openapi()["paths"]


def test_image_transform_route_returns_processed_image(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    from PIL import Image
    from local_backend.app.routes import images

    image_data = io.BytesIO()
    Image.new("RGB", (4, 4), color="red").save(image_data, format="PNG")
    app = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=True)
    )
    app.dependency_overrides[images.current_user] = lambda: {"uid": "test-user"}

    response = TestClient(app).post(
        "/images/transform",
        data={
            "operation": "resize",
            "width": "2",
            "height": "3",
            "output_format": "PNG",
        },
        files={"file": ("sample.png", image_data.getvalue(), "image/png")},
    )

    assert response.status_code == 200
    output = Image.open(io.BytesIO(response.content))
    assert output.size == (2, 3)


def test_document_routes_read_and_edit_text(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    from local_backend.app.routes import documents

    async def fake_generate_document_text(
        instruction: str, text: str, *, editing: bool
    ) -> str:
        assert instruction == "shorten"
        assert text == "original text"
        assert editing is True
        return "shortened text"

    monkeypatch.setattr(
        documents, "generate_document_text", fake_generate_document_text
    )
    app = main_module.create_app(
        replace(settings, enable_local_tools=False, enable_file_tools=True)
    )
    app.dependency_overrides[documents.current_user] = lambda: {
        "uid": "test-user"
    }
    client = TestClient(app)
    upload = {"file": ("notes.txt", b"original text", "text/plain")}

    read_response = client.post("/documents/read", files=upload)
    edit_response = client.post(
        "/documents/edit",
        files=upload,
        data={"instruction": "shorten"},
    )

    assert read_response.status_code == 200
    assert read_response.json()["text"] == "original text"
    assert edit_response.status_code == 200
    assert edit_response.content == b"shortened text"
    assert 'filename="notes_edited.txt"' in edit_response.headers[
        "content-disposition"
    ]


def test_local_tool_routes_remain_enabled_when_configured() -> None:
    from dataclasses import replace

    local_app = main_module.create_app(replace(settings, enable_local_tools=True))
    paths = set(local_app.openapi()["paths"])

    assert "/images/transform" in paths
    assert "/video/trim" in paths
    assert "/pdf/upload" in paths
    assert "/audio/transcribe" in paths


def test_postgres_connections_translate_placeholders_and_commit(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    captured: dict = {}

    class FakeConnection:
        def execute(self, query, parameters):
            captured["query"] = query
            captured["parameters"] = parameters

        def commit(self):
            captured["committed"] = True

        def rollback(self):
            captured["rolled_back"] = True

        def close(self):
            captured["closed"] = True

    fake_connection = FakeConnection()

    def fake_connect(database_url, *, connect_timeout, row_factory):
        captured.update(
            database_url=database_url,
            connect_timeout=connect_timeout,
            row_factory=row_factory,
        )
        return fake_connection

    monkeypatch.setattr(
        database,
        "settings",
        replace(settings, database_url="postgresql://db.example/test"),
    )
    monkeypatch.setattr(database.psycopg, "connect", fake_connect)

    with database.connect() as connection:
        connection.execute("SELECT id FROM users WHERE id = ?", ("user-id",))

    assert captured["query"] == "SELECT id FROM users WHERE id = %s"
    assert captured["parameters"] == ("user-id",)
    assert captured["connect_timeout"] == 10
    assert captured["row_factory"] is database.dict_row
    assert captured["committed"] is True
    assert captured["closed"] is True


def test_postgres_initialization_adds_missing_message_field(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    statements: list[str] = []
    captured: dict = {}

    class FakeConnection:
        def execute(self, query, _parameters):
            statements.append(query)

        def commit(self):
            captured["committed"] = True

        def close(self):
            captured["closed"] = True

    fake_connection = FakeConnection()
    monkeypatch.setattr(
        database,
        "settings",
        replace(settings, database_url="postgresql://db.example/test"),
    )
    monkeypatch.setattr(
        database.psycopg,
        "connect",
        lambda *_args, **_kwargs: fake_connection,
    )

    database.initialize_database()

    assert any("CREATE TABLE IF NOT EXISTS users" in sql for sql in statements)
    assert any(
        "ALTER TABLE messages ADD COLUMN IF NOT EXISTS emotion TEXT" in sql
        for sql in statements
    )
    assert all("PRAGMA" not in sql for sql in statements)
    assert captured == {"committed": True, "closed": True}


def test_hosted_database_fails_clearly_without_postgres(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from dataclasses import replace

    monkeypatch.setattr(
        database,
        "settings",
        replace(settings, database_url=None, enable_local_tools=False),
    )

    with pytest.raises(RuntimeError, match="DATABASE_URL is required"):
        database.connect()


def test_hosted_configuration_requires_a_postgres_url(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from local_backend.app.config import Settings

    monkeypatch.setenv("TOBI_ENABLE_LOCAL_TOOLS", "false")
    monkeypatch.delenv("DATABASE_URL", raising=False)

    with pytest.raises(ValueError, match="DATABASE_URL is required"):
        Settings.from_env()


def test_hosted_configuration_rejects_unreplaced_supabase_password_placeholder(
    monkeypatch: pytest.MonkeyPatch,
) -> None:
    from local_backend.app.config import Settings

    monkeypatch.setenv("TOBI_ENABLE_LOCAL_TOOLS", "false")
    monkeypatch.setenv(
        "DATABASE_URL",
        "postgresql://postgres:"
        + "[YOUR-PASSWORD]"
        + "@aws-1.example.pooler.supabase.com:5432/postgres",
    )

    with pytest.raises(ValueError, match="Replace \\[YOUR-PASSWORD\\]"):
        Settings.from_env()


def test_database_adds_assistant_fields_to_existing_messages_table(tmp_path) -> None:
    import sqlite3

    legacy_database = tmp_path / "legacy.sqlite3"
    connection = sqlite3.connect(legacy_database)
    connection.executescript(
        """
        CREATE TABLE users (
            id TEXT PRIMARY KEY, email TEXT UNIQUE, password_hash TEXT,
            display_name TEXT NOT NULL DEFAULT '', is_anonymous INTEGER NOT NULL DEFAULT 0,
            device_id TEXT UNIQUE, created_at TEXT NOT NULL
        );
        CREATE TABLE auth_tokens (
            token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
            expires_at INTEGER NOT NULL
        );
        CREATE TABLE chats (
            id TEXT PRIMARY KEY, user_id TEXT NOT NULL REFERENCES users(id),
            title TEXT NOT NULL, created_at TEXT NOT NULL, updated_at TEXT NOT NULL
        );
        CREATE TABLE messages (
            id TEXT PRIMARY KEY, chat_id TEXT NOT NULL REFERENCES chats(id),
            user_id TEXT NOT NULL REFERENCES users(id),
            role TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
            content TEXT NOT NULL, created_at TEXT NOT NULL
        );
        """
    )
    connection.close()

    database.initialize_database(legacy_database)

    connection = sqlite3.connect(legacy_database)
    columns = {row[1] for row in connection.execute("PRAGMA table_info(messages)")}
    connection.close()
    assert columns == {"id", "chat_id", "user_id", "role", "content", "created_at", "emotion"}


def test_msa_fluency_polisher_and_code_preservation() -> None:
    from local_backend.app.arabic_fluency import (
        needs_msa_rewrite,
        polish_msa_reply,
    )

    sample = (
        "حبابك يا زول، لو عايز مساعدة هسه.\n"
        "```python\n"
        "status = 'هسه شنو داير كدا'\n"
        "```\n"
        "دي كويس شديد وطوالي بنبدأ."
    )
    polished = polish_msa_reply(sample, "Arabic")
    assert "مرحباً بك" in polished
    assert "إذا أردت" in polished
    assert "الآن" in polished
    assert "ممتاز جداً" in polished
    assert "مباشرة" in polished
    assert "status = 'هسه شنو داير كدا'" in polished
    assert needs_msa_rewrite("مرحباً يا زول، كيفنك هسه؟") is True
    assert (
        needs_msa_rewrite("مرحباً بك، يسعدني أن أساعدك في ترتيب خطوات مشروعك بكل وضوح.")
        is False
    )
    assert polish_msa_reply("Good morning", "English") == "Good morning"


def test_real_email_validation_and_user_profile_updates(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    from dataclasses import replace
    from PIL import Image
    from local_backend.app.routes import chat as chat_routes

    patched_cfg = replace(
        settings,
        database_path=tmp_path / "profile.sqlite3",
        data_dir=tmp_path / "profile-data",
    )
    monkeypatch.setattr(database, "settings", patched_cfg)
    monkeypatch.setattr(main_module, "settings", patched_cfg)
    monkeypatch.setattr(chat_routes, "settings", patched_cfg)

    with TestClient(main_module.app) as client:
        bad_reg = client.post(
            "/auth/register",
            json={"email": "invalid@.com", "password": "strong-password-1"},
        )
        assert bad_reg.status_code == 422

        reg = client.post(
            "/auth/register",
            json={
                "email": "Student.Ahmed@University.EDU",
                "password": "strong-password-1",
                "display_name": "أحمد محمد",
            },
        )
        assert reg.status_code == 201
        reg_data = reg.json()
        assert reg_data["user"]["email"] == "student.ahmed@university.edu"
        assert reg_data["user"]["display_name"] == "أحمد محمد"
        assert reg_data["user"]["avatar_data"] == ""
        headers = {"Authorization": f"Bearer {reg_data['access_token']}"}

        # Update username via PATCH /auth/profile
        patched = client.patch(
            "/auth/profile",
            json={"display_name": "أحمد المهندس"},
            headers=headers,
        )
        assert patched.status_code == 200
        assert patched.json()["user"]["display_name"] == "أحمد المهندس"
        assert patched.json()["user"]["email"] == "student.ahmed@university.edu"

        # Upload custom profile picture
        buf = io.BytesIO()
        Image.new("RGB", (400, 300), color=(30, 120, 220)).save(buf, format="PNG")
        avatar_res = client.post(
            "/auth/profile/avatar",
            files={"file": ("avatar.png", buf.getvalue(), "image/png")},
            headers=headers,
        )
        assert avatar_res.status_code == 200
        avatar_uri = avatar_res.json()["user"]["avatar_data"]
        assert avatar_uri.startswith("data:image/jpeg;base64,")

        # Verify persisted across /auth/login & /auth/me
        logged = client.post(
            "/auth/login",
            json={"email": "student.ahmed@university.edu", "password": "strong-password-1"},
        )
        assert logged.status_code == 200
        logged_user = logged.json()["user"]
        assert logged_user["display_name"] == "أحمد المهندس"
        assert logged_user["avatar_data"] == avatar_uri
        assert logged_user["email"] == "student.ahmed@university.edu"

        # Clear avatar
        cleared = client.patch(
            "/auth/profile",
            json={"clear_avatar": True},
            headers=headers,
        )
        assert cleared.status_code == 200
        assert cleared.json()["user"]["avatar_data"] == ""

        # Submit and list user feedback (with 5-star and 4-star ratings + community feed)
        fb_res = client.post(
            "/feedback",
            json={
                "comment": "التطبيق رائع وسريع بالعربية الفصحى!",
                "rating": 5,
                "category": "rating",
            },
            headers=headers,
        )
        assert fb_res.status_code == 201
        fb_payload = fb_res.json()
        assert fb_payload["feedback"]["comment"] == "التطبيق رائع وسريع بالعربية الفصحى!"
        assert fb_payload["feedback"]["rating"] == 5
        assert fb_payload["feedback"]["category"] == "rating"
        assert fb_payload["delivery"]["email_recipient"] == "2499tobi@gmail.com"
        assert fb_payload["delivery"]["whatsapp_number"] == "249909520542"
        assert fb_payload["delivery"]["logo_attached"] is True
        assert fb_payload["delivery"]["card_attached"] is True
        assert len(fb_payload["delivery"]["card_image_b64"]) > 200
        assert fb_payload["delivery"]["whatsapp_url"].startswith(
            "https://wa.me/249909520542?text="
        )
        assert fb_payload["delivery"]["mailto_url"].startswith(
            "mailto:2499tobi@gmail.com?"
        )

        # Signed card image + OpenGraph share preview routes
        import base64 as _b64
        from PIL import Image as _PilImage
        decoded_card = _b64.b64decode(fb_payload["delivery"]["card_image_b64"])
        with _PilImage.open(io.BytesIO(decoded_card)) as rendered_im:
            assert rendered_im.width == 900
            assert rendered_im.height >= 400

        fb_id = fb_payload["feedback"]["id"]
        from local_backend.app.feedback_card import sign_card_token
        sig = sign_card_token(tmp_path / "profile-data", fb_id)
        card_res = client.get(f"/feedback/card/{fb_id}.png?sig={sig}")
        assert card_res.status_code == 200
        assert card_res.headers["content-type"].startswith("image/png")
        assert client.get(f"/feedback/card/{fb_id}.png?sig=invalid-sig").status_code == 403
        og_res = client.get(f"/feedback/share/{fb_id}?sig={sig}")
        assert og_res.status_code == 200
        assert "og:image" in og_res.text

        # 4-star feedback + brand logo / share endpoints + private user history
        fb_four = client.post(
            "/feedback",
            json={
                "comment": "تقييم 4 نجمات وتجربة مميزة",
                "rating": 4,
            },
            headers=headers,
        )
        assert fb_four.status_code == 201
        assert fb_four.json()["feedback"]["rating"] == 4

        logo_res = client.get("/brand/logo")
        assert logo_res.status_code == 200
        assert logo_res.headers["content-type"].startswith("image/png")

        share_res = client.get("/brand/share")
        assert share_res.status_code == 200
        assert "og:image" in share_res.text

        listed = client.get("/feedback", headers=headers)
        assert listed.status_code == 200
        assert len(listed.json()["feedback"]) == 2
        assert client.get("/feedback/community").status_code == 404


def test_feedback_notifier_dispatches_smtp_and_whatsapp_when_configured(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    import asyncio
    import base64
    from dataclasses import replace
    from local_backend.app import feedback_notifier

    smtp_calls: list[dict[str, object]] = []
    http_calls: list[tuple[str, dict[str, object]]] = []

    def fake_smtp(**kwargs: object) -> None:
        smtp_calls.append(kwargs)

    class FakeResponse:
        status_code = 200

    class FakeAsyncClient:
        def __init__(self, *args: object, **kwargs: object) -> None:
            pass

        async def __aenter__(self) -> FakeAsyncClient:
            return self

        async def __aexit__(self, *args: object) -> bool:
            return False

        async def get(self, url: str, params: dict[str, object] | None = None):
            http_calls.append((url, params or {}))
            return FakeResponse()

    monkeypatch.setattr(feedback_notifier, "_send_smtp_email_sync", fake_smtp)
    monkeypatch.setattr(feedback_notifier.httpx, "AsyncClient", FakeAsyncClient)

    configured = replace(
        settings,
        database_path=tmp_path / "notify.sqlite3",
        feedback_notify_email="2499tobi@gmail.com",
        feedback_whatsapp_number="249909520542",
        smtp_username="2499tobi@gmail.com",
        smtp_password="app-password-demo",
        smtp_from_email="2499tobi@gmail.com",
        callmebot_whatsapp_apikey="cb-key-demo",
        resend_api_key=None,
        feedback_whatsapp_webhook_url=None,
    )

    sample_card_b64 = base64.b64encode(b"\x89PNG\r\n\x1a\ncard-bytes").decode("ascii")
    report = asyncio.run(
        feedback_notifier.deliver_feedback_notifications(
            config=configured,
            comment="رسالة اختبار للإيميل والواتساب",
            user={"id": "u-1", "email": "user@example.com", "display_name": "سارة"},
            created_at="2026-12-25T16:00:00+00:00",
            feedback_id="fb-99",
            rating=5,
            category="rating",
            card_image_b64=sample_card_b64,
        )
    )

    assert report["email_sent"] is True
    assert report["whatsapp_sent"] is True
    assert report["channels_sent"] == ["email", "whatsapp"]
    assert report["logo_attached"] is True
    assert report["card_attached"] is True
    assert len(smtp_calls) == 1
    assert smtp_calls[0]["recipient_email"] == "2499tobi@gmail.com"
    assert smtp_calls[0]["logo_bytes"] is not None
    assert smtp_calls[0]["card_bytes"] is not None
    assert "cid:tobi-logo" in str(smtp_calls[0]["html_body"])
    assert "cid:tobi-card" in str(smtp_calls[0]["html_body"])
    assert "★★★★★" in str(smtp_calls[0]["body_text"])
    assert "السلام عليكم ورحمة الله وبركاته" in str(smtp_calls[0]["body_text"])
    assert "رسالة اختبار للإيميل والواتساب" in str(smtp_calls[0]["body_text"])
    assert len(http_calls) == 1
    assert http_calls[0][0] == "https://api.callmebot.com/whatsapp.php"
    assert http_calls[0][1]["phone"] == "249909520542"
    assert http_calls[0][1]["apikey"] == "cb-key-demo"

    complaint_text = feedback_notifier.format_feedback_message(
        comment="توجد مشكلة بطء في الرد الصوتي",
        sender_label="خالد",
        created_at="2026-12-25T16:05:00+00:00",
        feedback_id="fb-100",
        rating=2,
        kind="complaint",
    )
    assert "شكوى رسمية" in complaint_text
    assert "★★☆☆☆" in complaint_text

    from PIL import Image as _PilImage
    from local_backend.app.feedback_card import render_official_feedback_card_png

    short_png = render_official_feedback_card_png(
        comment="ممتاز جداً",
        sender_label="أحمد",
        created_at="2026-12-25T16:00:00+00:00",
        feedback_id="fb-short",
        rating=5,
        kind="rating",
    )
    long_comment = "\n".join(
        [
            "السلام عليكم أود تقديم شكوى مفصلة حول بطء الاستجابة في بعض الأوقات مع تفاصيل طويلة جداً تمتد عبر عدة أسطر متتالية للتأكد من توسع الصورة.",
            "سطر ثانٍ طويل يشرح التجربة بالتفصيل مع نص متواصل بدون مسافات: " + ("توبي" * 28),
            "سطر ثالث مع ملاحظات إضافية شاملة.",
        ]
    )
    long_png = render_official_feedback_card_png(
        comment=long_comment,
        sender_label="أحمد (very.long.email.address@university.example.com)",
        created_at="2026-12-25T16:00:00+00:00",
        feedback_id="fb-long",
        rating=4,
        kind="complaint",
    )
    with _PilImage.open(io.BytesIO(short_png)) as s_im, _PilImage.open(io.BytesIO(long_png)) as l_im:
        assert s_im.width == 900
        assert l_im.width == 900
        assert l_im.height > s_im.height + 160


def test_otp_reset_sessions_streaming_chat_crud_and_pdf_export(
    monkeypatch: pytest.MonkeyPatch, tmp_path
) -> None:
    import re as _re
    from dataclasses import replace
    from local_backend.app import auth as auth_module
    from local_backend.app import config as app_config
    from local_backend.app.routes import chat as chat_routes

    test_cfg = replace(
        settings,
        database_path=tmp_path / "full.sqlite3",
        data_dir=tmp_path / "data",
        resend_api_key="re_test_123",
    )
    monkeypatch.setattr(app_config, "settings", test_cfg)
    monkeypatch.setattr(database, "settings", test_cfg)
    monkeypatch.setattr(main_module, "settings", test_cfg)
    monkeypatch.setattr(chat_routes, "settings", test_cfg)

    sent_emails: list[dict[str, str]] = []

    async def fake_send_email(
        config, *, recipient: str, subject: str, text_body: str, html_body: str
    ) -> tuple[bool, str | None]:
        del config, html_body
        sent_emails.append(
            {"recipient": recipient, "subject": subject, "text": text_body}
        )
        return True, "resend"

    monkeypatch.setattr(auth_module, "send_transactional_email", fake_send_email)

    async def fake_stream_chat(
        message,
        history,
        translation_language,
        search_context="",
        *,
        persona_instructions=None,
        mode="fast",
    ):
        del history, translation_language, search_context, persona_instructions, mode
        for chunk in ["أهلاً ", f"بك في {message}"]:
            yield chunk

    monkeypatch.setattr(chat_routes, "stream_chat", fake_stream_chat)

    with TestClient(main_module.app) as client:
        caps = client.get("/auth/capabilities")
        assert caps.status_code == 200
        assert caps.json()["otp_email_enabled"] is True

        # 1) Registration OTP flow
        otp_req = client.post(
            "/auth/send-otp",
            json={"email": "student@example.com", "purpose": "register"},
        )
        assert otp_req.status_code == 200
        assert otp_req.json()["sent"] is True
        code_match = _re.search(r"(\d{6})", sent_emails[-1]["text"])
        assert code_match is not None
        reg_code = code_match.group(1)

        bad_reg = client.post(
            "/auth/register",
            json={
                "email": "student@example.com",
                "password": "password123",
                "display_name": "طالب",
                "otp_code": "000000" if reg_code != "000000" else "111111",
            },
        )
        assert bad_reg.status_code == 400

        reg_ok = client.post(
            "/auth/register",
            json={
                "email": "student@example.com",
                "password": "password123",
                "display_name": "طالب",
                "otp_code": reg_code,
            },
            headers={"User-Agent": "TobiPhone/1.0"},
        )
        assert reg_ok.status_code == 201
        token_1 = reg_ok.json()["access_token"]

        # Second device sign-in -> 2 active sessions
        login_2 = client.post(
            "/auth/login",
            json={"email": "student@example.com", "password": "password123"},
            headers={"User-Agent": "ChromeWeb/2.0"},
        )
        assert login_2.status_code == 200
        token_2 = login_2.json()["access_token"]
        hdr2 = {"Authorization": f"Bearer {token_2}"}

        sessions_resp = client.get("/auth/sessions", headers=hdr2)
        assert sessions_resp.status_code == 200
        sessions = sessions_resp.json()["sessions"]
        assert len(sessions) == 2
        assert sum(1 for s in sessions if s["is_current"]) == 1

        # Change password & revoke other sessions
        ch_pw = client.post(
            "/auth/change-password",
            json={
                "current_password": "password123",
                "new_password": "newpass-9876",
                "revoke_other_sessions": True,
            },
            headers=hdr2,
        )
        assert ch_pw.status_code == 200
        assert ch_pw.json()["revoked_other_sessions"] == 1
        assert (
            client.get(
                "/auth/me", headers={"Authorization": f"Bearer {token_1}"}
            ).status_code
            == 401
        )

        # Password reset OTP + confirm
        reset_req = client.post(
            "/auth/password-reset", json={"email": "student@example.com"}
        )
        assert reset_req.status_code == 200
        reset_code = _re.search(r"(\d{6})", sent_emails[-1]["text"]).group(1)
        reset_ok = client.post(
            "/auth/password-reset/confirm",
            json={
                "email": "student@example.com",
                "code": reset_code,
                "new_password": "resetpass-5555",
            },
        )
        assert reset_ok.status_code == 200
        fresh_tok = reset_ok.json()["access_token"]
        hdr = {"Authorization": f"Bearer {fresh_tok}"}

        # 2) Chat CRUD + Search + Pin + Streaming SSE
        c1 = client.post("/chats", json={"title": "درس الرياضيات"}, headers=hdr).json()["chat"]
        c2 = client.post("/chats", json={"title": "مشروع بايثون"}, headers=hdr).json()["chat"]

        sse_resp = client.post(
            f"/chats/{c1['id']}/messages/stream",
            json={"message": "المعادلات"},
            headers=hdr,
        )
        assert sse_resp.status_code == 200
        assert "event: delta" in sse_resp.text
        assert "event: done" in sse_resp.text
        assert "أهلاً بك في المعادلات" in sse_resp.text

        # Pin c2 to appear first & rename c1
        patched = client.patch(
            f"/chats/{c2['id']}",
            json={"pinned": True, "title": "بايثون المتقدم"},
            headers=hdr,
        )
        assert patched.status_code == 200
        assert patched.json()["chat"]["pinned"] is True
        assert patched.json()["chat"]["title"] == "بايثون المتقدم"

        listed = client.get("/chats", headers=hdr).json()["chats"]
        assert [c["id"] for c in listed] == [c2["id"], c1["id"]]

        searched = client.get("/chats", params={"q": "المعادلات"}, headers=hdr).json()["chats"]
        assert [c["id"] for c in searched] == [c1["id"]]

        deleted = client.delete(f"/chats/{c2['id']}", headers=hdr)
        assert deleted.status_code == 200
        assert deleted.json()["deleted"] is True

        # 3) PDF Export
        pdf_res = client.post(
            "/export/pdf",
            json={
                "title": "شرح المعادلة الخطية",
                "subtitle": "مادة الرياضيات",
                "filename": "math_lesson",
                "sections": [
                    {
                        "heading": "الخطوة 1",
                        "expression": "2x + 6 = 14",
                        "body": "نطرح 6 من الطرفين فنحصل على 2x = 8 ثم x = 4.",
                    }
                ],
            },
            headers=hdr,
        )
        assert pdf_res.status_code == 200
        assert pdf_res.headers["content-type"] == "application/pdf"
        assert pdf_res.content[:4] == b"%PDF"


