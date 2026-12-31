from __future__ import annotations

import csv
import hashlib
import hmac
import io
import secrets
import time
import uuid
from collections import Counter
from datetime import datetime, timedelta, timezone
from pathlib import Path
from typing import Any, Literal

from fastapi import APIRouter, Depends, HTTPException, Query, Request, status
from fastapi.responses import FileResponse, HTMLResponse, Response
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from pydantic import BaseModel, Field

from .. import config as app_config
from ..auth import _password_matches
from ..database import connect
from ..email_sender import has_email_delivery_configured
from ..feedback_card import load_feedback_card_png, sign_card_token
from ..feedback_notifier import has_whatsapp_auto_configured
from ..telemetry import REQUEST_METRICS, log_admin_audit, record_app_event

router = APIRouter(tags=["admin"])

_admin_bearer = HTTPBearer(auto_error=False)
_ADMIN_TOKEN_TTL_SECONDS = 60 * 60 * 24
_ADMIN_UI_PATH = Path(__file__).resolve().parent.parent / "admin_ui" / "index.html"
_LOCAL_KEY_FILENAME = ".admin_access_key"
_CLIENT_ERROR_WINDOW: dict[str, list[float]] = {}


def _utcnow() -> datetime:
    return datetime.now(timezone.utc)


def _utcnow_iso() -> str:
    return _utcnow().isoformat()


def _parse_iso(value: str | None) -> datetime | None:
    if not value:
        return None
    try:
        dt = datetime.fromisoformat(value.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except ValueError:
        return None


def _row_dict(row: Any) -> dict[str, Any]:
    return dict(row) if row is not None else {}


def _row_val(row: Any, key: str, default: Any = None) -> Any:
    try:
        val = row[key]
        return default if val is None else val
    except (KeyError, IndexError):
        return default


def get_or_create_local_admin_key(cfg: app_config.Settings | None = None) -> tuple[str, str]:
    """Returns (secret_value, source) where source is 'env' or 'file'."""
    active_cfg = cfg or app_config.settings
    if active_cfg.admin_password:
        return active_cfg.admin_password, "env"
    active_cfg.data_dir.mkdir(parents=True, exist_ok=True)
    key_file = active_cfg.data_dir / _LOCAL_KEY_FILENAME
    if key_file.is_file():
        existing = key_file.read_text(encoding="utf-8").strip()
        if len(existing) >= 12:
            return existing, "file"
    generated = f"tobi-{secrets.token_urlsafe(12)}"
    key_file.write_text(generated, encoding="utf-8")
    return generated, "file"


def _issue_admin_session(label: str, user_agent: str = "") -> tuple[str, int]:
    token = secrets.token_urlsafe(40)
    now_ts = int(time.time())
    expires_at = now_ts + _ADMIN_TOKEN_TTL_SECONDS
    token_hash = hashlib.sha256(token.encode("utf-8")).hexdigest()
    with connect() as connection:
        connection.execute(
            "DELETE FROM admin_sessions WHERE expires_at <= ?", (now_ts,)
        )
        connection.execute(
            """
            INSERT INTO admin_sessions(token_hash, admin_label, user_agent, created_at, expires_at)
            VALUES (?, ?, ?, ?, ?)
            """,
            (token_hash, label[:80], user_agent.strip()[:180], now_ts, expires_at),
        )
    return token, _ADMIN_TOKEN_TTL_SECONDS


async def require_admin(
    credentials: HTTPAuthorizationCredentials | None = Depends(_admin_bearer),
) -> dict[str, Any]:
    if credentials is None or credentials.scheme.lower() != "bearer":
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Admin bearer token required",
        )
    token_hash = hashlib.sha256(credentials.credentials.encode("utf-8")).hexdigest()
    with connect() as connection:
        row = connection.execute(
            """
            SELECT token_hash, admin_label, user_agent, created_at, expires_at
            FROM admin_sessions
            WHERE token_hash = ? AND expires_at > ?
            """,
            (token_hash, int(time.time())),
        ).fetchone()
    if row is None:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Invalid or expired admin session",
        )
    return _row_dict(row)


class AdminLoginRequest(BaseModel):
    access_key: str = Field(default="", max_length=256)
    email: str = Field(default="", max_length=254)
    password: str = Field(default="", max_length=256)


class AdminFeedbackUpdateRequest(BaseModel):
    status: Literal["new", "reviewing", "resolved"] | None = None
    admin_note: str | None = Field(default=None, max_length=2000)


class AdminUserUpdateRequest(BaseModel):
    is_disabled: bool | None = None
    display_name: str | None = Field(default=None, max_length=80)


class AdminIssueUpdateRequest(BaseModel):
    status: Literal["open", "resolved"]


class ClientErrorReportRequest(BaseModel):
    level: Literal["info", "warning", "error"] = "error"
    source: str = Field(default="client", max_length=40)
    route: str = Field(default="", max_length=180)
    message: str = Field(min_length=1, max_length=500)
    details: str = Field(default="", max_length=3500)


