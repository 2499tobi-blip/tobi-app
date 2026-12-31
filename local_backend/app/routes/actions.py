from __future__ import annotations

from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from ..app_launcher import launch_safe_windows_target
from ..auth import current_user

router = APIRouter(prefix="/actions", tags=["actions"])


class OpenLocalAppRequest(BaseModel):
    target: str = Field(min_length=1, max_length=120)


@router.post("/open-local-app")
def open_local_app(
    request: OpenLocalAppRequest,
    _user: dict[str, Any] = Depends(current_user),
) -> dict[str, Any]:
    """Safely opens an allowlisted Windows utility or verified Start Menu shortcut."""
    try:
        opened, message = launch_safe_windows_target(request.target)
    except OSError as exc:
        raise HTTPException(
            status_code=500, detail=f"تعذّر فتح التطبيق محلياً: {exc}"
        ) from exc
    return {
        "opened": opened,
        "target": request.target,
        "message": message,
    }
