"""FastAPI dependencies: `CurrentUser` protects any endpoint that needs a logged-in user."""

from typing import Annotated

from fastapi import Depends, HTTPException, status
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlmodel import Session

from app.auth.security import InvalidTokenError, decode_token
from app.db import get_session
from app.models import User

SessionDep = Annotated[Session, Depends(get_session)]

# auto_error=False so we return our own 401 (with WWW-Authenticate) instead of FastAPI's default 403.
_bearer = HTTPBearer(auto_error=False, description="Paste the access_token from /auth/login")


def get_current_user(
    session: SessionDep,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer)],
) -> User:
    unauthorized = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Not authenticated",
        headers={"WWW-Authenticate": "Bearer"},
    )
    if credentials is None:
        raise unauthorized
    try:
        user_id = decode_token(credentials.credentials, "access")
    except InvalidTokenError:
        raise unauthorized from None

    user = session.get(User, user_id)
    if user is None:  # e.g. the account was deleted but an old token is still around
        raise unauthorized
    return user


CurrentUser = Annotated[User, Depends(get_current_user)]
