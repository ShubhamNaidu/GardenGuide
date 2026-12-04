"""POST /auth/register, /auth/login, /auth/refresh."""

from fastapi import APIRouter, HTTPException, status
from sqlalchemy.exc import IntegrityError
from sqlmodel import select

from app.auth.deps import SessionDep
from app.auth.schemas import (
    AuthResponse,
    LoginRequest,
    RefreshRequest,
    RegisterRequest,
    TokenPair,
    UserOut,
)
from app.auth.security import (
    InvalidTokenError,
    burn_password_check_time,
    create_token,
    decode_token,
    hash_password,
    verify_password,
)
from app.models import User

router = APIRouter(prefix="/auth", tags=["auth"])


def _issue_tokens(user_id: int) -> TokenPair:
    return TokenPair(
        access_token=create_token(user_id, "access"),
        refresh_token=create_token(user_id, "refresh"),
    )


def _auth_response(user: User) -> AuthResponse:
    assert user.id is not None
    tokens = _issue_tokens(user.id)
    return AuthResponse(**tokens.model_dump(), user=UserOut.model_validate(user))


@router.post("/register", status_code=status.HTTP_201_CREATED)
def register(body: RegisterRequest, session: SessionDep) -> AuthResponse:
    email = str(body.email).lower()
    email_taken = HTTPException(status.HTTP_409_CONFLICT, "An account with this email already exists")
    if session.exec(select(User).where(User.email == email)).first():
        raise email_taken

    user = User(email=email, password_hash=hash_password(body.password), name=body.name)
    session.add(user)
    try:
        session.commit()
    except IntegrityError:  # two sign-ups with the same email at the same moment
        session.rollback()
        raise email_taken from None
    session.refresh(user)
    return _auth_response(user)


@router.post("/login")
def login(body: LoginRequest, session: SessionDep) -> AuthResponse:
    user = session.exec(select(User).where(User.email == str(body.email).lower())).first()
    if user is None:
        burn_password_check_time(body.password)
    if user is None or not verify_password(body.password, user.password_hash):
        # Same message for "no such email" and "wrong password", so attackers can't probe which emails exist.
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Incorrect email or password")
    return _auth_response(user)


@router.post("/refresh")
def refresh(body: RefreshRequest, session: SessionDep) -> TokenPair:
    invalid = HTTPException(status.HTTP_401_UNAUTHORIZED, "Session expired, please log in again")
    try:
        user_id = decode_token(body.refresh_token, "refresh")
    except InvalidTokenError:
        raise invalid from None
    if session.get(User, user_id) is None:
        raise invalid
    # Hand out a fresh pair, so an active user stays logged in indefinitely.
    return _issue_tokens(user_id)
