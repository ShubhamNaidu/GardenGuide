"""Password hashing and JWT creation/validation.

Two kinds of token:
- access token: short-lived (30 min), sent on every API call as `Authorization: Bearer <token>`.
- refresh token: long-lived (30 days), only used to get a new token pair when the access token expires.
Each token carries a "type" claim so a refresh token can't be used as an access token (and vice versa).
"""

from datetime import UTC, datetime, timedelta
from functools import lru_cache
from typing import Literal

import jwt
from pwdlib import PasswordHash

from app.config import get_settings

TokenType = Literal["access", "refresh"]

# Argon2 - a deliberately slow, salted hash, so a leaked DB doesn't leak passwords.
_password_hash = PasswordHash.recommended()


class InvalidTokenError(Exception):
    """The token is malformed, expired, tampered with, or of the wrong type."""


def hash_password(password: str) -> str:
    return _password_hash.hash(password)


def verify_password(password: str, password_hash: str) -> bool:
    return _password_hash.verify(password, password_hash)


@lru_cache
def _dummy_hash() -> str:
    return _password_hash.hash("not-a-real-password")


def burn_password_check_time(password: str) -> None:
    """Run a hash check even when the email doesn't exist, so response time doesn't reveal which emails are registered."""
    _password_hash.verify(password, _dummy_hash())


def create_token(user_id: int, token_type: TokenType) -> str:
    settings = get_settings()
    now = datetime.now(UTC)
    lifetime = (
        timedelta(minutes=settings.access_token_minutes)
        if token_type == "access"
        else timedelta(days=settings.refresh_token_days)
    )
    payload = {"sub": str(user_id), "type": token_type, "iat": now, "exp": now + lifetime}
    return jwt.encode(payload, settings.jwt_secret, algorithm=settings.jwt_algorithm)


def decode_token(token: str, expected_type: TokenType) -> int:
    """Validate a token and return the user id inside it."""
    settings = get_settings()
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["exp", "iat", "sub", "type"]},
        )
    except jwt.PyJWTError as exc:
        raise InvalidTokenError(str(exc)) from exc

    if payload["type"] != expected_type:
        raise InvalidTokenError(f"expected a {expected_type} token")
    try:
        return int(payload["sub"])
    except (TypeError, ValueError) as exc:
        raise InvalidTokenError("bad subject") from exc
