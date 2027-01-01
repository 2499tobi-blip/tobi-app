from __future__ import annotations

import sqlite3
import threading
from pathlib import Path
from typing import Any

import psycopg
from psycopg.rows import dict_row

from .config import settings

_ORIGINAL_PSYCOPG_CONNECT = psycopg.connect
_PG_POOL_LOCK = threading.Lock()
_PG_POOLS: dict[str, list[Any]] = {}
_PG_POOL_MAX_IDLE = 6


def _checkout_postgres(dsn: str) -> Any:
    with _PG_POOL_LOCK:
        bucket = _PG_POOLS.get(dsn)
        while bucket:
            candidate = bucket.pop()
            if not getattr(candidate, "closed", True) and not getattr(
                candidate, "broken", False
            ):
                return candidate
            try:
                candidate.close()
            except Exception:
                pass
    return _ORIGINAL_PSYCOPG_CONNECT(dsn, connect_timeout=10, row_factory=dict_row)


def _checkin_postgres(dsn: str, conn: Any) -> None:
    if getattr(conn, "closed", True) or getattr(conn, "broken", False):
        try:
            conn.close()
        except Exception:
            pass
        return
    try:
        conn.rollback()
    except Exception:
        try:
            conn.close()
        except Exception:
            pass
        return
    with _PG_POOL_LOCK:
        bucket = _PG_POOLS.setdefault(dsn, [])
        if len(bucket) < _PG_POOL_MAX_IDLE:
            bucket.append(conn)
            return
    try:
        conn.close()
    except Exception:
        pass


