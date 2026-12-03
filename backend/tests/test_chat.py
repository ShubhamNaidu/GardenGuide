import json
from types import SimpleNamespace

import httpx2
import pytest
from fastapi.testclient import TestClient
from google.genai import errors, types
from sqlalchemy import Engine
from sqlmodel import Session, select

from app.main import app
from app.models import ChatAction, ChatMessage, ChatSession
from app.routers.chat import get_chat_client
from tests.conftest import login_headers


class FakeGemini:
    """Plays back prepared turns. Each turn is a list of parts, or an error to raise."""

    def __init__(self) -> None:
        self.turns: list = []
        self.sent: list = []
        self.models = SimpleNamespace(generate_content_stream=self._stream)

    def _stream(self, *, model, contents, config):
        self.sent.append((model, list(contents), config))
        turn = self.turns.pop(0)
        if isinstance(turn, Exception):
            raise turn
        for part in turn:
            yield SimpleNamespace(
                candidates=[SimpleNamespace(finish_reason=types.FinishReason.STOP, content=types.Content(parts=[part]))]
            )


@pytest.fixture
def gemini():
    fake = FakeGemini()
    app.dependency_overrides[get_chat_client] = lambda: fake
    yield fake
    app.dependency_overrides.pop(get_chat_client, None)


def say(text: str) -> types.Part:
    return types.Part(text=text)


def call(name: str, **args) -> types.Part:
    return types.Part(function_call=types.FunctionCall(id="c1", name=name, args=args))


def send(client: TestClient, headers: dict, text: str = "Hi") -> list[dict]:
    response = client.post("/chat/messages", headers=headers, data={"text": text})
    assert response.status_code == 200, response.text
    return [json.loads(line[6:]) for line in response.text.splitlines() if line.startswith("data: ")]


def test_needs_login_and_key(client: TestClient) -> None:
    assert client.get("/chat").status_code == 401
    assert client.post("/chat/messages", headers=login_headers(client), data={"text": "Hi"}).status_code == 503


def test_tool_loop_and_memory(client: TestClient, gemini: FakeGemini) -> None:
    headers = login_headers(client)
    client.post("/plants", headers=headers, json={"nickname": "Monty"})
    gemini.turns = [[call("list_my_plants")], [say("Monty "), say("is fine.")], [say("Yes.")]]
    events = send(client, headers, "How is Monty?")
    assert [e["type"] for e in events] == ["tool", "text", "text", "done"]
    result = gemini.sent[1][1][-1].parts[0].function_response
    assert result.id == "c1" and result.response["plants"][0]["nickname"] == "Monty"
    send(client, headers, "Sure?")
    assert [c.parts[0].text for c in gemini.sent[2][1]] == ["How is Monty?", "Monty is fine.", "Sure?"]
    assert len(client.get("/chat", headers=headers).json()["messages"]) == 4
    assert client.post("/chat/new", headers=headers).json()["messages"] == []


def test_changes_need_confirmation(client: TestClient, gemini: FakeGemini) -> None:
    headers = login_headers(client)
    plant = client.post("/plants", headers=headers, json={"nickname": "Monty", "water_every_days": 7}).json()
    gemini.turns = [
        [
            call("propose_reminder", plant_id=plant["id"], title="Repot", category="repot", due_in_days=1),
            call("propose_care_log", plant_id=plant["id"], kind="watered", note=""),
        ],
        [say("Tap Confirm.")],
    ]
    actions = [e for e in send(client, headers) if e["type"] == "action"]
    assert len(gemini.sent[1][1][-1].parts) == 2  # both results in one message
    assert client.get("/tasks", headers=headers).json() == []
    shown = client.get("/chat", headers=headers).json()["messages"][-1]["actions"]
    assert [a["id"] for a in shown] == [a["id"] for a in actions]

    other = login_headers(client, "ben@example.com")
    url = f"/chat/actions/{actions[0]['id']}/confirm"
    assert client.post(url, headers=other).status_code == 404
    assert client.post(url, headers=headers).json() == {"status": "confirmed"}
    assert client.post(url, headers=headers).status_code == 409
    assert client.get("/tasks", headers=headers).json()[0]["source"] == "ai"
    client.post(f"/chat/actions/{actions[1]['id']}/dismiss", headers=headers)
    assert client.get(f"/plants/{plant['id']}", headers=headers).json()["last_watered_at"] is None


def test_cannot_reach_other_users_plants(client: TestClient, gemini: FakeGemini) -> None:
    ana = login_headers(client)
    plant = client.post("/plants", headers=ana, json={"nickname": "Secret"}).json()
    gemini.turns = [
        [call("get_plant_details", plant_id=plant["id"]), call("nope"), call("get_plant_details")],
        [say("Sorry.")],
    ]
    send(client, login_headers(client, "ben@example.com"))
    assert all("error" in p.function_response.response for p in gemini.sent[1][1][-1].parts)


def test_backup_errors_and_step_limit(client: TestClient, gemini: FakeGemini) -> None:
    headers = login_headers(client)
    busy = errors.ServerError(503, {"error": {"message": "busy"}})
    gemini.turns = [busy, [say("Hi")]]
    assert send(client, headers)[0]["text"] == "Hi"
    assert gemini.sent[1][0] == "gemini-3.5-flash-lite"
    gemini.turns = [busy, busy]
    assert "busy" in send(client, headers)[0]["message"]
    slow = httpx2.ReadTimeout("slow")
    gemini.turns = [slow, [say("Back")]]
    assert send(client, headers)[0]["text"] == "Back"
    gemini.turns = [slow, slow]
    assert "reach" in send(client, headers)[0]["message"]
    gemini.turns = [[call("list_tasks")] for _ in range(6)]
    assert "too many steps" in send(client, headers)[-2]["message"]


def test_deleting_account_deletes_chat(client: TestClient, gemini: FakeGemini, engine: Engine) -> None:
    headers = login_headers(client)
    gemini.turns = [[say("Hi")]]
    send(client, headers)
    assert client.delete("/me", headers=headers).status_code == 204
    with Session(engine) as session:
        for table in (ChatAction, ChatMessage, ChatSession):
            assert session.exec(select(table)).all() == []
