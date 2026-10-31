from __future__ import annotations

import sqlite3
from pathlib import Path
from typing import Any

import psycopg
from psycopg.rows import dict_row

from .config import settings


class DatabaseConnection:
    def __init__(self, connection: Any, *, is_postgres: bool) -> None:
        self._connection = connection
        self._is_postgres = is_postgres

    def execute(
        self, query: str, parameters: tuple[Any, ...] = ()
    ) -> Any:
        if self._is_postgres:
            query = query.replace("?", "%s")
        return self._connection.execute(query, parameters)

    def commit(self) -> None:
        self._connection.commit()

    def close(self) -> None:
        self._connection.close()

    def __enter__(self) -> DatabaseConnection:
        return self

    def __exit__(
        self, exc_type: Any, _exc_value: Any, _traceback: Any
    ) -> bool:
        try:
            if exc_type is None:
                self.commit()
            else:
                self._connection.rollback()
        finally:
            self.close()
        return False


def _connect_sqlite(path: Path) -> DatabaseConnection:
    path.parent.mkdir(parents=True, exist_ok=True)
    connection = sqlite3.connect(path, timeout=10)
    connection.row_factory = sqlite3.Row
    connection.execute("PRAGMA foreign_keys = ON")
    return DatabaseConnection(connection, is_postgres=False)


def connect() -> DatabaseConnection:
    if settings.database_url:
        connection = psycopg.connect(
            settings.database_url,
            connect_timeout=10,
            row_factory=dict_row,
        )
        return DatabaseConnection(connection, is_postgres=True)
    if not settings.enable_local_tools:
        raise RuntimeError(
            "DATABASE_URL is required when local tools are disabled"
        )
    return _connect_sqlite(settings.database_path)


def initialize_database(path: Path | None = None) -> None:
    connection = _connect_sqlite(path) if path is not None else connect()
    schema = (
        """
            CREATE TABLE IF NOT EXISTS users (
                id TEXT PRIMARY KEY,
                email TEXT UNIQUE,
                password_hash TEXT,
                display_name TEXT NOT NULL DEFAULT '',
                is_anonymous INTEGER NOT NULL DEFAULT 0,
                device_id TEXT UNIQUE,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS auth_tokens (
                token_hash TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                expires_at INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS auth_tokens_user_id ON auth_tokens(user_id);
            CREATE TABLE IF NOT EXISTS chats (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS chats_user_updated
                ON chats(user_id, updated_at DESC);
            CREATE TABLE IF NOT EXISTS messages (
                id TEXT PRIMARY KEY,
                chat_id TEXT NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                role TEXT NOT NULL CHECK (role IN ('user', 'assistant')),
                content TEXT NOT NULL,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS messages_chat_created
                ON messages(chat_id, created_at);
            """
    )
    try:
        for statement in schema.split(";"):
            if statement.strip():
                connection.execute(statement)
        if settings.database_url and path is None:
            connection.execute(
                "ALTER TABLE messages ADD COLUMN IF NOT EXISTS emotion TEXT"
            )
        else:
            message_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(messages)")
            }
            if "emotion" not in message_columns:
                connection.execute("ALTER TABLE messages ADD COLUMN emotion TEXT")
        connection.commit()
    finally:
        connection.close()


def row_to_dict(row: sqlite3.Row | None) -> dict[str, Any] | None:
    return dict(row) if row is not None else None
