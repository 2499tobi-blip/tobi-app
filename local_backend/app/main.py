from __future__ import annotations

import time
import traceback
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from .config import Settings, settings
from .database import initialize_database
from .email_sender import has_email_delivery_configured
from .feedback_notifier import has_whatsapp_auto_configured
from .routes import admin, auth, chat, curriculum, features, speech, super_tools, tutor
from .telemetry import REQUEST_METRICS, maybe_send_admin_alert, record_app_event


@asynccontextmanager
async def lifespan(_app: FastAPI):
    initialize_database()
    settings.data_dir.mkdir(parents=True, exist_ok=True)
    yield


def create_app(config: Settings = settings) -> FastAPI:
    application = FastAPI(
        title="Tobi Backend",
        description="Tobi chat and account service.",
        version="1.0.0",
        lifespan=lifespan,
    )
    if config.cors_allow_origins:
        application.add_middleware(
            CORSMiddleware,
            allow_origins=list(config.cors_allow_origins),
            allow_credentials=True,
            allow_methods=["GET", "POST", "PATCH", "PUT", "DELETE", "OPTIONS"],
            allow_headers=["Authorization", "Content-Type"],
            expose_headers=[
                "Content-Disposition",
                "X-Edit-Summary-B64",
                "X-Image-Width",
                "X-Image-Height",
            ],
        )

    @application.middleware("http")
    async def telemetry_middleware(request: Request, call_next):
        started = time.perf_counter()
        try:
            response = await call_next(request)
        except Exception as exc:
            duration_ms = (time.perf_counter() - started) * 1000.0
            REQUEST_METRICS.record(request.method, request.url.path, 500, duration_ms)
            record_app_event(
                level="error",
                source="backend",
                route=f"{request.method} {request.url.path}",
                message=f"{type(exc).__name__}: {exc}",
                details=traceback.format_exc(limit=8),
            )
            try:
                await maybe_send_admin_alert(
                    alert_key=f"500:{request.url.path}",
                    subject=f"Server 500 on {request.method} {request.url.path}",
                    body=f"{type(exc).__name__}: {exc}",
                )
            except Exception:
                pass
            return JSONResponse(
                status_code=500,
                content={"detail": "Internal server error"},
            )
        duration_ms = (time.perf_counter() - started) * 1000.0
        REQUEST_METRICS.record(
            request.method, request.url.path, response.status_code, duration_ms
        )
        if (
            response.status_code >= 500
            and not request.url.path.startswith("/api/admin")
        ):
            record_app_event(
                level="error",
                source="backend",
                route=f"{request.method} {request.url.path}",
                message=f"HTTP {response.status_code} response",
            )
        elif (
            response.status_code in {400, 404, 413, 415, 422, 429}
            and request.url.path.startswith(("/tutor", "/documents", "/images", "/video", "/audio"))
        ):
            record_app_event(
                level="warning",
                source="api",
                route=f"{request.method} {request.url.path}",
                message=f"HTTP {response.status_code} on media/tutor route",
            )
        return response

    application.include_router(admin.router)
    application.include_router(auth.router)
    application.include_router(chat.router)
    application.include_router(features.router)
    application.include_router(super_tools.router)
    application.include_router(speech.router)
    application.include_router(tutor.router)
    application.include_router(curriculum.router)
    if config.enable_file_tools:
        from .routes import images

        application.include_router(images.utility_router)
    if config.enable_local_tools:
        from .routes import actions, images, pdf

        if not config.enable_file_tools:
            application.include_router(images.utility_router)
        application.include_router(images.router)
        application.include_router(pdf.router)
        application.include_router(actions.router)
    if config.enable_file_tools or config.enable_local_tools:
        from .routes import audio, documents, media_ai, video

        application.include_router(audio.router)
        application.include_router(documents.router)
        application.include_router(video.router)
        application.include_router(media_ai.router)

    @application.get("/health")
    def health() -> dict[str, object]:
        email_ready = has_email_delivery_configured(config)
        return {
            "status": "ok",
            "service": "tobi-backend",
            "chat_provider": config.chat_provider,
            "database_mode": "postgresql" if config.database_url else "sqlite",
            "email_delivery_enabled": email_ready,
            "whatsapp_auto_enabled": has_whatsapp_auto_configured(config),
            "public_links_enabled": bool((config.public_base_url or "").strip()),
        }

    @application.head("/health", include_in_schema=False)
    def health_head() -> dict[str, object]:
        return health()

    return application


app = create_app()
