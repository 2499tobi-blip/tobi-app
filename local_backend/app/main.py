from __future__ import annotations

from contextlib import asynccontextmanager

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware

from .config import settings
from .config import Settings
from .database import initialize_database
from .routes import auth, chat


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
            allow_methods=["GET", "POST", "OPTIONS"],
            allow_headers=["Authorization", "Content-Type"],
        )

    application.include_router(auth.router)
    application.include_router(chat.router)
    if config.enable_file_tools:
        from .routes import documents, images

        application.include_router(images.utility_router)
        application.include_router(documents.router)
    if config.enable_local_tools:
        from .routes import audio, images, pdf

        if not config.enable_file_tools:
            application.include_router(images.utility_router)
        application.include_router(images.router)
        application.include_router(pdf.router)
        application.include_router(audio.router)
    if config.enable_file_tools or config.enable_local_tools:
        from .routes import video

        application.include_router(video.router)

    @application.get("/health")
    def health() -> dict[str, str]:
        return {"status": "ok", "service": "tobi-backend"}

    return application


app = create_app()
