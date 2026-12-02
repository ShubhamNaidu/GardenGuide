"""GET/PATCH/DELETE /me - the logged-in user's own profile.

DELETE /me exists because the App Store requires in-app account deletion for any app that lets people sign up.
"""

from fastapi import APIRouter, Response, status

from app.auth.deps import CurrentUser, SessionDep
from app.auth.schemas import UserOut, UserUpdate

router = APIRouter(prefix="/me", tags=["me"])


@router.get("")
def read_me(user: CurrentUser) -> UserOut:
    return UserOut.model_validate(user)


@router.patch("")
def update_me(body: UserUpdate, user: CurrentUser, session: SessionDep) -> UserOut:
    changes = body.model_dump(exclude_unset=True)
    if changes.get("name", "") is None:
        changes.pop("name")  # name can't be cleared, only changed
    for field, value in changes.items():
        setattr(user, field, value)
    session.add(user)
    session.commit()
    session.refresh(user)
    return UserOut.model_validate(user)


@router.delete("", status_code=status.HTTP_204_NO_CONTENT)
def delete_me(user: CurrentUser, session: SessionDep) -> Response:
    # Later phases add the user's plants, photos and chats here, so everything is removed together.
    session.delete(user)
    session.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
