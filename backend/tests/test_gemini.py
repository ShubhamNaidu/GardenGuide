import json
from types import SimpleNamespace

import httpx
import httpx2
import pytest
from fastapi import HTTPException
from google import genai
from google.genai import types

from app.ai.gemini import GeminiAI
from app.ai.schemas import PlantAnalysisResult
from tests.fake_claude import monstera_result


def ask(busy: str = "none", status: int = 200, finish: str = "STOP", text: str | None = None):
    """Run the real Google SDK against a pretend server; also returns the request it sent."""
    sent = {}

    def server(request: httpx.Request) -> httpx.Response:
        sent.update(url=str(request.url), body=json.loads(request.content))
        if busy in str(request.url):
            return httpx.Response(503, json={"error": {"code": 503, "message": "busy"}})
        if status != 200:
            return httpx.Response(status, json={"error": {"code": status, "message": "no", "status": "X"}})
        return httpx.Response(
            200,
            json={
                "candidates": [
                    {
                        "finishReason": finish,
                        "content": {"role": "model", "parts": [{"text": text or monstera_result().model_dump_json()}]},
                    }
                ],
                "modelVersion": "gemini-3.8-flash",
                "usageMetadata": {"promptTokenCount": 100, "candidatesTokenCount": 20, "thoughtsTokenCount": 5},
            },
        )

    client = genai.Client(
        api_key="test",
        http_options=types.HttpOptions(httpx_client=httpx.Client(transport=httpx.MockTransport(server))),
    )
    result = GeminiAI(client).ask(
        system="sys", text="hi", jpeg=b"jpg", schema=PlantAnalysisResult, effort="medium", max_tokens=1000
    )
    return *result, sent


def test_gemini_request_and_answer() -> None:
    answer, usage, sent = ask()
    assert answer.species.common_name == "Monstera"
    assert (usage.input_tokens, usage.output_tokens, usage.estimated_cost_usd) == (100, 25, 0)
    assert "gemini-3.8-flash:generateContent" in sent["url"]
    parts = sent["body"]["contents"][0]["parts"]
    assert "inlineData" in parts[0] and parts[1]["text"] == "hi"
    config = sent["body"]["generationConfig"]
    assert "is_plant" in config["responseJsonSchema"]["properties"]
    assert config["thinkingConfig"]["thinking_level" if "thinking_level" in config["thinkingConfig"] else "thinkingLevel"] == "MEDIUM"


@pytest.mark.parametrize(
    ("reply", "expected"),
    [
        ({"status": 403}, 503),
        ({"status": 402}, 503),
        ({"status": 503}, 503),
        ({"status": 429}, 429),
        ({"finish": "SAFETY"}, 422),
        ({"finish": "MAX_TOKENS"}, 502),
        ({"text": "{}"}, 502),
    ],
)
def test_gemini_problems(reply: dict, expected: int) -> None:
    with pytest.raises(HTTPException) as caught:
        ask(**reply)
    assert caught.value.status_code == expected


def test_uses_backup_model_when_busy() -> None:
    _, _, sent = ask(busy="gemini-3.8-flash:")
    assert "gemini-3.5-flash-lite" in sent["url"]


def test_uses_backup_model_when_slow() -> None:
    asked = []

    def generate(*, model: str, **_):
        asked.append(model)
        if len(asked) == 1:
            raise httpx2.ReadTimeout("slow")
        return types.GenerateContentResponse.model_validate(
            {
                "candidates": [
                    {"finish_reason": "STOP", "content": {"parts": [{"text": monstera_result().model_dump_json()}]}}
                ]
            }
        )

    client = SimpleNamespace(models=SimpleNamespace(generate_content=generate))
    GeminiAI(client).ask(system="s", text="t", schema=PlantAnalysisResult, effort="low", max_tokens=10)
    assert asked == ["gemini-3.8-flash", "gemini-3.5-flash-lite"]
