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
    assert "fluent, clear Arabic" in system_prompt
    assert "explain conclusions briefly when helpful" in system_prompt
    assert "do not repeat or translate the question unless asked" in system_prompt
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
    assert "fluent, clear Arabic" in payload["messages"][0]["content"]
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
        assert client.post("/auth/password-reset", json={"email": "user@example.com"}).status_code == 501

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