@router.get("/admin", include_in_schema=False, response_model=None)
@router.get("/admin/", include_in_schema=False, response_model=None)
def serve_admin_dashboard() -> Response:
    if not _ADMIN_UI_PATH.is_file():
        return HTMLResponse(
            "<h1>Tobi Admin UI file not found</h1>", status_code=404
        )
    return FileResponse(
        _ADMIN_UI_PATH,
        media_type="text/html; charset=utf-8",
        headers={"Cache-Control": "no-store, max-age=0"},
    )


@router.post("/telemetry/client-error", status_code=202)
def report_client_error(
    payload: ClientErrorReportRequest, http_request: Request
) -> dict[str, Any]:
    client_ip = (http_request.client.host if http_request.client else "unknown")[:64]
    now_mono = time.monotonic()
    hits = [t for t in _CLIENT_ERROR_WINDOW.get(client_ip, []) if now_mono - t < 60.0]
    if len(hits) >= 20:
        return {"accepted": False, "reason": "rate-limited"}
    hits.append(now_mono)
    _CLIENT_ERROR_WINDOW[client_ip] = hits
    record_app_event(
        level=payload.level,
        source=payload.source or "client",
        route=payload.route,
        message=payload.message,
        details=payload.details,
    )
    return {"accepted": True}


@router.post("/api/admin/login")
def admin_login(payload: AdminLoginRequest, http_request: Request) -> dict[str, Any]:
    cfg = app_config.settings
    ua = (http_request.headers.get("user-agent") or "").strip()[:180]
    candidate_key = payload.access_key.strip()
    candidate_email = payload.email.strip().lower()
    candidate_pw = payload.password

    # Mode 1: Admin access key (TOBI_ADMIN_PASSWORD or generated local key file)
    if candidate_key:
        expected_key, _ = get_or_create_local_admin_key(cfg)
        if hmac.compare_digest(candidate_key.encode("utf-8"), expected_key.encode("utf-8")):
            token, ttl = _issue_admin_session("Owner Admin", ua)
            return {
                "access_token": token,
                "token_type": "bearer",
                "expires_in": ttl,
                "admin": {"label": "Owner Admin", "mode": "access_key"},
            }

    # Mode 2: Registered admin account listed in TOBI_ADMIN_EMAILS
    if candidate_email and candidate_pw and candidate_email in cfg.admin_emails:
        with connect() as connection:
            row = connection.execute(
                "SELECT id, email, display_name, password_hash, is_anonymous FROM users WHERE email = ?",
                (candidate_email,),
            ).fetchone()
        if (
            row is not None
            and not bool(_row_val(row, "is_anonymous", 0))
            and _row_val(row, "password_hash")
            and _password_matches(candidate_pw, str(row["password_hash"]))
        ):
            label = str(_row_val(row, "display_name", "") or candidate_email)
            token, ttl = _issue_admin_session(label, ua)
            return {
                "access_token": token,
                "token_type": "bearer",
                "expires_in": ttl,
                "admin": {"label": label, "email": candidate_email, "mode": "account"},
            }

    record_app_event(
        level="warning",
        source="admin-auth",
        route="/api/admin/login",
        message="Failed admin login attempt",
        details=f"email_provided={bool(candidate_email)} key_provided={bool(candidate_key)}",
    )
    raise HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Invalid admin credentials",
    )


@router.post("/api/admin/logout")
def admin_logout(session: dict[str, Any] = Depends(require_admin)) -> dict[str, Any]:
    with connect() as connection:
        connection.execute(
            "DELETE FROM admin_sessions WHERE token_hash = ?",
            (session["token_hash"],),
        )
    return {"logged_out": True}


@router.get("/api/admin/me")
def admin_me(session: dict[str, Any] = Depends(require_admin)) -> dict[str, Any]:
    return {
        "admin": {
            "label": session["admin_label"],
            "created_at": session["created_at"],
            "expires_at": session["expires_at"],
        }
    }


def _count_rag_documents(data_dir: Path) -> int:
    rag_dir = data_dir / "rag_docs"
    if not rag_dir.is_dir():
        return 0
    try:
        return sum(1 for p in rag_dir.rglob("*.json") if p.is_file())
    except OSError:
        return 0


