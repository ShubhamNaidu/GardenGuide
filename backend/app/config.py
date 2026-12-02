"""App settings, read from environment variables or backend/.env.

Never hardcode secrets here. Copy .env.example to .env and fill in real values.
"""

from functools import lru_cache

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
    anthropic_api_key: str | None = None
    claude_model: str = "claude-opus-5-5"


@lru_cache
def get_settings() -> Settings:
    return Settings()
