"""App settings, read from environment variables or backend/.env.

Never hardcode secrets here. Copy .env.example to .env and fill in real values.
"""

from functools import lru_cache
from typing import Literal

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", env_file_encoding="utf-8", extra="ignore")

    # Database (SQLite file for local dev; Phase 10 switches to Postgres)
    database_url: str = "sqlite:///./data/garden.db"

    # Auth / JWT
    jwt_secret: str = "dev-only-change-me-in-env-file-0123456789abcdef"
    jwt_algorithm: str = "HS256"
    access_token_minutes: int = 30
    refresh_token_days: int = 30

    # AI (used from Phase 3 on). The key only ever lives on the server.
    # Which AI answers: "gemini" (has a free tier) or "claude" (paid per use).
    ai_provider: Literal["gemini", "claude"] = "gemini"
    gemini_api_key: str | None = None
    gemini_model: str = "gemini-3.8-flash"
    gemini_backup_model: str = "gemini-3.5-flash-lite"  # used when the main one is overloaded
    anthropic_api_key: str | None = None
    claude_model: str = "claude-opus-5-5"
    # How hard Claude thinks: low | medium | high | xhigh | max. More effort = better answers,
    # more tokens, slower. Photo analysis needs care; picking plants from a quiz doesn't.
    analysis_effort: str = "medium"
    recommend_effort: str = "low"
    # Prices in US dollars per million tokens, used only to show an estimated cost per call.
    # These are claude-opus-5-5's prices; update them if you change CLAUDE_MODEL.
    claude_input_usd_per_mtok: float = 4.0
    claude_output_usd_per_mtok: float = 20.0

    # Plant photos
    upload_dir: str = "./data/uploads"
    max_upload_mb: int = 15


@lru_cache
def get_settings() -> Settings:
    return Settings()
