"""Request/response shapes for auth and profile endpoints (what the Flutter app sends and receives)."""

from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, ConfigDict, EmailStr, Field, StringConstraints

from app.models import ExperienceLevel

Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
Location = Annotated[str, StringConstraints(strip_whitespace=True, max_length=120)]


class RegisterRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=8, max_length=128)
    name: Name


class LoginRequest(BaseModel):
    email: EmailStr
    password: str = Field(min_length=1, max_length=128)


class RefreshRequest(BaseModel):
    refresh_token: str


class TokenPair(BaseModel):
    access_token: str
    refresh_token: str
    token_type: str = "bearer"


class UserOut(BaseModel):
    model_config = ConfigDict(from_attributes=True)

    id: int
    email: str
    name: str
    location: str | None
    has_pets: bool
    experience_level: ExperienceLevel
    created_at: datetime


class AuthResponse(TokenPair):
    user: UserOut


class UserUpdate(BaseModel):
    """PATCH /me - only the fields sent are changed."""

    name: Name | None = None
    location: Location | None = None
    has_pets: bool | None = None
    experience_level: ExperienceLevel | None = None
