"""Garden Buddy chat.

    GET  /chat                        the newest conversation
    POST /chat/new                    start a new one
    POST /chat/messages               send a message; the answer streams back (SSE)
    POST /chat/actions/{id}/{choice}  confirm or dismiss a change Garden Buddy offered

SSE (server-sent events) means one response that stays open and sends lines like
`data: {"type": "text", "text": "Hel"}` as they happen.
"""

import json
from collections.abc import Iterator
from pathlib import Path
from typing import Annotated, Any, Literal

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile, status
from fastapi.responses import StreamingResponse
from google import genai
from google.genai import errors, types
from sqlmodel import Session, col, select

from app.ai.agent.loop import run_agent
from app.ai.agent.tools import ToolContext, run_action
from app.ai.gemini import NETWORK_ERRORS, gemini_error_to_http, make_gemini_client
from app.auth.deps import CurrentUser, SessionDep
from app.config import get_settings
from app.images import InvalidImageError, normalize_photo
from app.models import ChatAction, ChatMessage, ChatSession, User, utcnow

router = APIRouter(prefix="/chat", tags=["chat"])
SYSTEM = (Path(__file__).parent.parent / "ai/prompts/garden_buddy.md").read_text(encoding="utf-8")
MEMORY = 20  # how many earlier messages the AI sees


def get_chat_client() -> genai.Client:
    settings = get_settings()
    if not settings.gemini_api_key:
        raise HTTPException(503, "The AI isn't set up yet: add GEMINI_API_KEY to backend/.env and restart the server.")
    return make_gemini_client(settings.gemini_api_key)


ChatClient = Annotated[genai.Client, Depends(get_chat_client)]


def _current_chat(session: Session, user: User, new: bool = False) -> ChatSession:
    chat = session.exec(
        select(ChatSession).where(ChatSession.user_id == user.id).order_by(col(ChatSession.id).desc())
    ).first()
    if chat is None or new:
        chat = ChatSession(user_id=user.id)
        session.add(chat)
        session.commit()
        session.refresh(chat)
    return chat


def _messages(session: Session, chat: ChatSession) -> list[ChatMessage]:
    return list(
        session.exec(select(ChatMessage).where(ChatMessage.session_id == chat.id).order_by(col(ChatMessage.id))).all()
    )


def _chat_out(session: Session, chat: ChatSession) -> dict[str, Any]:
    actions = session.exec(select(ChatAction).where(ChatAction.session_id == chat.id)).all()
    return {
        "messages": [
            {
                "role": m.role,
                "text": m.text,
                "had_photo": m.had_photo,
                "actions": [
                    {"id": a.id, "label": a.label, "plant_id": a.plant_id, "status": a.status}
                    for a in actions
                    if a.message_id == m.id
                ],
            }
            for m in _messages(session, chat)
        ]
    }


@router.get("")
def read_chat(user: CurrentUser, session: SessionDep) -> dict[str, Any]:
    return _chat_out(session, _current_chat(session, user))


@router.post("/new")
def new_chat(user: CurrentUser, session: SessionDep) -> dict[str, Any]:
    return _chat_out(session, _current_chat(session, user, new=True))


@router.post("/messages")
def send_message(
    user: CurrentUser,
    session: SessionDep,
    client: ChatClient,
    text: Annotated[str, Form(min_length=1, max_length=2000)],
    photo: Annotated[UploadFile | None, File()] = None,
) -> StreamingResponse:
    jpeg = None
    if photo is not None:
        limit = get_settings().max_upload_mb * 1024 * 1024
        raw = photo.file.read(limit + 1)
        if len(raw) > limit:
            raise HTTPException(status.HTTP_413_CONTENT_TOO_LARGE, "That photo is too big.")
        try:
            jpeg = normalize_photo(raw)
        except InvalidImageError as error:
            raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(error)) from error

    chat = _current_chat(session, user)
    # Memory: the AI remembers nothing itself, so we resend the recent messages every time.
    contents = [
        types.Content(
            role=m.role,
            parts=[types.Part.from_text(text=m.text + (" [they attached a photo]" if m.had_photo else ""))],
        )
        for m in _messages(session, chat)[-MEMORY:]
    ]
    parts = [types.Part.from_bytes(data=jpeg, mime_type="image/jpeg")] if jpeg else []
    contents.append(types.Content(role="user", parts=[*parts, types.Part.from_text(text=text)]))
    system = (
        f"{SYSTEM}\nToday is {utcnow():%Y-%m-%d} (UTC). The user: {user.experience_level}, "
        f"location {user.location or 'unknown'}, {'has pets' if user.has_pets else 'no pets'}."
    )
    session.add(ChatMessage(session_id=chat.id, role="user", text=text, had_photo=jpeg is not None))
    session.commit()
    ctx = ToolContext(session=session, user_id=user.id, chat_id=chat.id, actions=[])
    chat_id = chat.id

    def events() -> Iterator[str]:
        answer = ""
        error_text = None
        try:
            for event in run_agent(client, system, contents, ctx):
                if event["type"] == "text":
                    answer += event["text"]
                elif event["type"] == "error":
                    error_text = event["message"]
                    continue
                yield _sse(event)
        except errors.APIError as error:
            error_text = str(gemini_error_to_http(error).detail)
        except NETWORK_ERRORS:
            error_text = "Couldn't reach the AI service. Please try again."
        # Runs even if the answer stopped halfway, so what you saw is what's saved.
        if answer or ctx.actions:
            reply = ChatMessage(session_id=chat_id, role="model", text=answer or "Please confirm below.")
            session.add(reply)
            session.flush()
            for action in ctx.actions:
                action.message_id = reply.id
                session.add(action)
            session.commit()
        if error_text:
            yield _sse({"type": "error", "message": error_text})
        yield _sse({"type": "done"})

    return StreamingResponse(events(), media_type="text/event-stream", headers={"Cache-Control": "no-cache"})


def _sse(event: dict[str, Any]) -> str:
    return f"data: {json.dumps(event)}\n\n"


@router.post("/actions/{action_id}/{choice}")
def answer_action(
    action_id: int, choice: Literal["confirm", "dismiss"], user: CurrentUser, session: SessionDep
) -> dict[str, str]:
    action = session.get(ChatAction, action_id)
    if action is None or action.user_id != user.id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Action not found")
    if action.status != "pending":
        raise HTTPException(status.HTTP_409_CONFLICT, "You already answered this.")
    if choice == "confirm":
        try:
            run_action(session, action)
        except ValueError as error:
            raise HTTPException(status.HTTP_404_NOT_FOUND, "That plant was deleted.") from error
    action.status = "confirmed" if choice == "confirm" else "dismissed"
    session.add(action)
    session.commit()
    return {"status": action.status}
