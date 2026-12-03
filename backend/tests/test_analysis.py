import base64
import io
from pathlib import Path

import anthropic
import httpx2
import pytest
from fastapi.testclient import TestClient
from PIL import Image

from app.ai.schemas import PlantAnalysisResult
from app.config import get_settings
from app.images import InvalidImageError, normalize_photo
from tests.conftest import catalog_id, login_headers
from tests.fake_claude import FakeClaude, not_a_plant_result


def photo_bytes(width: int = 3000, height: int = 2000, fmt: str = "PNG", orientation: int | None = None) -> bytes:
    image = Image.new("RGB", (width, height), (40, 140, 60))
    out = io.BytesIO()
    if orientation is not None:
        exif = Image.Exif()
        exif[0x0112] = orientation  # EXIF "Orientation" tag
        image.save(out, format=fmt, exif=exif)
    else:
        image.save(out, format=fmt)
    return out.getvalue()


def analyze(client: TestClient, headers: dict[str, str], **form: object):
    return client.post(
        "/analysis",
        headers=headers,
        files={"photo": ("plant.png", photo_bytes(), "image/png")},
        data={k: str(v) for k, v in form.items()},
    )


def uploaded_files() -> list[Path]:
    return [p for p in Path(get_settings().upload_dir).rglob("*.jpg")]


# ---------------------------------------------------------------- photo clean-up


def test_normalize_photo_rotates_and_shrinks() -> None:
    # A landscape picture whose EXIF tag says "rotate 90°", as phones often save them.
    jpeg = normalize_photo(photo_bytes(3000, 2000, fmt="JPEG", orientation=6))
    image = Image.open(io.BytesIO(jpeg))
    assert image.format == "JPEG"
    assert image.size == (1045, 1568)  # upright (portrait), long edge 1568
    assert 0x0112 not in image.getexif()  # rotation is baked in, no tag left


def test_normalize_photo_keeps_small_photos_small_and_rejects_junk() -> None:
    small = Image.open(io.BytesIO(normalize_photo(photo_bytes(800, 600))))
    assert small.size == (800, 600)  # never enlarged
    with pytest.raises(InvalidImageError):
        normalize_photo(b"definitely not a picture")


# ---------------------------------------------------------------- POST /analysis


def test_analysis_needs_login_and_an_api_key(client: TestClient) -> None:
    assert client.post("/analysis", files={"photo": ("p.png", photo_bytes(), "image/png")}).status_code == 401
    # No fake client and no key: the server says how to set it up instead of crashing.
    response = analyze(client, login_headers(client))
    assert response.status_code == 503
    assert "ANTHROPIC_API_KEY" in response.json()["detail"]