class DatabaseConnection:
    def __init__(
        self,
        connection: Any,
        *,
        is_postgres: bool,
        pool_dsn: str | None = None,
    ) -> None:
        self._connection = connection
        self._is_postgres = is_postgres
        self._pool_dsn = pool_dsn

    def execute(
        self, query: str, parameters: tuple[Any, ...] = ()
    ) -> Any:
        if self._is_postgres:
            query = query.replace("?", "%s")
        return self._connection.execute(query, parameters)

    def commit(self) -> None:
        self._connection.commit()

    def close(self) -> None:
        if self._pool_dsn is not None:
            _checkin_postgres(self._pool_dsn, self._connection)
            return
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
        if psycopg.connect is _ORIGINAL_PSYCOPG_CONNECT:
            dsn = settings.database_url
            return DatabaseConnection(
                _checkout_postgres(dsn),
                is_postgres=True,
                pool_dsn=dsn,
            )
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
                avatar_data TEXT NOT NULL DEFAULT '',
                email_verified INTEGER NOT NULL DEFAULT 1,
                is_anonymous INTEGER NOT NULL DEFAULT 0,
                is_disabled INTEGER NOT NULL DEFAULT 0,
                last_seen_at TEXT NOT NULL DEFAULT '',
                device_id TEXT UNIQUE,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS auth_tokens (
                token_hash TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                user_agent TEXT NOT NULL DEFAULT '',
                created_at INTEGER NOT NULL DEFAULT 0,
                expires_at INTEGER NOT NULL
            );
            CREATE INDEX IF NOT EXISTS auth_tokens_user_id ON auth_tokens(user_id);
            CREATE TABLE IF NOT EXISTS chats (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                pinned INTEGER NOT NULL DEFAULT 0,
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
            CREATE TABLE IF NOT EXISTS user_feedback (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                comment TEXT NOT NULL,
                rating INTEGER,
                category TEXT NOT NULL DEFAULT 'feedback',
                status TEXT NOT NULL DEFAULT 'new',
                admin_note TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS user_feedback_created
                ON user_feedback(user_id, created_at DESC);
            CREATE TABLE IF NOT EXISTS app_events (
                id TEXT PRIMARY KEY,
                level TEXT NOT NULL DEFAULT 'error',
                source TEXT NOT NULL DEFAULT 'backend',
                route TEXT NOT NULL DEFAULT '',
                message TEXT NOT NULL,
                details TEXT NOT NULL DEFAULT '',
                user_id TEXT,
                status TEXT NOT NULL DEFAULT 'open',
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS app_events_created
                ON app_events(created_at DESC);
            CREATE TABLE IF NOT EXISTS admin_sessions (
                token_hash TEXT PRIMARY KEY,
                admin_label TEXT NOT NULL DEFAULT 'Admin',
                user_agent TEXT NOT NULL DEFAULT '',
                created_at INTEGER NOT NULL DEFAULT 0,
                expires_at INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS email_verifications (
                id TEXT PRIMARY KEY,
                email TEXT NOT NULL,
                purpose TEXT NOT NULL,
                code_hash TEXT NOT NULL,
                expires_at INTEGER NOT NULL,
                attempts INTEGER NOT NULL DEFAULT 0,
                used INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS email_verifications_lookup
                ON email_verifications(email, purpose, created_at DESC);
            CREATE TABLE IF NOT EXISTS user_memories (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                content TEXT NOT NULL,
                category TEXT NOT NULL DEFAULT 'general',
                pinned INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL,
                updated_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS user_memories_user
                ON user_memories(user_id, pinned DESC, updated_at DESC);
            CREATE TABLE IF NOT EXISTS study_stats (
                user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
                xp INTEGER NOT NULL DEFAULT 0,
                streak_days INTEGER NOT NULL DEFAULT 0,
                longest_streak INTEGER NOT NULL DEFAULT 0,
                last_study_date TEXT NOT NULL DEFAULT '',
                cards_reviewed INTEGER NOT NULL DEFAULT 0,
                quizzes_taken INTEGER NOT NULL DEFAULT 0,
                updated_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS mistake_vault (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                subject TEXT NOT NULL DEFAULT 'general',
                skill_tag TEXT NOT NULL DEFAULT '',
                question_text TEXT NOT NULL,
                options_json TEXT NOT NULL DEFAULT '[]',
                correct_index INTEGER NOT NULL DEFAULT 0,
                selected_index INTEGER NOT NULL DEFAULT -1,
                explanation_text TEXT NOT NULL DEFAULT '',
                times_missed INTEGER NOT NULL DEFAULT 1,
                resolved INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS mistake_vault_user
                ON mistake_vault(user_id, resolved ASC, created_at DESC);
            CREATE TABLE IF NOT EXISTS shared_chats (
                id TEXT PRIMARY KEY,
                token TEXT UNIQUE NOT NULL,
                chat_id TEXT NOT NULL,
                user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
                title TEXT NOT NULL,
                messages_json TEXT NOT NULL DEFAULT '[]',
                allow_continue INTEGER NOT NULL DEFAULT 1,
                owner_name TEXT NOT NULL DEFAULT '',
                updated_at TEXT NOT NULL DEFAULT '',
                is_active INTEGER NOT NULL DEFAULT 1,
                view_count INTEGER NOT NULL DEFAULT 0,
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS shared_chats_token
                ON shared_chats(token);
            CREATE TABLE IF NOT EXISTS announcements (
                id TEXT PRIMARY KEY,
                title_ar TEXT NOT NULL,
                title_en TEXT NOT NULL DEFAULT '',
                body_ar TEXT NOT NULL DEFAULT '',
                body_en TEXT NOT NULL DEFAULT '',
                level TEXT NOT NULL DEFAULT 'info',
                is_active INTEGER NOT NULL DEFAULT 1,
                created_at TEXT NOT NULL
            );
            CREATE TABLE IF NOT EXISTS usage_daily (
                id TEXT PRIMARY KEY,
                user_id TEXT NOT NULL,
                day TEXT NOT NULL,
                requests INTEGER NOT NULL DEFAULT 0,
                tokens_est INTEGER NOT NULL DEFAULT 0,
                uploads_bytes INTEGER NOT NULL DEFAULT 0,
                UNIQUE(user_id, day)
            );
            CREATE INDEX IF NOT EXISTS usage_daily_day
                ON usage_daily(day DESC);
            CREATE TABLE IF NOT EXISTS admin_audit_logs (
                id TEXT PRIMARY KEY,
                admin_label TEXT NOT NULL DEFAULT 'Admin',
                action TEXT NOT NULL,
                target_type TEXT NOT NULL DEFAULT '',
                target_id TEXT NOT NULL DEFAULT '',
                details TEXT NOT NULL DEFAULT '',
                created_at TEXT NOT NULL
            );
            CREATE INDEX IF NOT EXISTS admin_audit_logs_created
                ON admin_audit_logs(created_at DESC);
            """
    )
    try:
        for statement in schema.split(";"):
            if statement.strip():
                connection.execute(statement)
        if settings.database_url and path is None:
            connection.execute(
                "ALTER TABLE users ADD COLUMN IF NOT EXISTS avatar_data TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE users ADD COLUMN IF NOT EXISTS email_verified INTEGER NOT NULL DEFAULT 1"
            )
            connection.execute(
                "ALTER TABLE users ADD COLUMN IF NOT EXISTS is_disabled INTEGER NOT NULL DEFAULT 0"
            )
            connection.execute(
                "ALTER TABLE users ADD COLUMN IF NOT EXISTS last_seen_at TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE auth_tokens ADD COLUMN IF NOT EXISTS user_agent TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE auth_tokens ADD COLUMN IF NOT EXISTS created_at INTEGER NOT NULL DEFAULT 0"
            )
            connection.execute(
                "ALTER TABLE chats ADD COLUMN IF NOT EXISTS pinned INTEGER NOT NULL DEFAULT 0"
            )
            connection.execute(
                "ALTER TABLE messages ADD COLUMN IF NOT EXISTS emotion TEXT"
            )
            connection.execute(
                "ALTER TABLE user_feedback ADD COLUMN IF NOT EXISTS rating INTEGER"
            )
            connection.execute(
                "ALTER TABLE user_feedback ADD COLUMN IF NOT EXISTS category TEXT NOT NULL DEFAULT 'feedback'"
            )
            connection.execute(
                "ALTER TABLE user_feedback ADD COLUMN IF NOT EXISTS status TEXT NOT NULL DEFAULT 'new'"
            )
            connection.execute(
                "ALTER TABLE user_feedback ADD COLUMN IF NOT EXISTS admin_note TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE user_feedback ADD COLUMN IF NOT EXISTS updated_at TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE shared_chats ADD COLUMN IF NOT EXISTS allow_continue INTEGER NOT NULL DEFAULT 1"
            )
            connection.execute(
                "ALTER TABLE shared_chats ADD COLUMN IF NOT EXISTS owner_name TEXT NOT NULL DEFAULT ''"
            )
            connection.execute(
                "ALTER TABLE shared_chats ADD COLUMN IF NOT EXISTS updated_at TEXT NOT NULL DEFAULT ''"
            )
        else:
            user_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(users)")
            }
            if "avatar_data" not in user_columns:
                connection.execute(
                    "ALTER TABLE users ADD COLUMN avatar_data TEXT NOT NULL DEFAULT ''"
                )
            if "email_verified" not in user_columns:
                connection.execute(
                    "ALTER TABLE users ADD COLUMN email_verified INTEGER NOT NULL DEFAULT 1"
                )
            if "is_disabled" not in user_columns:
                connection.execute(
                    "ALTER TABLE users ADD COLUMN is_disabled INTEGER NOT NULL DEFAULT 0"
                )
            if "last_seen_at" not in user_columns:
                connection.execute(
                    "ALTER TABLE users ADD COLUMN last_seen_at TEXT NOT NULL DEFAULT ''"
                )
            token_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(auth_tokens)")
            }
            if "user_agent" not in token_columns:
                connection.execute(
                    "ALTER TABLE auth_tokens ADD COLUMN user_agent TEXT NOT NULL DEFAULT ''"
                )
            if "created_at" not in token_columns:
                connection.execute(
                    "ALTER TABLE auth_tokens ADD COLUMN created_at INTEGER NOT NULL DEFAULT 0"
                )
            chat_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(chats)")
            }
            if "pinned" not in chat_columns:
                connection.execute(
                    "ALTER TABLE chats ADD COLUMN pinned INTEGER NOT NULL DEFAULT 0"
                )
            message_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(messages)")
            }
            if "emotion" not in message_columns:
                connection.execute("ALTER TABLE messages ADD COLUMN emotion TEXT")
            feedback_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(user_feedback)")
            }
            if "rating" not in feedback_columns:
                connection.execute(
                    "ALTER TABLE user_feedback ADD COLUMN rating INTEGER"
                )
            if "category" not in feedback_columns:
                connection.execute(
                    "ALTER TABLE user_feedback ADD COLUMN category TEXT NOT NULL DEFAULT 'feedback'"
                )
            if "status" not in feedback_columns:
                connection.execute(
                    "ALTER TABLE user_feedback ADD COLUMN status TEXT NOT NULL DEFAULT 'new'"
                )
            if "admin_note" not in feedback_columns:
                connection.execute(
                    "ALTER TABLE user_feedback ADD COLUMN admin_note TEXT NOT NULL DEFAULT ''"
                )
            if "updated_at" not in feedback_columns:
                connection.execute(
                    "ALTER TABLE user_feedback ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''"
                )
            shared_columns = {
                row["name"]
                for row in connection.execute("PRAGMA table_info(shared_chats)")
            }
            if "allow_continue" not in shared_columns:
                connection.execute(
                    "ALTER TABLE shared_chats ADD COLUMN allow_continue INTEGER NOT NULL DEFAULT 1"
                )
            if "owner_name" not in shared_columns:
                connection.execute(
                    "ALTER TABLE shared_chats ADD COLUMN owner_name TEXT NOT NULL DEFAULT ''"
                )
            if "updated_at" not in shared_columns:
                connection.execute(
                    "ALTER TABLE shared_chats ADD COLUMN updated_at TEXT NOT NULL DEFAULT ''"
                )
        connection.commit()
    finally:
        connection.close()


def row_to_dict(row: sqlite3.Row | None) -> dict[str, Any] | None:
    return dict(row) if row is not None else None
