from __future__ import annotations

import base64
import hashlib
import hmac
import io
import re
import secrets
import sqlite3
import time
import uuid
from collections.abc import Mapping
from datetime import datetime, timezone
from typing import Annotated, Any, Literal

from fastapi import Depends, HTTPException, Request, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from PIL import Image, ImageOps, UnidentifiedImageError
from pydantic import BaseModel, Field, field_validator
from psycopg import IntegrityError as PostgresIntegrityError

from . import config as app_config
from .database import DatabaseConnection, connect
from .email_sender import (
    build_otp_email_content,
    has_email_delivery_configured,
    send_transactional_email,
)

TOKEN_TTL_SECONDS = 60 * 60 * 24 * 30
_bearer = HTTPBearer(auto_error=False)
_EMAIL_RE = re.compile(
    r"^[a-z0-9.!#$%&'*+/=?^_`{|}~-]+@[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?"
    r"(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+$"
)
_MAX_AVATAR_PIXELS = 40_000_000


def _validate_email_address(value: str) -> str:
    normalized = value.strip().lower()
    if (
        not normalized
        or len(normalized) > 254
        or ".." in normalized
        or not _EMAIL_RE.match(normalized)
    ):
        raise ValueError("A valid email address is required")
    tld = normalized.rsplit(".", 1)[-1]
    if len(tld) < 2:
        raise ValueError("A valid email address is required")
    return normalized


_OTP_TTL_SECONDS = 600
_OTP_MAX_ATTEMPTS = 5
_MIN_OTP_RE = re.compile(r"^\d{6}$")


class RegisterRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=8, max_length=128)
    display_name: str = Field(default="", max_length=80)
    otp_code: str | None = Field(default=None, min_length=6, max_length=6)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return _validate_email_address(value)

    @field_validator("otp_code")
    @classmethod
    def validate_otp(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not _MIN_OTP_RE.match(cleaned):
            raise ValueError("Verification code must be 6 digits")
        return cleaned


class SendOtpRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    purpose: Literal["register", "reset"] = "register"

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return _validate_email_address(value)


class LoginRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    password: str = Field(min_length=1, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return _validate_email_address(value)


class AnonymousRequest(BaseModel):
    device_id: str | None = Field(default=None, min_length=1, max_length=128)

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

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return _validate_email_address(value)


class PasswordResetConfirmRequest(BaseModel):
    email: str = Field(min_length=3, max_length=254)
    code: str = Field(min_length=6, max_length=6)
    new_password: str = Field(min_length=8, max_length=128)

    @field_validator("email")
    @classmethod
    def normalize_email(cls, value: str) -> str:
        return _validate_email_address(value)

    @field_validator("code")
    @classmethod
    def normalize_code(cls, value: str) -> str:
        cleaned = value.strip()
        if not _MIN_OTP_RE.match(cleaned):
            raise ValueError("Verification code must be 6 digits")
        return cleaned


class ChangePasswordRequest(BaseModel):
    current_password: str = Field(min_length=1, max_length=128)
    new_password: str = Field(min_length=8, max_length=128)
    revoke_other_sessions: bool = False


class ProfileUpdateRequest(BaseModel):
    display_name: str | None = Field(default=None, max_length=80)
    clear_avatar: bool = False

    @field_validator("display_name")
    @classmethod
    def normalize_display_name(cls, value: str | None) -> str | None:
        if value is None:
            return None
        cleaned = value.strip()
        if not cleaned:
            raise ValueError("Username must not be blank")
        return cleaned


def _password_hash(password: str, salt: bytes | None = None) -> str:
    salt = salt or secrets.token_bytes(16)
    result = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt, 310_000)
    return f"{salt.hex()}:{result.hex()}"


def _password_matches(password: str, encoded: str) -> bool:
    salt_hex, digest_hex = encoded.split(":", 1)
    return hmac.compare_digest(
        _password_hash(password, bytes.fromhex(salt_hex)), f"{salt_hex}:{digest_hex}"
    )


def _row_value(row: Mapping[str, Any], key: str, default: Any = None) -> Any:
    try:
        return row[key]
    except (KeyError, IndexError):
        return default


def public_user(row: Mapping[str, Any]) -> dict[str, Any]:
    return {
        "id": row["id"],
        "email": row["email"],
        "display_name": _row_value(row, "display_name", "") or "",
        "avatar_data": _row_value(row, "avatar_data", "") or "",
        "email_verified": bool(_row_value(row, "email_verified", 1)),
        "is_anonymous": bool(row["is_anonymous"]),
    }


def _issue_token(
    connection: DatabaseConnection, user_id: str, *, user_agent: str = ""
) -> str:
    token = secrets.token_urlsafe(40)
    now_ts = int(time.time())
    clean_agent = user_agent.strip()[:180]
    connection.execute(
        "INSERT INTO auth_tokens(token_hash, user_id, user_agent, created_at, expires_at) "
        "VALUES (?, ?, ?, ?, ?)",
        (
            hashlib.sha256(token.encode()).hexdigest(),
            user_id,
            clean_agent,
            now_ts,
            now_ts + TOKEN_TTL_SECONDS,
        ),
    )
    return token


def token_response(
    connection: DatabaseConnection,
    row: Mapping[str, Any],
    *,
    user_agent: str = "",
) -> dict[str, Any]:
    token = _issue_token(connection, row["id"], user_agent=user_agent)
    return {
        "access_token": token,
        "token_type": "bearer",
        "expires_in": TOKEN_TTL_SECONDS,
        "user": public_user(row),
    }


def _email(value: str) -> str:
    try:
        return _validate_email_address(value)
    except ValueError as exc:
        raise HTTPException(
            status_code=422, detail="A valid email address is required"
        ) from exc


_LAST_SEEN_CACHE: dict[str, float] = {}


async def current_session(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> tuple[dict[str, Any], str]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED, detail="Bearer token required"
        )
    token_hash = hashlib.sha256(credentials.credentials.encode()).hexdigest()
    now_mono = time.monotonic()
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
            raise HTTPException(
                status_code=status.HTTP_401_UNAUTHORIZED,
                detail="Invalid or expired token",
            )
        user_dict = dict(row)
        if bool(user_dict.get("is_disabled", 0)):
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This account has been disabled by an administrator",
            )
        uid = str(user_dict["id"])
        last_ping = _LAST_SEEN_CACHE.get(uid, 0.0)
        if now_mono - last_ping >= 120.0:
            _LAST_SEEN_CACHE[uid] = now_mono
            now_iso = datetime.now(timezone.utc).isoformat()
            try:
                connection.execute(
                    "UPDATE users SET last_seen_at = ? WHERE id = ?",
                    (now_iso, uid),
                )
                user_dict["last_seen_at"] = now_iso
            except Exception:
                pass
    return user_dict, token_hash


async def current_user(
    session: Annotated[tuple[dict[str, Any], str], Depends(current_session)],
) -> dict[str, Any]:
    return session[0]


