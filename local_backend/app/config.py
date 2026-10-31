from __future__ import annotations

import ipaddress
import os
from dataclasses import dataclass
from pathlib import Path
from urllib.parse import urlparse

from dotenv import load_dotenv

load_dotenv(Path(__file__).resolve().parents[1] / ".env")


def _local_url(value: str, name: str) -> str:
    parsed = urlparse(value)
    if parsed.scheme not in {"http", "https"} or not parsed.hostname:
        raise ValueError(f"{name} must be an HTTP(S) URL on the local machine")
    try:
        local_host = parsed.hostname.lower() == "localhost" or ipaddress.ip_address(
            parsed.hostname
        ).is_loopback
    except ValueError:
        local_host = False
    if not local_host or parsed.username or parsed.password:
        raise ValueError(f"{name} must point to loopback; cloud URLs are not allowed")
    return value.rstrip("/")


def _env_bool(name: str, default: bool) -> bool:
    value = os.getenv(name)
    if value is None:
        return default
    normalized = value.strip().lower()
    if normalized in {"1", "true", "yes", "on"}:
        return True
    if normalized in {"0", "false", "no", "off"}:
        return False
    raise ValueError(f"{name} must be a boolean value")


@dataclass(frozen=True)
class Settings:
    data_dir: Path
    database_path: Path
    database_url: str | None
    chat_provider: str
    groq_api_key: str | None
    groq_model: str
    groq_timeout_seconds: float
    ollama_base_url: str
    ollama_coder_model: str
    ollama_general_model: str
    ollama_embed_model: str
    ollama_timeout_seconds: float
    comfyui_base_url: str
    whisper_model_path: Path | None
    rembg_model_path: Path | None
    max_image_bytes: int
    max_video_bytes: int
    max_audio_bytes: int
    max_pdf_bytes: int
    cors_allow_origins: tuple[str, ...]
    enable_local_tools: bool
    enable_file_tools: bool

    @classmethod
    def from_env(cls) -> Settings:
        data_dir = Path(
            os.getenv(
                "LOCAL_BACKEND_DATA_DIR",
                str(Path.home() / ".local" / "share" / "tobi-local-backend"),
            )
        ).expanduser()
        db_path = Path(
            os.getenv("LOCAL_BACKEND_DATABASE", str(data_dir / "backend.sqlite3"))
        ).expanduser()
        database_url = os.getenv("DATABASE_URL", "").strip() or None
        if database_url and not database_url.lower().startswith(
            ("postgres://", "postgresql://")
        ):
            raise ValueError("DATABASE_URL must be a PostgreSQL connection URL")
        if database_url and "[YOUR-PASSWORD]" in database_url:
            raise ValueError(
                "Replace [YOUR-PASSWORD] in DATABASE_URL with the Supabase database password"
            )
        enable_local_tools = _env_bool("TOBI_ENABLE_LOCAL_TOOLS", True)
        enable_file_tools = _env_bool("TOBI_ENABLE_FILE_TOOLS", False)
        if not enable_local_tools and not database_url:
            raise ValueError(
                "DATABASE_URL is required when TOBI_ENABLE_LOCAL_TOOLS is false"
            )
        if enable_file_tools and not database_url:
            raise ValueError("DATABASE_URL is required when TOBI_ENABLE_FILE_TOOLS is true")
        whisper_path = os.getenv("FASTER_WHISPER_MODEL_PATH")
        rembg_path = os.getenv("REMBG_MODEL_PATH")
        chat_provider = os.getenv("TOBI_CHAT_PROVIDER", "groq").strip().lower()
        if chat_provider not in {"groq", "ollama"}:
            raise ValueError("TOBI_CHAT_PROVIDER must be 'groq' or 'ollama'")
        return cls(
            data_dir=data_dir,
            database_path=db_path,
            database_url=database_url,
            chat_provider=chat_provider,
            groq_api_key=os.getenv("GROQ_API_KEY"),
            groq_model=os.getenv("GROQ_MODEL", "openai/gpt-oss-120b"),
            groq_timeout_seconds=float(os.getenv("GROQ_TIMEOUT_SECONDS", "60")),
            ollama_base_url=_local_url(
                os.getenv("OLLAMA_BASE_URL", "http://127.0.0.1:11434"),
                "OLLAMA_BASE_URL",
            ),
            ollama_coder_model=os.getenv("OLLAMA_CODER_MODEL", "qwen3:4b"),
            ollama_general_model=os.getenv("OLLAMA_GENERAL_MODEL", "qwen3:4b"),
            ollama_embed_model=os.getenv("OLLAMA_EMBED_MODEL", "nomic-embed-text"),
            ollama_timeout_seconds=float(os.getenv("OLLAMA_TIMEOUT_SECONDS", "300")),
            comfyui_base_url=_local_url(
                os.getenv("COMFYUI_BASE_URL", "http://127.0.0.1:8188"),
                "COMFYUI_BASE_URL",
            ),
            whisper_model_path=Path(whisper_path).expanduser() if whisper_path else None,
            rembg_model_path=Path(rembg_path).expanduser() if rembg_path else None,
            max_image_bytes=8 * 1024 * 1024,
            max_video_bytes=50 * 1024 * 1024,
            max_audio_bytes=25 * 1024 * 1024,
            max_pdf_bytes=15 * 1024 * 1024,
            cors_allow_origins=tuple(
                item.strip()
                for item in os.getenv("CORS_ALLOW_ORIGINS", "").split(",")
                if item.strip()
            ),
            enable_local_tools=enable_local_tools,
            enable_file_tools=enable_file_tools,
        )


settings = Settings.from_env()