@router.get("/api/admin/overview")
def admin_overview(
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    now = _utcnow()
    now_ts = int(time.time())
    cutoff_24h = now - timedelta(hours=24)
    cutoff_7d = now - timedelta(days=7)
    today_str = now.strftime("%Y-%m-%d")

    days: list[str] = [
        (now - timedelta(days=offset)).strftime("%Y-%m-%d")
        for offset in range(13, -1, -1)
    ]
    users_by_day: Counter[str] = Counter()
    messages_by_day: Counter[str] = Counter()
    feedback_by_day: Counter[str] = Counter()
    complaints_by_day: Counter[str] = Counter()
    star_counts: Counter[int] = Counter()

    with connect() as connection:
        users = connection.execute(
            "SELECT id, is_anonymous, is_disabled, created_at, last_seen_at FROM users"
        ).fetchall()
        active_sessions_row = connection.execute(
            "SELECT COUNT(*) AS cnt FROM auth_tokens WHERE expires_at > ?",
            (now_ts,),
        ).fetchone()
        chats_count_row = connection.execute("SELECT COUNT(*) AS cnt FROM chats").fetchone()
        messages_rows = connection.execute(
            "SELECT role, created_at FROM messages"
        ).fetchall()
        feedback_rows = connection.execute(
            "SELECT rating, category, status, created_at FROM user_feedback"
        ).fetchall()
        events_rows = connection.execute(
            "SELECT level, status, source, created_at FROM app_events"
        ).fetchall()

    total_users = len(users)
    registered_users = 0
    guest_users = 0
    disabled_users = 0
    new_today = 0
    active_24h = 0
    active_7d = 0
    for u in users:
        is_guest = bool(_row_val(u, "is_anonymous", 0))
        if is_guest:
            guest_users += 1
        else:
            registered_users += 1
        if bool(_row_val(u, "is_disabled", 0)):
            disabled_users += 1
        created = _parse_iso(_row_val(u, "created_at", ""))
        if created is not None:
            dkey = created.strftime("%Y-%m-%d")
            if dkey in days:
                users_by_day[dkey] += 1
            if dkey == today_str:
                new_today += 1
        last_seen = _parse_iso(_row_val(u, "last_seen_at", "")) or created
        if last_seen is not None:
            if last_seen >= cutoff_24h:
                active_24h += 1
            if last_seen >= cutoff_7d:
                active_7d += 1

    total_messages = len(messages_rows)
    user_messages = 0
    assistant_messages = 0
    for m in messages_rows:
        if _row_val(m, "role") == "user":
            user_messages += 1
        else:
            assistant_messages += 1
        created = _parse_iso(_row_val(m, "created_at", ""))
        if created is not None:
            dkey = created.strftime("%Y-%m-%d")
            if dkey in days:
                messages_by_day[dkey] += 1

    total_feedback = len(feedback_rows)
    rating_values: list[int] = []
    open_complaints = 0
    total_complaints = 0
    new_feedback = 0
    for f in feedback_rows:
        rating = _row_val(f, "rating")
        if isinstance(rating, int) and 1 <= rating <= 5:
            rating_values.append(rating)
            star_counts[rating] += 1
        cat = str(_row_val(f, "category", "feedback"))
        st = str(_row_val(f, "status", "new"))
        if st == "new":
            new_feedback += 1
        if cat == "complaint":
            total_complaints += 1
            if st != "resolved":
                open_complaints += 1
        created = _parse_iso(_row_val(f, "created_at", ""))
        if created is not None:
            dkey = created.strftime("%Y-%m-%d")
            if dkey in days:
                feedback_by_day[dkey] += 1
                if cat == "complaint":
                    complaints_by_day[dkey] += 1

    avg_rating = round(sum(rating_values) / len(rating_values), 2) if rating_values else 0.0

    open_issues = 0
    resolved_issues = 0
    error_issues_24h = 0
    client_issues_open = 0
    backend_issues_open = 0
    for ev in events_rows:
        st = str(_row_val(ev, "status", "open"))
        lvl = str(_row_val(ev, "level", "error"))
        src = str(_row_val(ev, "source", "backend"))
        if st == "resolved":
            resolved_issues += 1
        else:
            open_issues += 1
            if src == "client" or "flutter" in src:
                client_issues_open += 1
            else:
                backend_issues_open += 1
        created = _parse_iso(_row_val(ev, "created_at", ""))
        if created is not None and created >= cutoff_24h and lvl == "error":
            error_issues_24h += 1

    cfg = app_config.settings
    return {
        "generated_at": _utcnow_iso(),
        "users": {
            "total": total_users,
            "registered": registered_users,
            "guests": guest_users,
            "disabled": disabled_users,
            "new_today": new_today,
            "active_24h": active_24h,
            "active_7d": active_7d,
            "active_sessions": int(_row_val(active_sessions_row, "cnt", 0)),
        },
        "content": {
            "total_chats": int(_row_val(chats_count_row, "cnt", 0)),
            "total_messages": total_messages,
            "user_messages": user_messages,
            "assistant_messages": assistant_messages,
            "rag_documents": _count_rag_documents(cfg.data_dir),
        },
        "feedback": {
            "total": total_feedback,
            "new_count": new_feedback,
            "total_complaints": total_complaints,
            "open_complaints": open_complaints,
            "avg_rating": avg_rating,
            "rated_count": len(rating_values),
            "stars": {str(i): star_counts.get(i, 0) for i in range(5, 0, -1)},
        },
        "issues": {
            "open": open_issues,
            "resolved": resolved_issues,
            "errors_24h": error_issues_24h,
            "client_open": client_issues_open,
            "backend_open": backend_issues_open,
        },
        "charts": {
            "days": days,
            "new_users": [users_by_day.get(d, 0) for d in days],
            "messages": [messages_by_day.get(d, 0) for d in days],
            "feedback": [feedback_by_day.get(d, 0) for d in days],
            "complaints": [complaints_by_day.get(d, 0) for d in days],
        },
        "system": {
            **REQUEST_METRICS.snapshot(),
            "database_mode": "postgresql" if cfg.database_url else "sqlite",
            "chat_provider": cfg.chat_provider,
            "chat_model": cfg.groq_model if cfg.chat_provider == "groq" else cfg.ollama_general_model,
            "email_delivery_enabled": has_email_delivery_configured(cfg),
            "whatsapp_auto_enabled": has_whatsapp_auto_configured(cfg),
        },
    }


@router.get("/api/admin/users")
def admin_list_users(
    search: str = Query(default="", max_length=120),
    kind: Literal["all", "registered", "guest", "disabled"] = Query(default="all"),
    limit: int = Query(default=60, ge=1, le=200),
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    now_ts = int(time.time())
    with connect() as connection:
        users = connection.execute(
            """
            SELECT id, email, display_name, email_verified, is_anonymous, is_disabled,
                   created_at, last_seen_at
            FROM users
            ORDER BY created_at DESC
            """
        ).fetchall()
        chats_rows = connection.execute("SELECT user_id FROM chats").fetchall()
        msgs_rows = connection.execute("SELECT user_id FROM messages").fetchall()
        fb_rows = connection.execute("SELECT user_id FROM user_feedback").fetchall()
        sess_rows = connection.execute(
            "SELECT user_id FROM auth_tokens WHERE expires_at > ?", (now_ts,)
        ).fetchall()

    chats_map = Counter(str(r["user_id"]) for r in chats_rows)
    msgs_map = Counter(str(r["user_id"]) for r in msgs_rows)
    fb_map = Counter(str(r["user_id"]) for r in fb_rows)
    sess_map = Counter(str(r["user_id"]) for r in sess_rows)

    q = search.strip().lower()
    items: list[dict[str, Any]] = []
    for u in users:
        uid = str(u["id"])
        is_guest = bool(_row_val(u, "is_anonymous", 0))
        is_disabled = bool(_row_val(u, "is_disabled", 0))
        if kind == "registered" and is_guest:
            continue
        if kind == "guest" and not is_guest:
            continue
        if kind == "disabled" and not is_disabled:
            continue
        email = str(_row_val(u, "email", "") or "")
        name = str(_row_val(u, "display_name", "") or "")
        if q and q not in email.lower() and q not in name.lower() and q not in uid.lower():
            continue
        items.append(
            {
                "id": uid,
                "email": email,
                "display_name": name or ("Guest" if is_guest else email.split("@")[0]),
                "email_verified": bool(_row_val(u, "email_verified", 1)),
                "is_anonymous": is_guest,
                "is_disabled": is_disabled,
                "created_at": str(_row_val(u, "created_at", "")),
                "last_seen_at": str(_row_val(u, "last_seen_at", "") or _row_val(u, "created_at", "")),
                "chats_count": chats_map.get(uid, 0),
                "messages_count": msgs_map.get(uid, 0),
                "feedback_count": fb_map.get(uid, 0),
                "active_sessions": sess_map.get(uid, 0),
            }
        )
        if len(items) >= limit:
            break
    return {"users": items, "total_matched": len(items)}


@router.get("/api/admin/users/{user_id}")
def admin_user_detail(
    user_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    now_ts = int(time.time())
    with connect() as connection:
        row = connection.execute(
            """
            SELECT id, email, display_name, email_verified, is_anonymous, is_disabled,
                   created_at, last_seen_at
            FROM users WHERE id = ?
            """,
            (user_id,),
        ).fetchone()
        if row is None:
            raise HTTPException(status_code=404, detail="User not found")
        sessions = connection.execute(
            """
            SELECT token_hash, user_agent, created_at, expires_at
            FROM auth_tokens WHERE user_id = ? AND expires_at > ?
            ORDER BY created_at DESC
            """,
            (user_id, now_ts),
        ).fetchall()
        chats = connection.execute(
            """
            SELECT id, title, pinned, created_at, updated_at
            FROM chats WHERE user_id = ?
            ORDER BY updated_at DESC LIMIT 12
            """,
            (user_id,),
        ).fetchall()
        feedback = connection.execute(
            """
            SELECT id, comment, rating, category, status, admin_note, created_at
            FROM user_feedback WHERE user_id = ?
            ORDER BY created_at DESC LIMIT 15
            """,
            (user_id,),
        ).fetchall()
        events = connection.execute(
            """
            SELECT id, level, source, route, message, status, created_at
            FROM app_events WHERE user_id = ?
            ORDER BY created_at DESC LIMIT 15
            """,
            (user_id,),
        ).fetchall()

    return {
        "user": _row_dict(row),
        "sessions": [
            {
                "id": str(s["token_hash"])[:16],
                "user_agent": str(_row_val(s, "user_agent", "") or "Device"),
                "created_at": int(_row_val(s, "created_at", 0) or 0),
                "expires_at": int(_row_val(s, "expires_at", 0) or 0),
            }
            for s in sessions
        ],
        "recent_chats": [_row_dict(c) for c in chats],
        "feedback": [_row_dict(f) for f in feedback],
        "events": [_row_dict(e) for e in events],
    }


@router.patch("/api/admin/users/{user_id}")
def admin_update_user(
    user_id: str,
    payload: AdminUserUpdateRequest,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT id, display_name, is_disabled FROM users WHERE id = ?",
            (user_id,),
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="User not found")
        next_disabled = (
            1 if payload.is_disabled else 0
            if payload.is_disabled is not None
            else int(_row_val(existing, "is_disabled", 0))
        )
        next_name = (
            payload.display_name.strip()[:80]
            if payload.display_name is not None
            else str(_row_val(existing, "display_name", "") or "")
        )
        connection.execute(
            "UPDATE users SET is_disabled = ?, display_name = ? WHERE id = ?",
            (next_disabled, next_name, user_id),
        )
        if payload.is_disabled is True:
            connection.execute("DELETE FROM auth_tokens WHERE user_id = ?", (user_id,))
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="user_updated",
        target_type="user",
        target_id=user_id,
        details=f"disabled={bool(next_disabled)}",
    )
    return {
        "updated": True,
        "id": user_id,
        "is_disabled": bool(next_disabled),
        "display_name": next_name,
    }


@router.delete("/api/admin/users/{user_id}/sessions")
def admin_revoke_user_sessions(
    user_id: str,
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute(
            "DELETE FROM auth_tokens WHERE user_id = ?", (user_id,)
        )
        removed = int(getattr(cur, "rowcount", 0) or 0)
    return {"revoked_sessions": removed}


@router.get("/api/admin/feedback")
def admin_list_feedback(
    category: Literal["all", "complaint", "rating", "feedback"] = Query(default="all"),
    fb_status: Literal["all", "new", "reviewing", "resolved"] = Query(
        default="all", alias="status"
    ),
    search: str = Query(default="", max_length=120),
    limit: int = Query(default=100, ge=1, le=200),
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    cfg = app_config.settings
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT f.id, f.user_id, f.comment, f.rating, f.category, f.status,
                   f.admin_note, f.created_at, f.updated_at,
                   u.display_name, u.email, u.is_anonymous
            FROM user_feedback f
            LEFT JOIN users u ON u.id = f.user_id
            ORDER BY f.created_at DESC
            """
        ).fetchall()

    q = search.strip().lower()
    items: list[dict[str, Any]] = []
    for r in rows:
        cat = str(_row_val(r, "category", "feedback"))
        st = str(_row_val(r, "status", "new"))
        if category != "all" and cat != category:
            continue
        if fb_status != "all" and st != fb_status:
            continue
        comment = str(_row_val(r, "comment", ""))
        email = str(_row_val(r, "email", "") or "")
        name = str(_row_val(r, "display_name", "") or "Guest")
        if q and q not in comment.lower() and q not in email.lower() and q not in name.lower():
            continue
        fid = str(r["id"])
        has_card = load_feedback_card_png(cfg.data_dir, fid) is not None
        card_url = (
            f"/feedback/card/{fid}.png?sig={sign_card_token(cfg.data_dir, fid)}"
            if has_card
            else None
        )
        items.append(
            {
                "id": fid,
                "user_id": str(_row_val(r, "user_id", "")),
                "user_name": name,
                "user_email": email,
                "is_guest": bool(_row_val(r, "is_anonymous", 0)),
                "comment": comment,
                "rating": _row_val(r, "rating"),
                "category": cat,
                "status": st,
                "admin_note": str(_row_val(r, "admin_note", "")),
                "created_at": str(_row_val(r, "created_at", "")),
                "updated_at": str(_row_val(r, "updated_at", "")),
                "card_url": card_url,
            }
        )
        if len(items) >= limit:
            break
    return {"feedback": items}


@router.patch("/api/admin/feedback/{feedback_id}")
def admin_update_feedback(
    feedback_id: str,
    payload: AdminFeedbackUpdateRequest,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT id, status, admin_note FROM user_feedback WHERE id = ?",
            (feedback_id,),
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="Feedback not found")
        next_status = payload.status or str(_row_val(existing, "status", "new"))
        next_note = (
            payload.admin_note.strip()
            if payload.admin_note is not None
            else str(_row_val(existing, "admin_note", ""))
        )
        ts = _utcnow_iso()
        connection.execute(
            "UPDATE user_feedback SET status = ?, admin_note = ?, updated_at = ? WHERE id = ?",
            (next_status, next_note, ts, feedback_id),
        )
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="feedback_triaged",
        target_type="feedback",
        target_id=feedback_id,
        details=f"status={next_status}",
    )
    return {
        "updated": True,
        "id": feedback_id,
        "status": next_status,
        "admin_note": next_note,
        "updated_at": ts,
    }


@router.get("/api/admin/issues")
def admin_list_issues(
    issue_status: Literal["all", "open", "resolved"] = Query(
        default="all", alias="status"
    ),
    level: Literal["all", "error", "warning", "info"] = Query(default="all"),
    source: str = Query(default="", max_length=40),
    search: str = Query(default="", max_length=120),
    limit: int = Query(default=120, ge=1, le=250),
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT e.id, e.level, e.source, e.route, e.message, e.details,
                   e.user_id, e.status, e.created_at, u.email, u.display_name
            FROM app_events e
            LEFT JOIN users u ON u.id = e.user_id
            ORDER BY e.created_at DESC
            """
        ).fetchall()

    q = search.strip().lower()
    src_filter = source.strip().lower()
    items: list[dict[str, Any]] = []
    for r in rows:
        st = str(_row_val(r, "status", "open"))
        lvl = str(_row_val(r, "level", "error"))
        src = str(_row_val(r, "source", "backend"))
        if issue_status != "all" and st != issue_status:
            continue
        if level != "all" and lvl != level:
            continue
        if src_filter and src_filter not in src.lower():
            continue
        msg = str(_row_val(r, "message", ""))
        rt = str(_row_val(r, "route", ""))
        det = str(_row_val(r, "details", ""))
        if q and q not in msg.lower() and q not in rt.lower() and q not in det.lower():
            continue
        items.append(
            {
                "id": str(r["id"]),
                "level": lvl,
                "source": src,
                "route": rt,
                "message": msg,
                "details": det,
                "status": st,
                "user_id": _row_val(r, "user_id"),
                "user_label": str(_row_val(r, "display_name", "") or _row_val(r, "email", "") or ""),
                "created_at": str(_row_val(r, "created_at", "")),
            }
        )
        if len(items) >= limit:
            break
    return {"issues": items}


@router.patch("/api/admin/issues/{event_id}")
def admin_update_issue(
    event_id: str,
    payload: AdminIssueUpdateRequest,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT id FROM app_events WHERE id = ?", (event_id,)
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="Issue not found")
        connection.execute(
            "UPDATE app_events SET status = ? WHERE id = ?",
            (payload.status, event_id),
        )
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="issue_updated",
        target_type="issue",
        target_id=event_id,
        details=f"status={payload.status}",
    )
    return {"updated": True, "id": event_id, "status": payload.status}


@router.delete("/api/admin/issues/resolved")
def admin_clear_resolved_issues(
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        cur = connection.execute("DELETE FROM app_events WHERE status = 'resolved'")
        removed = int(getattr(cur, "rowcount", 0) or 0)
    return {"deleted": removed}


@router.get("/api/admin/activity")
def admin_recent_activity(
    limit: int = Query(default=25, ge=5, le=80),
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    events: list[dict[str, Any]] = []
    with connect() as connection:
        new_users = connection.execute(
            "SELECT id, display_name, email, is_anonymous, created_at FROM users ORDER BY created_at DESC LIMIT 12"
        ).fetchall()
        fbs = connection.execute(
            "SELECT id, comment, rating, category, created_at FROM user_feedback ORDER BY created_at DESC LIMIT 12"
        ).fetchall()
        errs = connection.execute(
            "SELECT id, level, source, route, message, status, created_at FROM app_events ORDER BY created_at DESC LIMIT 12"
        ).fetchall()

    for u in new_users:
        is_guest = bool(_row_val(u, "is_anonymous", 0))
        label = str(_row_val(u, "display_name", "") or _row_val(u, "email", "") or "User")
        events.append(
            {
                "kind": "guest_signup" if is_guest else "user_signup",
                "title": label,
                "subtitle": "Guest session" if is_guest else str(_row_val(u, "email", "")),
                "created_at": str(_row_val(u, "created_at", "")),
            }
        )
    for f in fbs:
        events.append(
            {
                "kind": "complaint" if _row_val(f, "category") == "complaint" else "feedback",
                "title": f"{_row_val(f, 'category', 'feedback')} • {_row_val(f, 'rating') or '-'}★",
                "subtitle": str(_row_val(f, "comment", ""))[:120],
                "created_at": str(_row_val(f, "created_at", "")),
            }
        )
    for e in errs:
        events.append(
            {
                "kind": "issue",
                "level": str(_row_val(e, "level", "error")),
                "title": f"[{_row_val(e, 'source', 'backend')}] {_row_val(e, 'route', '')}",
                "subtitle": str(_row_val(e, "message", ""))[:120],
                "created_at": str(_row_val(e, "created_at", "")),
            }
        )
    events.sort(key=lambda x: x.get("created_at", ""), reverse=True)
    return {"activity": events[:limit]}


# =====================================================================
# ANNOUNCEMENTS (#15)
# =====================================================================
class AdminAnnouncementCreateRequest(BaseModel):
    title_ar: str = Field(min_length=2, max_length=160)
    title_en: str = Field(default="", max_length=160)
    body_ar: str = Field(default="", max_length=600)
    body_en: str = Field(default="", max_length=600)
    level: Literal["info", "success", "warning", "promo"] = "info"
    is_active: bool = True


class AdminAnnouncementUpdateRequest(BaseModel):
    is_active: bool | None = None
    title_ar: str | None = Field(default=None, max_length=160)
    body_ar: str | None = Field(default=None, max_length=600)


@router.get("/api/admin/announcements")
def admin_list_announcements(
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            "SELECT * FROM announcements ORDER BY created_at DESC LIMIT 50"
        ).fetchall()
    return {
        "announcements": [
            {
                "id": str(r["id"]),
                "title_ar": str(r["title_ar"]),
                "title_en": str(_row_val(r, "title_en", "")),
                "body_ar": str(_row_val(r, "body_ar", "")),
                "body_en": str(_row_val(r, "body_en", "")),
                "level": str(_row_val(r, "level", "info")),
                "is_active": bool(_row_val(r, "is_active", 1)),
                "created_at": str(_row_val(r, "created_at", "")),
            }
            for r in rows
        ]
    }


@router.post("/api/admin/announcements", status_code=201)
def admin_create_announcement(
    payload: AdminAnnouncementCreateRequest,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    aid = str(uuid.uuid4())
    ts = _utcnow_iso()
    with connect() as connection:
        connection.execute(
            """
            INSERT INTO announcements(id, title_ar, title_en, body_ar, body_en, level, is_active, created_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                aid,
                payload.title_ar.strip(),
                (payload.title_en.strip() or payload.title_ar.strip()),
                payload.body_ar.strip(),
                (payload.body_en.strip() or payload.body_ar.strip()),
                payload.level,
                1 if payload.is_active else 0,
                ts,
            ),
        )
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="announcement_created",
        target_type="announcement",
        target_id=aid,
        details=payload.title_ar.strip(),
    )
    return {"id": aid, "created_at": ts}


@router.patch("/api/admin/announcements/{aid}")
def admin_update_announcement(
    aid: str,
    payload: AdminAnnouncementUpdateRequest,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        existing = connection.execute(
            "SELECT * FROM announcements WHERE id = ?", (aid,)
        ).fetchone()
        if existing is None:
            raise HTTPException(status_code=404, detail="Announcement not found")
        next_active = (
            1 if payload.is_active else 0
            if payload.is_active is not None
            else int(_row_val(existing, "is_active", 1))
        )
        next_title = payload.title_ar.strip() if payload.title_ar is not None else str(existing["title_ar"])
        next_body = payload.body_ar.strip() if payload.body_ar is not None else str(_row_val(existing, "body_ar", ""))
        connection.execute(
            "UPDATE announcements SET is_active = ?, title_ar = ?, body_ar = ? WHERE id = ?",
            (next_active, next_title, next_body, aid),
        )
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="announcement_updated",
        target_type="announcement",
        target_id=aid,
        details=f"active={bool(next_active)}",
    )
    return {"updated": True, "id": aid, "is_active": bool(next_active)}


@router.delete("/api/admin/announcements/{aid}")
def admin_delete_announcement(
    aid: str,
    admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        connection.execute("DELETE FROM announcements WHERE id = ?", (aid,))
    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="announcement_deleted",
        target_type="announcement",
        target_id=aid,
    )
    return {"deleted": True, "id": aid}


# =====================================================================
# USAGE & QUOTA TRACKER (#16)
# =====================================================================
@router.get("/api/admin/usage")
def admin_usage_summary(
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    today = _utcnow().strftime("%Y-%m-%d")
    with connect() as connection:
        rows = connection.execute(
            """
            SELECT u.user_id, u.day, u.requests, u.tokens_est, u.uploads_bytes,
                   usr.display_name, usr.email, usr.is_anonymous
            FROM usage_daily u
            LEFT JOIN users usr ON usr.id = u.user_id
            ORDER BY u.day DESC, u.tokens_est DESC
            LIMIT 200
            """
        ).fetchall()
    total_reqs = 0
    total_tokens = 0
    total_uploads = 0
    today_tokens = 0
    today_reqs = 0
    by_user: dict[str, dict[str, Any]] = {}
    for r in rows:
        req = int(_row_val(r, "requests", 0) or 0)
        tok = int(_row_val(r, "tokens_est", 0) or 0)
        up = int(_row_val(r, "uploads_bytes", 0) or 0)
        total_reqs += req
        total_tokens += tok
        total_uploads += up
        if str(_row_val(r, "day", "")) == today:
            today_tokens += tok
            today_reqs += req
        uid = str(r["user_id"])
        entry = by_user.setdefault(
            uid,
            {
                "user_id": uid,
                "name": str(_row_val(r, "display_name", "") or "Guest"),
                "email": str(_row_val(r, "email", "") or ""),
                "is_guest": bool(_row_val(r, "is_anonymous", 0)),
                "requests": 0,
                "tokens_est": 0,
                "uploads_mb": 0.0,
            },
        )
        entry["requests"] += req
        entry["tokens_est"] += tok
        entry["uploads_mb"] = round(entry["uploads_mb"] + up / (1024 * 1024), 2)

    top_users = sorted(by_user.values(), key=lambda x: x["tokens_est"], reverse=True)[:15]
    return {
        "totals": {
            "requests": total_reqs,
            "tokens_est": total_tokens,
            "uploads_mb": round(total_uploads / (1024 * 1024), 2),
            "today_requests": today_reqs,
            "today_tokens_est": today_tokens,
            "guest_daily_quota_tokens": 25000,
            "registered_daily_quota_tokens": 120000,
        },
        "top_users": top_users,
    }


# =====================================================================
# ADMIN AUDIT LOG & CSV EXPORTS (#16)
# =====================================================================
@router.get("/api/admin/audit-logs")
def admin_audit_logs(
    limit: int = Query(default=60, ge=5, le=200),
    _admin: dict[str, Any] = Depends(require_admin),
) -> dict[str, Any]:
    with connect() as connection:
        rows = connection.execute(
            "SELECT * FROM admin_audit_logs ORDER BY created_at DESC LIMIT ?",
            (limit,),
        ).fetchall()
    return {"logs": [_row_dict(r) for r in rows]}


@router.get("/api/admin/export/{kind}.csv")
def admin_export_csv(
    kind: Literal["users", "feedback", "issues", "usage"],
    admin: dict[str, Any] = Depends(require_admin),
) -> Response:
    buf = io.StringIO()
    writer = csv.writer(buf)
    with connect() as connection:
        if kind == "users":
            writer.writerow(["id", "display_name", "email", "is_guest", "is_disabled", "created_at", "last_seen_at"])
            for r in connection.execute("SELECT id, display_name, email, is_anonymous, is_disabled, created_at, last_seen_at FROM users ORDER BY created_at DESC").fetchall():
                writer.writerow([r["id"], _row_val(r, "display_name", ""), _row_val(r, "email", ""), bool(_row_val(r, "is_anonymous", 0)), bool(_row_val(r, "is_disabled", 0)), _row_val(r, "created_at", ""), _row_val(r, "last_seen_at", "")])
        elif kind == "feedback":
            writer.writerow(["id", "user_id", "category", "rating", "status", "comment", "admin_note", "created_at"])
            for r in connection.execute("SELECT id, user_id, category, rating, status, comment, admin_note, created_at FROM user_feedback ORDER BY created_at DESC").fetchall():
                writer.writerow([r["id"], _row_val(r, "user_id", ""), _row_val(r, "category", ""), _row_val(r, "rating", ""), _row_val(r, "status", "new"), _row_val(r, "comment", ""), _row_val(r, "admin_note", ""), _row_val(r, "created_at", "")])
        elif kind == "issues":
            writer.writerow(["id", "level", "source", "route", "status", "message", "created_at"])
            for r in connection.execute("SELECT id, level, source, route, status, message, created_at FROM app_events ORDER BY created_at DESC").fetchall():
                writer.writerow([r["id"], _row_val(r, "level", ""), _row_val(r, "source", ""), _row_val(r, "route", ""), _row_val(r, "status", ""), _row_val(r, "message", ""), _row_val(r, "created_at", "")])
        else:
            writer.writerow(["user_id", "day", "requests", "tokens_est", "uploads_bytes"])
            for r in connection.execute("SELECT user_id, day, requests, tokens_est, uploads_bytes FROM usage_daily ORDER BY day DESC").fetchall():
                writer.writerow([r["user_id"], r["day"], r["requests"], r["tokens_est"], r["uploads_bytes"]])

    log_admin_audit(
        admin_label=str(admin.get("admin_label") or "Admin"),
        action="csv_exported",
        target_type="export",
        target_id=kind,
    )
    csv_bytes = ("\ufeff" + buf.getvalue()).encode("utf-8")
    return Response(
        content=csv_bytes,
        media_type="text/csv; charset=utf-8",
        headers={"Content-Disposition": f'attachment; filename="tobi_{kind}.csv"'},
    )