async def optional_user(
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> dict[str, Any] | None:
    if credentials is None:
        return None
    user, _ = await current_session(credentials)
    return user


def _otp_hash(email: str, purpose: str, code: str) -> str:
    return hashlib.sha256(f"{email}:{purpose}:{code}".encode("utf-8")).hexdigest()


def _verify_and_consume_otp(
    connection: DatabaseConnection,
    *,
    email: str,
    purpose: str,
    code: str,
) -> None:
    now_ts = int(time.time())
    row = connection.execute(
        """
        SELECT * FROM email_verifications
        WHERE email = ? AND purpose = ? AND used = 0
        ORDER BY created_at DESC LIMIT 1
        """,
        (email, purpose),
    ).fetchone()
    if row is None:
        raise HTTPException(
            status_code=400,
            detail={
                "code": "invalid-otp",
                "message": "لا يوجد رمز تحقق نشط؛ اطلب رمزاً جديداً أولاً.",
            },
        )
    if int(row["expires_at"]) <= now_ts:
        connection.execute(
            "UPDATE email_verifications SET used = 1 WHERE id = ?", (row["id"],)
        )
        raise HTTPException(
            status_code=400,
            detail={
                "code": "expired-otp",
                "message": "انتهت صلاحية رمز التحقق؛ اطلب رمزاً جديداً.",
            },
        )
    attempts = int(_row_value(row, "attempts", 0) or 0)
    if attempts >= _OTP_MAX_ATTEMPTS:
        connection.execute(
            "UPDATE email_verifications SET used = 1 WHERE id = ?", (row["id"],)
        )
        raise HTTPException(
            status_code=429,
            detail={
                "code": "too-many-requests",
                "message": "تم تجاوز عدد محاولات الرمز؛ اطلب رمزاً جديداً.",
            },
        )
    expected = str(row["code_hash"])
    candidate = _otp_hash(email, purpose, code.strip())
    if not hmac.compare_digest(candidate, expected):
        connection.execute(
            "UPDATE email_verifications SET attempts = attempts + 1 WHERE id = ?",
            (row["id"],),
        )
        raise HTTPException(
            status_code=400,
            detail={
                "code": "invalid-otp",
                "message": "رمز التحقق غير صحيح؛ تأكد من الأرقام الستة وأعد المحاولة.",
            },
        )
    connection.execute(
        "UPDATE email_verifications SET used = 1 WHERE id = ?", (row["id"],)
    )


async def request_email_otp(email: str, *, purpose: str) -> dict[str, Any]:
    normalized = _email(email)
    cfg = app_config.settings
    if not has_email_delivery_configured(cfg):
        raise HTTPException(
            status_code=503,
            detail={
                "code": "email-delivery-unconfigured",
                "supported": False,
                "message": (
                    "إرسال البريد الإلكتروني غير مضبوط على الخادم بعد؛ "
                    "أضف RESEND_API_KEY أو SMTP_PASSWORD في local_backend/.env لتفعيل إرسال رمز التحقق."
                ),
            },
        )

    should_send = True
    with connect() as connection:
        existing = connection.execute(
            "SELECT id, is_anonymous FROM users WHERE email = ?", (normalized,)
        ).fetchone()
        if purpose == "register" and existing is not None:
            raise HTTPException(
                status_code=409,
                detail={
                    "code": "email-already-in-use",
                    "message": "هذا البريد الإلكتروني مسجل مسبقاً.",
                },
            )
        if purpose == "reset" and (existing is None or bool(existing["is_anonymous"])):
            should_send = False

    if not should_send:
        return {
            "sent": True,
            "email": normalized,
            "purpose": purpose,
            "expires_in_seconds": _OTP_TTL_SECONDS,
            "message": "إذا كان البريد مسجلاً لدينا، فقد أرسلنا إليه رمز تحقق من 6 أرقام.",
        }

    code = f"{secrets.randbelow(1_000_000):06d}"
    subject, text_body, html_body = build_otp_email_content(
        email=normalized,
        code=code,
        purpose=purpose,
        ttl_minutes=_OTP_TTL_SECONDS // 60,
    )
    sent, channel = await send_transactional_email(
        cfg,
        recipient=normalized,
        subject=subject,
        text_body=text_body,
        html_body=html_body,
    )
    if not sent:
        raise HTTPException(
            status_code=502,
            detail={
                "code": "email-send-failed",
                "message": "تعذر إرسال رمز التحقق إلى بريدك الآن؛ راجع إعدادات Resend أو SMTP.",
            },
        )

    now_ts = int(time.time())
    with connect() as connection:
        connection.execute(
            "UPDATE email_verifications SET used = 1 WHERE email = ? AND purpose = ? AND used = 0",
            (normalized, purpose),
        )
        connection.execute(
            """
            INSERT INTO email_verifications(id, email, purpose, code_hash, expires_at, attempts, used, created_at)
            VALUES (?, ?, ?, ?, ?, 0, 0, ?)
            """,
            (
                str(uuid.uuid4()),
                normalized,
                purpose,
                _otp_hash(normalized, purpose, code),
                now_ts + _OTP_TTL_SECONDS,
                datetime.now(timezone.utc).isoformat(),
            ),
        )

    return {
        "sent": True,
        "channel": channel,
        "email": normalized,
        "purpose": purpose,
        "expires_in_seconds": _OTP_TTL_SECONDS,
        "message": "تم إرسال رمز تحقق مكوّن من 6 أرقام إلى بريدك الإلكتروني بنجاح.",
    }


def register(
    email: str,
    password: str,
    display_name: str,
    *,
    otp_code: str | None = None,
    user_agent: str = "",
) -> dict[str, Any]:
    normalized = _email(email)
    user_id = str(uuid.uuid4())
    clean_name = display_name.strip()[:80] or normalized.split("@", 1)[0][:40]
    with connect() as connection:
        if otp_code is not None:
            _verify_and_consume_otp(
                connection, email=normalized, purpose="register", code=otp_code
            )
        try:
            connection.execute(
                """
                INSERT INTO users(id, email, password_hash, display_name, email_verified, created_at)
                VALUES (?, ?, ?, ?, ?, ?)
                """,
                (
                    user_id,
                    normalized,
                    _password_hash(password),
                    clean_name,
                    1,
                    datetime.now(timezone.utc).isoformat(),
                ),
            )
        except (sqlite3.IntegrityError, PostgresIntegrityError) as exc:
            raise HTTPException(
                status_code=409, detail="An account with this email already exists"
            ) from exc
        row = connection.execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        return token_response(connection, row, user_agent=user_agent)


def confirm_password_reset(
    email: str,
    code: str,
    new_password: str,
    *,
    user_agent: str = "",
) -> dict[str, Any]:
    normalized = _email(email)
    with connect() as connection:
        _verify_and_consume_otp(
            connection, email=normalized, purpose="reset", code=code
        )
        row = connection.execute(
            "SELECT * FROM users WHERE email = ?", (normalized,)
        ).fetchone()
        if row is None or bool(row["is_anonymous"]):
            raise HTTPException(status_code=404, detail="Account not found")
        connection.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (_password_hash(new_password), row["id"]),
        )
        connection.execute(
            "DELETE FROM auth_tokens WHERE user_id = ?", (row["id"],)
        )
        updated = connection.execute(
            "SELECT * FROM users WHERE id = ?", (row["id"],)
        ).fetchone()
        payload = token_response(connection, updated, user_agent=user_agent)
        payload["reset"] = True
        return payload


