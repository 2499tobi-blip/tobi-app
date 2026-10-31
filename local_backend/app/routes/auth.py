from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException

from ..auth import (
    AnonymousRequest,
    LoginRequest,
    PasswordResetRequest,
    RegisterRequest,
    anonymous_login,
    current_user,
    login,
    public_user,
    register,
)

router = APIRouter(prefix="/auth", tags=["auth"])


@router.post("/register", status_code=201)
def create_account(request: RegisterRequest) -> dict[str, Any]:
    return register(request.email, request.password, request.display_name)


@router.post("/login")
def sign_in(request: LoginRequest) -> dict[str, Any]:
    return login(request.email, request.password)


@router.post("/guest")
@router.post("/anonymous", include_in_schema=False)
def guest_sign_in(request: AnonymousRequest) -> dict[str, Any]:
    return anonymous_login(request.device_id)


@router.post("/password-reset")
def password_reset(request: PasswordResetRequest) -> dict[str, Any]:
    del request
    raise HTTPException(
        status_code=501,
        detail={
            "supported": False,
            "message": "Password reset is unavailable: email delivery is not configured.",
        },
    )


@router.get("/me")
def me(user: dict[str, Any] = Depends(current_user)) -> dict[str, Any]:
    return {"user": public_user(user)}
