from __future__ import annotations

import threading
import time
import uuid
from collections import deque
from datetime import datetime, timezone
from typing import Any

from .database import connect


def _utcnow_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


class RequestMetricsTracker:
    """Thread-safe rolling metrics for the Tobi Admin Dashboard."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self.started_at_ts: float = time.time()
        self.started_at_iso: str = _utcnow_iso()
        self.total_requests: int = 0
        self.status_2xx: int = 0
        self.status_4xx: int = 0
        self.status_5xx: int = 0
        self._latencies: deque[float] = deque(maxlen=400)
        self._routes: dict[str, dict[str, Any]] = {}

    def record(self, method: str, path: str, status_code: int, duration_ms: float) -> None:
        clean_path = (path or "/").split("?", 1)[0][:90]
        if clean_path.startswith("/admin") or clean_path.startswith("/api/admin"):
            return
        if clean_path in {"/favicon.ico", "/health"}:
            return
        key = f"{method.upper()} {clean_path}"
        with self._lock:
            self.total_requests += 1
            if 200 <= status_code < 400:
                self.status_2xx += 1
            elif 400 <= status_code < 500:
                self.status_4xx += 1
            elif status_code >= 500:
                self.status_5xx += 1
            self._latencies.append(round(duration_ms, 2))
            bucket = self._routes.get(key)
            if bucket is None:
                if len(self._routes) < 120:
                    self._routes[key] = {
                        "route": key,
                        "hits": 1,
                        "errors": 1 if status_code >= 400 else 0,
                        "total_ms": duration_ms,
                    }
            else:
                bucket["hits"] += 1
                if status_code >= 400:
                    bucket["errors"] += 1
                bucket["total_ms"] += duration_ms

    def snapshot(self) -> dict[str, Any]:
        with self._lock:
            samples = list(self._latencies)
            avg_ms = round(sum(samples) / len(samples), 1) if samples else 0.0
            p95_ms = 0.0
            if samples:
                sorted_s = sorted(samples)
                idx = min(len(sorted_s) - 1, int(len(sorted_s) * 0.95))
                p95_ms = round(sorted_s[idx], 1)
            top_routes = sorted(
                (
                    {
                        "route": item["route"],
                        "hits": item["hits"],
                        "errors": item["errors"],
                        "avg_ms": round(item["total_ms"] / max(1, item["hits"]), 1),
                    }
                    for item in self._routes.values()
                ),
                key=lambda x: x["hits"],
                reverse=True,
            )[:10]
            uptime_seconds = int(max(0, time.time() - self.started_at_ts))
            return {
                "started_at": self.started_at_iso,
                "uptime_seconds": uptime_seconds,
                "total_requests": self.total_requests,
                "status_2xx": self.status_2xx,
                "status_4xx": self.status_4xx,
                "status_5xx": self.status_5xx,
                "avg_latency_ms": avg_ms,
                "p95_latency_ms": p95_ms,
                "top_routes": top_routes,
            }


REQUEST_METRICS = RequestMetricsTracker()

_REDACT_MARKERS = ("bearer ", "password", "secret", "api_key", "token=")


def _sanitize_text(text: str, limit: int) -> str:
    cleaned = (text or "").strip()
    lower = cleaned.lower()
    if any(marker in lower for marker in _REDACT_MARKERS):
        return "[Redacted sensitive detail]"[:limit]
    return cleaned[:limit]


def record_app_event(
    *,
    level: str = "error",
    source: str = "backend",
    route: str = "",
    message: str,
    details: str = "",
    user_id: str | None = None,
) -> None:
    """Safely logs an app issue/error into app_events without breaking callers."""
    safe_level = level if level in {"info", "warning", "error"} else "error"
    safe_source = (source or "backend").strip()[:40]
    safe_route = (route or "").strip()[:180]
    safe_message = _sanitize_text(message, 500) or "Unknown issue"
    safe_details = _sanitize_text(details, 4000)
    try:
        with connect() as connection:
            connection.execute(
                """
                INSERT INTO app_events(
                    id, level, source, route, message, details, user_id, status, created_at
                )
                VALUES (?, ?, ?, ?, ?, ?, ?, 'open', ?)
                """,
                (
                    str(uuid.uuid4()),
                    safe_level,
                    safe_source,
                    safe_route,
                    safe_message,
                    safe_details,
                    user_id,
                    _utcnow_iso(),
                ),
            )
    except Exception:
        # Telemetry must never disrupt user traffic.
        pass


_ALERT_THROTTLE: dict[str, float] = {}


def record_usage(
    *,
    user_id: str | None,
    requests: int = 0,
    tokens_est: int = 0,
    uploads_bytes: int = 0,
) -> None:
    """Safely accumulates per-user daily usage metrics for Admin Quota Tracker."""
    if not user_id:
        return
    day = datetime.now(timezone.utc).strftime("%Y-%m-%d")
    try:
        with connect() as connection:
            existing = connection.execute(
                "SELECT id FROM usage_daily WHERE user_id = ? AND day = ?",
                (user_id, day),
            ).fetchone()
            if existing is None:
                connection.execute(
                    """
                    INSERT INTO usage_daily(id, user_id, day, requests, tokens_est, uploads_bytes)
                    VALUES (?, ?, ?, ?, ?, ?)
                    """,
                    (str(uuid.uuid4()), user_id, day, requests, tokens_est, uploads_bytes),
                )
            else:
                connection.execute(
                    """
                    UPDATE usage_daily
                    SET requests = requests + ?,
                        tokens_est = tokens_est + ?,
                        uploads_bytes = uploads_bytes + ?
                    WHERE user_id = ? AND day = ?
                    """,
                    (requests, tokens_est, uploads_bytes, user_id, day),
                )
    except Exception:
        pass


def log_admin_audit(
    *,
    admin_label: str,
    action: str,
    target_type: str = "",
    target_id: str = "",
    details: str = "",
) -> None:
    """Records an immutable audit trail entry for every admin mutation."""
    try:
        with connect() as connection:
            connection.execute(
                """
                INSERT INTO admin_audit_logs(id, admin_label, action, target_type, target_id, details, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                """,
                (
                    str(uuid.uuid4()),
                    (admin_label or "Admin")[:80],
                    (action or "action")[:80],
                    (target_type or "")[:40],
                    (target_id or "")[:120],
                    _sanitize_text(details, 500),
                    _utcnow_iso(),
                ),
            )
    except Exception:
        pass


async def maybe_send_admin_alert(
    *,
    alert_key: str,
    subject: str,
    body: str,
) -> bool:
    """Best-effort throttled alert to the owner via configured Email/WhatsApp channels."""
    now_mono = time.monotonic()
    last = _ALERT_THROTTLE.get(alert_key, 0.0)
    if now_mono - last < 300.0:  # At most once per 5 min per alert key
        return False
    _ALERT_THROTTLE[alert_key] = now_mono
    try:
        from . import config as app_config
        from .email_sender import has_email_delivery_configured, send_transactional_email

        cfg = app_config.settings
        if not has_email_delivery_configured(cfg):
            return False
        sent, _ = await send_transactional_email(
            cfg,
            recipient=cfg.feedback_notify_email,
            subject=f"[Tobi Alert] {subject[:120]}",
            text_body=body[:2500],
            html_body=f"<pre style='font-family:sans-serif;white-space:pre-wrap'>{body[:2500]}</pre>",
        )
        return bool(sent)
    except Exception:
        return False

