from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, File, Query, Request, UploadFile

from .. import config as app_config
from ..auth import (
    AnonymousRequest,
    ChangePasswordRequest,
    LoginRequest,
    PasswordResetConfirmRequest,
    PasswordResetRequest,
    ProfileUpdateRequest,
    RegisterRequest,
    SendOtpRequest,
    anonymous_login,
    change_password,
    confirm_password_reset,
    current_session,
    current_user,
    list_sessions,
    login,
    process_profile_avatar_bytes,
    public_user,
    register,
    request_email_otp,
    revoke_sessions,
    update_profile,
)
from ..email_sender import has_email_delivery_configured
from ..feedback_notifier import has_whatsapp_auto_configured
from ..validation import read_upload

router = APIRouter(prefix="/auth", tags=["auth"])
_AVATAR_EXTENSIONS = {".jpg", ".jpeg", ".png", ".webp", ".bmp", ".gif"}
_MAX_AVATAR_BYTES = 8 * 1024 * 1024


def _agent_from(request: Request) -> str:
    return (request.headers.get("user-agent") or "").strip()[:180]


@router.get("/capabilities")
def auth_capabilities() -> dict[str, Any]:
    cfg = app_config.settings
    email_ready = has_email_delivery_configured(cfg)
    return {
        "otp_email_enabled": email_ready,
        "password_reset_enabled": email_ready,
        "whatsapp_auto_enabled": has_whatsapp_auto_configured(cfg),
        "database_mode": "postgresql" if cfg.database_url else "sqlite",
        "public_links_enabled": bool((cfg.public_base_url or "").strip()),
    }


@router.post("/send-otp")
async def send_otp(request: SendOtpRequest) -> dict[str, Any]:
    return await request_email_otp(request.email, purpose=request.purpose)


@router.post("/register", status_code=201)
def create_account(request: RegisterRequest, http_request: Request) -> dict[str, Any]:
    return register(
        request.email,
        request.password,
        request.display_name,
        otp_code=request.otp_code,
        user_agent=_agent_from(http_request),
    )


@router.post("/login")
def sign_in(request: LoginRequest, http_request: Request) -> dict[str, Any]:
    return login(
        request.email,
        request.password,
        user_agent=_agent_from(http_request),
    )


@router.post("/guest")
@router.post("/anonymous", include_in_schema=False)
def guest_sign_in(request: AnonymousRequest, http_request: Request) -> dict[str, Any]:
    return anonymous_login(request.device_id, user_agent=_agent_from(http_request))


@router.post("/password-reset")
async def password_reset(request: PasswordResetRequest) -> dict[str, Any]:
    return await request_email_otp(request.email, purpose="reset")


@router.post("/password-reset/confirm")
def password_reset_confirm(
    request: PasswordResetConfirmRequest, http_request: Request
) -> dict[str, Any]:
    return confirm_password_reset(
        request.email,
        request.code,
        request.new_password,
        user_agent=_agent_from(http_request),
    )


@router.post("/change-password")
def change_user_password(
    request: ChangePasswordRequest,
    session: tuple[dict[str, Any], str] = Depends(current_session),
) -> dict[str, Any]:
    user, token_hash = session
    return change_password(
        user,
        current_token_hash=token_hash,
        current_password=request.current_password,
        new_password=request.new_password,
        revoke_other_sessions=request.revoke_other_sessions,
    )


@router.get("/sessions")
def get_active_sessions(
    session: tuple[dict[str, Any], str] = Depends(current_session),
) -> dict[str, Any]:
    user, token_hash = session
    return {"sessions": list_sessions(user["id"], token_hash)}


@router.delete("/sessions")
def delete_sessions(
    keep_current: bool = Query(default=False),
    session: tuple[dict[str, Any], str] = Depends(current_session),
) -> dict[str, Any]:
    user, token_hash = session
    revoked = revoke_sessions(user["id"], token_hash, keep_current=keep_current)
    return {"revoked": revoked, "keep_current": keep_current}


@router.delete("/sessions/{session_id}")
def delete_specific_session(
    session_id: str,
    session: tuple[dict[str, Any], str] = Depends(current_session),
) -> dict[str, Any]:
    user, token_hash = session
    revoked = revoke_sessions(user["id"], token_hash, session_id=session_id)
    return {"revoked": revoked, "session_id": session_id}


@router.get("/me")
def me(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    return {"user": public_user(user)}


@router.patch("/profile")
@router.post("/profile", include_in_schema=False)
def edit_profile(
    request: ProfileUpdateRequest,
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    return update_profile(
        user["id"],
        display_name=request.display_name,
        clear_avatar=request.clear_avatar,
    )


@router.post("/profile/avatar")
async def upload_profile_avatar(
    file: UploadFile = File(...),
    user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    data, _ = await read_upload(
        file, allowed_extensions=_AVATAR_EXTENSIONS, max_bytes=_MAX_AVATAR_BYTES
    )
    avatar_uri = process_profile_avatar_bytes(data)
    return update_profile(user["id"], avatar_data=avatar_uri)
