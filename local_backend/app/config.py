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
    feedback_notify_email: str = "2499tobi@gmail.com"
    feedback_whatsapp_number: str = "249909520542"
    smtp_host: str = "smtp.gmail.com"
    smtp_port: int = 587
    smtp_username: str = "2499tobi@gmail.com"
    smtp_password: str | None = None
    smtp_from_email: str = "2499tobi@gmail.com"
    smtp_use_tls: bool = True
    resend_api_key: str | None = None
    resend_from_email: str = "Tobi AI <onboarding@resend.dev>"
    callmebot_whatsapp_apikey: str | None = None
    feedback_whatsapp_webhook_url: str | None = None
    public_logo_url: str | None = None
    public_base_url: str | None = None
    whatsapp_cloud_token: str | None = None
    whatsapp_phone_number_id: str | None = None
    ultramsg_instance_id: str | None = None
    ultramsg_token: str | None = None
    green_api_id: str | None = None
    green_api_token: str | None = None
    admin_password: str | None = None
    admin_emails: tuple[str, ...] = ()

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
        feedback_notify_email = os.getenv(
            "FEEDBACK_NOTIFY_EMAIL", "2499tobi@gmail.com"
        ).strip()
        feedback_whatsapp_number = "".join(
            ch
            for ch in os.getenv("FEEDBACK_WHATSAPP_NUMBER", "249909520542")
            if ch.isdigit()
        )
        smtp_username = (
            os.getenv("SMTP_USERNAME")
            or os.getenv("SMTP_USER")
            or feedback_notify_email
        ).strip()
        raw_smtp_pw = (os.getenv("SMTP_PASSWORD") or "").strip()
        if (
            raw_smtp_pw
            and len(raw_smtp_pw) == 19
            and raw_smtp_pw.count(" ") == 3
            and all(len(part) == 4 and part.isalpha() for part in raw_smtp_pw.split(" "))
        ):
            raw_smtp_pw = raw_smtp_pw.replace(" ", "")
        smtp_password = raw_smtp_pw or None
        smtp_from_email = (
            os.getenv("SMTP_FROM_EMAIL") or smtp_username or feedback_notify_email
        ).strip()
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
            max_image_bytes=15 * 1024 * 1024,
            max_video_bytes=80 * 1024 * 1024,
            max_audio_bytes=25 * 1024 * 1024,
            max_pdf_bytes=25 * 1024 * 1024,
            cors_allow_origins=tuple(
                item.strip()
                for item in os.getenv("CORS_ALLOW_ORIGINS", "").split(",")
                if item.strip()
            ),
            enable_local_tools=enable_local_tools,
            enable_file_tools=enable_file_tools,
            feedback_notify_email=feedback_notify_email,
            feedback_whatsapp_number=feedback_whatsapp_number,
            smtp_host=os.getenv("SMTP_HOST", "smtp.gmail.com").strip(),
            smtp_port=int(os.getenv("SMTP_PORT", "587")),
            smtp_username=smtp_username,
            smtp_password=smtp_password,
            smtp_from_email=smtp_from_email,
            smtp_use_tls=_env_bool("SMTP_USE_TLS", True),
            resend_api_key=(os.getenv("RESEND_API_KEY") or "").strip() or None,
            resend_from_email=(
                os.getenv("RESEND_FROM_EMAIL") or "Tobi AI <onboarding@resend.dev>"
            ).strip(),
            callmebot_whatsapp_apikey=(
                os.getenv("CALLMEBOT_WHATSAPP_APIKEY") or ""
            ).strip()
            or None,
            feedback_whatsapp_webhook_url=(
                os.getenv("FEEDBACK_WHATSAPP_WEBHOOK_URL") or ""
            ).strip()
            or None,
            public_logo_url=(
                os.getenv("TOBI_PUBLIC_LOGO_URL")
                or os.getenv("FEEDBACK_LOGO_URL")
                or ""
            ).strip()
            or None,
            public_base_url=(
                os.getenv("TOBI_PUBLIC_BASE_URL") or ""
            ).strip().rstrip("/")
            or None,
            whatsapp_cloud_token=(
                os.getenv("WHATSAPP_CLOUD_TOKEN") or ""
            ).strip()
            or None,
            whatsapp_phone_number_id=(
                os.getenv("WHATSAPP_PHONE_NUMBER_ID") or ""
            ).strip()
            or None,
            ultramsg_instance_id=(
                os.getenv("ULTRAMSG_INSTANCE_ID") or ""
            ).strip()
            or None,
            ultramsg_token=(os.getenv("ULTRAMSG_TOKEN") or "").strip() or None,
            green_api_id=(os.getenv("GREEN_API_ID") or "").strip() or None,
            green_api_token=(os.getenv("GREEN_API_TOKEN") or "").strip() or None,
            admin_password=(os.getenv("TOBI_ADMIN_PASSWORD") or "").strip() or None,
            admin_emails=tuple(
                item.strip().lower()
                for item in os.getenv("TOBI_ADMIN_EMAILS", "").split(",")
                if item.strip()
            ),
        )


settings = Settings.from_env()
