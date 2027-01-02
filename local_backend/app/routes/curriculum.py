from __future__ import annotations

import html as htmllib
import re
from typing import Any

import httpx
from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import FileResponse, StreamingResponse

from ..curriculum_store import (
    get_curriculum_item,
    get_curriculum_item_excerpts,
    get_sudan_full_catalog,
    get_sudan_primary_catalog,
    get_sudan_secondary_catalog,
    resolve_local_pdf_path,
)

router = APIRouter(prefix="/curriculum", tags=["curriculum"])


@router.get("/sudan/primary")
def list_sudan_primary(
    grade: int | None = Query(default=None, ge=1, le=9),
    subject: str | None = Query(default=None, max_length=60),
    kind: str | None = Query(default=None, max_length=30),
    q: str | None = Query(default=None, max_length=120),
) -> dict[str, Any]:
    """Returns the structured Sudanese Primary & Basic (Grades 1-9) curriculum catalog."""
    return get_sudan_primary_catalog(
        grade=grade,
        subject_id=subject,
        kind=kind,
        q=q,
    )


@router.get("/sudan/secondary")
def list_sudan_secondary(
    grade: int | None = Query(default=None, ge=10, le=14),
    subject: str | None = Query(default=None, max_length=60),
    kind: str | None = Query(default=None, max_length=30),
    q: str | None = Query(default=None, max_length=120),
) -> dict[str, Any]:
    """Returns the structured Sudanese Secondary (Grades 1-3 Secondary + Certificate) catalog."""
    return get_sudan_secondary_catalog(
        grade=grade,
        subject_id=subject,
        kind=kind,
        q=q,
    )


@router.get("/sudan/catalog")
def list_sudan_catalog(
    stage: str = Query(default="all", pattern="^(all|primary|secondary)$"),
    grade: int | None = Query(default=None, ge=1, le=14),
    subject: str | None = Query(default=None, max_length=60),
    kind: str | None = Query(default=None, max_length=30),
    q: str | None = Query(default=None, max_length=120),
) -> dict[str, Any]:
    """Returns the unified stage-sorted Sudanese curriculum catalog (primary + secondary)."""
    return get_sudan_full_catalog(
        stage=stage,
        grade=grade,
        subject_id=subject,
        kind=kind,
        q=q,
    )


@router.get("/sudan/items/{item_id}")
@router.get("/sudan/primary/items/{item_id}")
def get_sudan_primary_item(item_id: str) -> dict[str, Any]:
    item = get_curriculum_item(item_id)
    if item is None:
        raise HTTPException(status_code=404, detail="Curriculum item not found.")
    return {
        "item": item,
        "excerpts": get_curriculum_item_excerpts(item_id, limit=2),
    }


@router.get("/sudan/items/{item_id}/pdf")
@router.get("/sudan/primary/items/{item_id}/pdf")
async def stream_sudan_primary_pdf(item_id: str):
    """Serves a cataloged Sudanese Primary PDF (local disk if synced, else proxied by catalog ID)."""
    item = get_curriculum_item(item_id)
    if item is None:
        raise HTTPException(status_code=404, detail="Curriculum item not found.")

    safe_name = f"{item['id']}.pdf"
    local_path = resolve_local_pdf_path(item_id)
    if local_path is not None:
        return FileResponse(
            local_path,
            media_type="application/pdf",
            filename=safe_name,
            headers={"Content-Disposition": f'inline; filename="{safe_name}"'},
        )

    download_url = str(item.get("download_url") or "").strip()
    if not download_url.startswith(("https://", "http://")):
        raise HTTPException(status_code=404, detail="PDF download link unavailable.")

    async def _fetch_remote_pdf():
        async with httpx.AsyncClient(
            follow_redirects=True,
            timeout=60.0,
            headers={"User-Agent": "Mozilla/5.0"},
        ) as client:
            resp = await client.get(download_url)
            if resp.status_code != 200:
                raise HTTPException(
                    status_code=502,
                    detail="Failed to retrieve PDF from upstream curriculum source.",
                )
            content = resp.content
            if not content.startswith(b"%PDF") and b"confirm=" in content:
                html_text = content.decode("utf-8", errors="ignore")
                action_m = re.search(
                    r'<form[^>]*action=["\']([^"\']+)["\']', html_text, re.I
                )
                if action_m:
                    action_url = htmllib.unescape(action_m.group(1))
                    params = dict(
                        re.findall(
                            r'<input[^>]*name=["\']([^"\']+)["\'][^>]*value=["\']([^"\']*)["\']',
                            html_text,
                            re.I,
                        )
                    )
                    if params:
                        resp2 = await client.get(action_url, params=params)
                        if resp2.status_code == 200 and resp2.content.startswith(b"%PDF"):
                            content = resp2.content
            if not content.startswith(b"%PDF"):
                raise HTTPException(
                    status_code=502,
                    detail="Upstream response was not a valid PDF document.",
                )
            yield content

    return StreamingResponse(
        _fetch_remote_pdf(),
        media_type="application/pdf",
        headers={"Content-Disposition": f'inline; filename="{safe_name}"'},
    )
