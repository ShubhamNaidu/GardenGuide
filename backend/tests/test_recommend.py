from fastapi.testclient import TestClient

from app.ai.schemas import RecommendedPlant, Recommendations
from tests.conftest import login_headers
from tests.fake_claude import FakeClaude

QUIZ = {
    "place": "a small balcony",
    "light": "a few hours of morning sun",
    "time_per_week": "about 15 minutes",
    "has_pets": True,
    "wants": ["herbs to cook with"],
    "extra": "I travel a lot",
}


def test_recommend_needs_login(client: TestClient) -> None:
    assert client.post("/catalog/recommend", json=QUIZ).status_code == 401


def test_recommend_keeps_only_real_safe_picks(client: TestClient, fake_claude: FakeClaude) -> None:
    fake_claude.reply = Recommendations(
        picks=[
            RecommendedPlant(slug="basil", reason="Loves sun and you can cook with it."),
            RecommendedPlant(slug="mint", reason="Hard to kill."),  # not pet-safe -> dropped
            RecommendedPlant(slug="unicorn-fern", reason="Made up."),  # not in the catalog -> dropped
            RecommendedPlant(slug="basil", reason="Twice."),  # duplicate -> dropped
            RecommendedPlant(slug="rosemary", reason="Copes with missed waterings."),
        ],
        tip="Group your pots so they share humidity.",
    )
    response = client.post("/catalog/recommend", headers=login_headers(client), json=QUIZ)
    assert response.status_code == 200, response.text
    body = response.json()
    assert [p["plant"]["slug"] for p in body["picks"]] == ["basil", "rosemary"]
    assert body["picks"][0]["reason"] == "Loves sun and you can cook with it."
    assert body["tip"] == "Group your pots so they share humidity."
    assert body["output_tokens"] == 700

    call = fake_claude.calls[-1]
    assert call["output_config"] == {"effort": "low"}
    system = call["system"][0]
    assert system["cache_control"] == {"type": "ephemeral"}  # the stable part is cached
    assert "basil | Basil | herb" in system["text"]  # the catalog is in the prompt
    assert "Where the plant will live: a small balcony" in fake_claude.last_text
    assert "Pets at home: yes" in fake_claude.last_text


def test_recommend_validates_the_quiz(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    assert client.post("/catalog/recommend", headers=headers, json={**QUIZ, "place": ""}).status_code == 422
    assert fake_claude.calls == []