def test_analyze_a_new_plant(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    response = analyze(client, headers, note="Leaves going yellow")
    assert response.status_code == 201, response.text
    body = response.json()

    assert body["result"]["species"]["common_name"] == "Monstera"
    assert body["result"]["health"]["score"] == 62
    assert body["catalog_match"]["common_name"] == "Monstera"  # matched by scientific name
    assert body["plant_id"] is None and body["saved"] is False
    assert (body["input_tokens"], body["output_tokens"]) == (1800, 700)
    assert body["estimated_cost_usd"] == pytest.approx((1800 * 4 + 700 * 20) / 1_000_000, abs=1e-4)

    # What we sent to Claude: our model, a JPEG image first, the context text, effort and fallbacks.
    call = fake_claude.calls[-1]
    assert call["model"] == "claude-opus-5-5"
    assert call["output_format"] is PlantAnalysisResult
    assert call["output_config"] == {"effort": "medium"}
    assert call["fallbacks"] == "default"
    image_block = call["messages"][0]["content"][0]
    assert image_block["source"]["media_type"] == "image/jpeg"
    sent = Image.open(io.BytesIO(base64.b64decode(image_block["source"]["data"])))
    assert max(sent.size) == 1568  # shrunk before sending
    assert "isn't in their list yet" in fake_claude.last_text
    assert "Leaves going yellow" in fake_claude.last_text

    # The photo was stored, and can be fetched again by its owner.
    assert len(uploaded_files()) == 1
    photo = client.get(f"/analysis/{body['id']}/photo", headers=headers)
    assert photo.status_code == 200 and photo.headers["content-type"] == "image/jpeg"
    assert client.get(f"/analysis/{body['id']}", headers=headers).json()["result"] == body["result"]


def test_context_includes_the_plants_history(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    client.patch("/me", headers=headers, json={"location": "Pune, India", "has_pets": True})
    plant = client.post(
        "/plants", headers=headers, json={"nickname": "Monty", "catalog_id": catalog_id(client, "monstera")}
    ).json()
    client.post(f"/plants/{plant['id']}/events", headers=headers, json={"kind": "watered"})
    client.post(f"/plants/{plant['id']}/events", headers=headers, json={"kind": "repotted", "note": "bigger pot"})

    first = analyze(client, headers, plant_id=plant["id"]).json()
    text = fake_claude.last_text
    assert 'This is their plant "Monty" (Monstera), kept indoor.' in text
    assert "Last watered: today." in text
    assert "repotted today (bigger pot)" in text
    assert "in Pune, India, has pets" in text
    assert "Previous photo check" not in text  # nothing to compare with yet

    client.post(f"/analysis/{first['id']}/save", headers=headers, json={})
    analyze(client, headers, plant_id=plant["id"])
    assert "Previous photo check: today: health 62/100 (stressed), Overwatering." in fake_claude.last_text


def test_bad_uploads(client: TestClient, fake_claude: FakeClaude, monkeypatch: pytest.MonkeyPatch) -> None:
    headers = login_headers(client)
    junk = client.post("/analysis", headers=headers, files={"photo": ("x.png", b"not an image", "image/png")})
    assert junk.status_code == 422
    monkeypatch.setattr(get_settings(), "max_upload_mb", 0)
    assert analyze(client, headers).status_code == 413
    assert fake_claude.calls == []  # Claude was never asked


def test_refusals_and_api_errors(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    fake_claude.stop_reason = "refusal"
    assert analyze(client, headers).status_code == 422

    fake_claude.stop_reason = "end_turn"
    fake_claude.error = anthropic.APIConnectionError(request=httpx2.Request("POST", "https://api.anthropic.com"))
    response = analyze(client, headers)
    assert response.status_code == 502
    assert "Couldn't reach the AI" in response.json()["detail"]
    assert uploaded_files() == []  # nothing stored when the analysis failed


# ---------------------------------------------------------------- saving


def test_save_creates_a_plant_with_tasks(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    analysis = analyze(client, headers).json()

    response = client.post(
        f"/analysis/{analysis['id']}/save", headers=headers, json={"nickname": "Monty", "action_indexes": [0, 2]}
    )
    assert response.status_code == 200, response.text
    saved = response.json()
    plant = saved["plant"]
    assert saved["tasks_created"] == 2
    assert (plant["nickname"], plant["species"], plant["health_score"], plant["health_status"]) == (
        "Monty",
        "Monstera",
        62,
        "stressed",
    )
    assert plant["catalog_id"] == catalog_id(client, "monstera")
    assert plant["water_every_days"] == 7  # from the catalog
    assert plant["maturity_stage"] == "juvenile"
    assert plant["has_photo"] is True
    assert client.get(f"/plants/{plant['id']}/photo", headers=headers).status_code == 200

    tasks = client.get("/tasks", headers=headers, params={"plant_id": plant["id"]}).json()
    assert [(t["title"], t["source"]) for t in tasks] == [
        ("Let the soil dry out", "ai"),
        ("Repot into a pot with drainage", "ai"),
    ]
    history = client.get(f"/plants/{plant['id']}/events", headers=headers).json()
    assert history[0]["note"] == "Photo check: health 62/100 (stressed)"

    checks = client.get(f"/plants/{plant['id']}/analyses", headers=headers).json()
    assert [(c["id"], c["health_score"]) for c in checks] == [(analysis["id"], 62)]

    # Saving twice would duplicate the tasks.
    assert client.post(f"/analysis/{analysis['id']}/save", headers=headers, json={}).status_code == 409


def test_save_updates_an_existing_plant(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    plant = client.post("/plants", headers=headers, json={"nickname": "Fern", "water_every_days": 3}).json()
    analysis = analyze(client, headers, plant_id=plant["id"]).json()
    assert analysis["plant_id"] == plant["id"]

    updated = client.post(f"/analysis/{analysis['id']}/save", headers=headers, json={"action_indexes": [1]}).json()
    assert updated["plant"]["id"] == plant["id"]
    assert updated["plant"]["nickname"] == "Fern"  # the user's name is kept
    assert updated["plant"]["species"] == "Monstera"  # filled in because it was empty
    assert updated["plant"]["water_every_days"] == 3  # the user's own schedule is kept
    assert updated["plant"]["health_score"] == 62
    assert len(client.get("/plants", headers=headers).json()) == 1


def test_save_rejects_non_plants_and_bad_indexes(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    fake_claude.reply = not_a_plant_result()
    cup = analyze(client, headers).json()
    assert cup["result"]["is_plant"] is False and cup["catalog_match"] is None
    assert client.post(f"/analysis/{cup['id']}/save", headers=headers, json={}).status_code == 422

    from tests.fake_claude import monstera_result

    fake_claude.reply = monstera_result()
    good = analyze(client, headers).json()
    assert client.post(f"/analysis/{good['id']}/save", headers=headers, json={"action_indexes": [7]}).status_code == 422


def test_photo_checks_are_private(client: TestClient, fake_claude: FakeClaude) -> None:
    ana = login_headers(client, "ana@example.com")
    ben = login_headers(client, "ben@example.com")
    anas_plant = client.post("/plants", headers=ana, json={"nickname": "Monty"}).json()
    analysis = analyze(client, ana, plant_id=anas_plant["id"]).json()

    assert client.get(f"/analysis/{analysis['id']}", headers=ben).status_code == 404
    assert client.get(f"/analysis/{analysis['id']}/photo", headers=ben).status_code == 404
    assert client.post(f"/analysis/{analysis['id']}/save", headers=ben, json={}).status_code == 404
    assert analyze(client, ben, plant_id=anas_plant["id"]).status_code == 404
    assert client.get(f"/plants/{anas_plant['id']}/photo", headers=ben).status_code == 404


def test_deleting_removes_photos(client: TestClient, fake_claude: FakeClaude) -> None:
    headers = login_headers(client)
    saved = analyze(client, headers).json()
    plant = client.post(f"/analysis/{saved['id']}/save", headers=headers, json={}).json()["plant"]
    analyze(client, headers)  # a second, unsaved photo check
    assert len(uploaded_files()) == 2

    client.delete(f"/plants/{plant['id']}", headers=headers)
    assert len(uploaded_files()) == 1  # the unsaved one is still there
    client.delete("/me", headers=headers)
    assert uploaded_files() == []
