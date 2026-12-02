"""Database tables. Phase 1 only needs users; plants, tasks, analyses and chats arrive in later phases."""

from datetime import UTC, datetime
from enum import StrEnum

from sqlmodel import Field, SQLModel


def utcnow() -> datetime:
    return datetime.now(UTC)


class ExperienceLevel(StrEnum):
    beginner = "beginner"
    intermediate = "intermediate"
    expert = "expert"


class User(SQLModel, table=True):
    id: int | None = Field(default=None, primary_key=True)
    email: str = Field(index=True, unique=True, max_length=254)
    # We store only a slow, salted hash (Argon2) - never the password itself.
    password_hash: str
    name: str = Field(max_length=80)
    # Profile details the AI uses later for advice (climate, pets, experience).
    location: str | None = Field(default=None, max_length=120)
    has_pets: bool = False
    experience_level: ExperienceLevel = ExperienceLevel.beginner
    created_at: datetime = Field(default_factory=utcnow)