def change_password(
    user: dict[str, Any],
    *,
    current_token_hash: str,
    current_password: str,
    new_password: str,
    revoke_other_sessions: bool = False,
) -> dict[str, Any]:
    if bool(user.get("is_anonymous")) or not user.get("password_hash"):
        raise HTTPException(
            status_code=403,
            detail="Guest accounts must register with an email before changing a password",
        )
    if not _password_matches(current_password, str(user["password_hash"])):
        raise HTTPException(
            status_code=401,
            detail={
                "code": "wrong-password",
                "message": "كلمة المرور الحالية غير صحيحة.",
            },
        )
    with connect() as connection:
        connection.execute(
            "UPDATE users SET password_hash = ? WHERE id = ?",
            (_password_hash(new_password), user["id"]),
        )
        revoked_count = 0
        if revoke_other_sessions:
            cur = connection.execute(
                "DELETE FROM auth_tokens WHERE user_id = ? AND token_hash != ?",
                (user["id"], current_token_hash),
            )
            revoked_count = int(getattr(cur, "rowcount", 0) or 0)
    return {
        "updated": True,
        "revoked_other_sessions": revoked_count,
        "message": "تم تحديث كلمة المرور بنجاح.",
    }


def list_sessions(user_id: str, current_token_hash: str) -> list[dict[str, Any]]:
    now_ts = int(time.time())
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT token_hash, user_agent, created_at, expires_at
            FROM auth_tokens
            WHERE user_id = ? AND expires_at > ?
            ORDER BY created_at DESC, expires_at DESC
            """,
            (user_id, now_ts),
        ).fetchall()
    sessions: list[dict[str, Any]] = []
    for row in rows:
        th = str(row["token_hash"])
        sessions.append(
            {
                "id": th[:16],
                "user_agent": (_row_value(row, "user_agent", "") or "").strip() or "جهاز متصل",
                "created_at": int(_row_value(row, "created_at", 0) or 0),
                "expires_at": int(row["expires_at"]),
                "is_current": hmac.compare_digest(th, current_token_hash),
            }
        )
    return sessions


def revoke_sessions(
    user_id: str,
    current_token_hash: str,
    *,
    keep_current: bool = False,
    session_id: str | None = None,
) -> int:
    with connect() as connection:
        if session_id is not None:
            rows = connection.execute(
                "SELECT token_hash FROM auth_tokens WHERE user_id = ?", (user_id,)
            ).fetchall()
            targets = [
                str(r["token_hash"])
                for r in rows
                if str(r["token_hash"]).startswith(session_id)
            ]
            for target_hash in targets:
                connection.execute(
                    "DELETE FROM auth_tokens WHERE token_hash = ? AND user_id = ?",
                    (target_hash, user_id),
                )
            return len(targets)
        if keep_current:
            cur = connection.execute(
                "DELETE FROM auth_tokens WHERE user_id = ? AND token_hash != ?",
                (user_id, current_token_hash),
            )
            return int(getattr(cur, "rowcount", 0) or 0)
        cur = connection.execute(
            "DELETE FROM auth_tokens WHERE user_id = ?", (user_id,)
        )
        return int(getattr(cur, "rowcount", 0) or 0)


def login(email: str, password: str, *, user_agent: str = "") -> dict[str, Any]:
    normalized = _email(email)
    with connect() as connection:
        row = connection.execute(
            "SELECT * FROM users WHERE email = ?", (normalized,)
        ).fetchone()
        if (
            row is None
            or row["password_hash"] is None
            or not _password_matches(password, row["password_hash"])
        ):
            raise HTTPException(status_code=401, detail="Invalid email or password")
        return token_response(connection, row, user_agent=user_agent)


def anonymous_login(device_id: str | None, *, user_agent: str = "") -> dict[str, Any]:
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
            row = connection.execute(
                "SELECT * FROM users WHERE id = ?", (user_id,)
            ).fetchone()
        return token_response(connection, row, user_agent=user_agent)


def process_profile_avatar_bytes(raw: bytes) -> str:
    """Validates and normalizes a user profile image into a compact data URI."""
    try:
        image = Image.open(io.BytesIO(raw))
        if image.width * image.height > _MAX_AVATAR_PIXELS:
            raise HTTPException(
                status_code=413, detail="Avatar image dimensions are too large"
            )
        image.load()
        image = ImageOps.exif_transpose(image)
    except UnidentifiedImageError as exc:
        raise HTTPException(
            status_code=415, detail="Uploaded avatar is not a supported image"
        ) from exc
    except OSError as exc:
        raise HTTPException(
            status_code=422, detail="Uploaded avatar image could not be decoded"
        ) from exc

    image.thumbnail((256, 256), Image.Resampling.LANCZOS)
    has_alpha = "A" in image.getbands() or "transparency" in image.info
    output = io.BytesIO()
    if has_alpha:
        image.convert("RGBA").save(output, format="PNG", optimize=True)
        mime = "image/png"
    else:
        image.convert("RGB").save(output, format="JPEG", quality=84, optimize=True)
        mime = "image/jpeg"
    encoded = base64.b64encode(output.getvalue()).decode("ascii")
    return f"data:{mime};base64,{encoded}"


def update_profile(
    user_id: str,
    *,
    display_name: str | None = None,
    avatar_data: str | None = None,
    clear_avatar: bool = False,
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="User not found")
        next_name = (
            display_name.strip()[:80]
            if display_name is not None
            else (_row_value(existing, "display_name", "") or "")
        )
        if clear_avatar:
            next_avatar = ""
        elif avatar_data is not None:
            next_avatar = avatar_data
        else:
            next_avatar = _row_value(existing, "avatar_data", "") or ""
        connection.execute(
            "UPDATE users SET display_name = ?, avatar_data = ? WHERE id = ?",
            (next_name, next_avatar, user_id),
        )
        updated = connection.execute(
            "SELECT * FROM users WHERE id = ?", (user_id,)
        ).fetchone()
        return {"user": public_user(updated)}
