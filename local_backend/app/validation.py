from __future__ import annotations

from pathlib import PurePath
from typing import Iterable

from fastapi import HTTPException, UploadFile


async def read_upload(
    upload: UploadFile,
    *,
    allowed_extensions: Iterable[str] | None,
    max_bytes: int,
) -> tuple[bytes, str]:
    filename = upload.filename or ""
    extension = PurePath(filename).suffix.lower()
    if allowed_extensions is not None:
        allowed = {item.lower() for item in allowed_extensions}
        if extension not in allowed:
            raise HTTPException(
                status_code=415,
                detail=f"Unsupported file extension. Allowed: {', '.join(sorted(allowed))}",
            )
    data = await upload.read(max_bytes + 1)
    if not data:
        raise HTTPException(status_code=422, detail="Uploaded file is empty")
    if len(data) > max_bytes:
        raise HTTPException(status_code=413, detail=f"File exceeds the {max_bytes}-byte limit")
    return data, extension
