from __future__ import annotations

import hashlib
import hmac
import secrets
import sqlite3
import time
import uuid
from collections.abc import Mapping
from datetime import datetime, timezone
from typing import Annotated, Any

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field
from psycopg import IntegrityError as PostgresIntegrityError

from .database import DatabaseConnection, connect

TOKEN_TTL_SECONDS = 60 * 60 * 24 * 30
_bearer = HTTPBearer(auto_error=False)


class RegisterRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=8, max_length=128)
    display_name: str = Field(default="", max_length=100)

    from pydantic import field_validator

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        normalized = value.strip().lower()
        if normalized.count("@") != 1 or "." not in normalized.rsplit("@", 1)[-1]:
            raise ValueError("A valid email address is required")
        return normalized


class LoginRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)


class AnonymousRequest(BaseModel):
    device_id: str | None = Field(default=None, min_length=1, max_length=128)

    from pydantic import field_validator

    @field_validator("device_id")
    @classmethod
    def normalize_device_id(cls, value: str | None) -> str | None:
        if value is None:
            return None
        normalized = value.strip()
        if not normalized:
            raise ValueError("device_id must not be blank")
        return normalized


class PasswordResetRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)


def _password_hash(password: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    result = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 310_000)
    return f"{salt.hex()}:{result.hex()}"


def _password_matches(password: str, encoded: str) -> bool:
    salt_hex, digest_hex = encoded.split(":", 1)
    return hmac.compare_digest(_password_hash(password, bytes.fromhex(salt_hex)), f"{salt_hex}:{digest_hex}")


def public_user(row: Mapping[str, Any]) -> dict[str, Any]:
    return {
        "id": row["id"],
        "email": row["email"],
        "display_name": row["display_name"],
        "is_anonymous": bool(row["is_anonymous"]),
    }


def _issue_token(connection: DatabaseConnection, user_id: str) -> str:
    token = secrets.token_urlsafe(40)
    connection.execute(
        "INSERT INTO auth_tokens(token_hash, user_id, expires_at) VALUES (?, ?, ?)",
        (hashlib.sha256(token.encode()).hexdigest(), user_id, int(time.time()) + TOKEN_TTL_SECONDS),
    )
    return token


def token_response(
    connection: DatabaseConnection, row: Mapping[str, Any]
) -> dict[str, Any]:
    token = _issue_token(connection, row["id"])
    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_in": TOKEN_TTL_SECONDS,
        "user": public_user(row),
    }


def _email(value: str) -> str:
    normalized = value.strip().lower()
    if normalized.count("@") != 1 or "." not in normalized.rsplit("@", 1)[-1]:
        raise HTTPException(status_code=422, detail="A valid email address is required")
    return normalized


async def current_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> dict[str, Any]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Bearer token required")
    token_hash = hashlib.sha256(credentials.credentials.encode()).hexdigest()
    with connect() as connection:
        row = connection.execute(
            """
            SELECT users.* FROM auth_tokens
            JOIN users ON users.id = auth_tokens.user_id
            WHERE auth_tokens.token_hash = ? AND auth_tokens.expires_at > ?
            """,
            (token_hash, int(time.time())),
        ).fetchone()
    if row is None:
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Invalid or expired token")
    return dict(row)


async def optional_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> dict[str, Any] | None:
    if credentials is None:
        return None
    return await current_user(credentials)


def register(email: str, password: str, display_name: str) -> dict[str, Any]:
    normalized = _email(email)
    user_id = str(uuid.uuid4())
    with connect() as connection:
        try:
            connection.execute(
                """
                INSERT INTO users(id, email, password_hash, display_name, created_at)
                VALUES (?, ?, ?, ?, ?)
                """,
                (user_id, normalized, _password_hash(password), display_name.strip(),
                 datetime.now(timezone.utc).isoformat()),
            )
        except (sqlite3.IntegrityError, PostgresIntegrityError) as exc:
            raise HTTPException(status_code=409, detail="An account with this email already exists") from exc
        row = connection.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
        return token_response(connection, row)


def login(email: str, password: str) -> dict[str, Any]:
    normalized = _email(email)
    with connect() as connection:
        row = connection.execute("SELECT * FROM users WHERE email = ?", (normalized,)).fetchone()
        if row is None or row["password_hash"] is None or not _password_matches(
            password, row["password_hash"]
        ):
            raise HTTPException(status_code=401, detail="Invalid email or password")
        return token_response(connection, row)


def anonymous_login(device_id: str | None) -> dict[str, Any]:
    device = device_id.strip() if device_id else None
    with connect() as connection:
        row = None
        if device:
            row = connection.execute(
                "SELECT * FROM users WHERE device_id = ?", (device,)
            ).fetchone()
        if row is None:
            user_id = str(uuid.uuid4())
            connection.execute(
                """
                INSERT INTO users(id, display_name, is_anonymous, device_id, created_at)
                VALUES (?, 'Guest', 1, ?, ?)
                """,
                (user_id, device, datetime.now(timezone.utc).isoformat()),
            )
            row = connection.execute("SELECT * FROM users WHERE id = ?", (user_id,)).fetchone()
        return token_response(connection, row)
