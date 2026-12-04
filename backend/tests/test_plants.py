from datetime import UTC, datetime, timedelta

from fastapi.testclient import TestClient
from sqlalchemy import Engine
from sqlmodel import Session, select

from app.models import CareEvent, CareTask, Plant
from tests.conftest import catalog_id, login_headers


def parse(timestamp: str) -> datetime:
    value = datetime.fromisoformat(timestamp)
    assert value.tzinfo is not None, f"{timestamp} has no time zone"
    return value


def add_plant(client: TestClient, headers: dict[str, str], **fields: object) -> dict:
    response = client.post("/plants", headers=headers, json={"nickname": "Monty", **fields})
    assert response.status_code == 201, response.text
    return response.json()


def test_plants_need_login(client: TestClient) -> None:
    assert client.get("/plants").status_code == 401
    assert client.post("/plants", json={"nickname": "Monty"}).status_code == 401


def test_add_from_catalog_copies_species_and_watering(client: TestClient) -> None:
    headers = login_headers(client)
    monstera = catalog_id(client, "monstera")

    plant = add_plant(client, headers, catalog_id=monstera)
    assert plant["species"] == "Monstera"
    assert plant["water_every_days"] == 7
    assert plant["placement"] == "indoor"
    assert plant["last_watered_at"] is None
    # Never watered (that we know of) -> due right away, so the app says "check the soil".
    assert plant["next_water_at"] == plant["created_at"]

    # Explicit values win over the catalog's, and null means "no watering reminders".
    own = add_plant(client, headers, catalog_id=monstera, species="Thai constellation", water_every_days=None)
    assert own["species"] == "Thai constellation"
    assert own["water_every_days"] is None
    assert own["next_water_at"] is None

    assert [p["id"] for p in client.get("/plants", headers=headers).json()] == [own["id"], plant["id"]]


def test_add_plant_validates_input(client: TestClient) -> None:
    headers = login_headers(client)
    assert client.post("/plants", headers=headers, json={"nickname": "  "}).status_code == 422
    assert client.post("/plants", headers=headers, json={"nickname": "A", "catalog_id": 99999}).status_code == 422
    assert client.post("/plants", headers=headers, json={"nickname": "A", "water_every_days": 0}).status_code == 422
    assert client.post("/plants", headers=headers, json={"nickname": "A", "placement": "moon"}).status_code == 422
    tomorrow = (datetime.now(UTC) + timedelta(days=1)).isoformat()
    assert client.post("/plants", headers=headers, json={"nickname": "A", "last_watered_at": tomorrow}).status_code == 422


def test_update_plant(client: TestClient) -> None:
    headers = login_headers(client)
    plant = add_plant(client, headers, species="Fern", notes="by the window")

    response = client.patch(
        f"/plants/{plant['id']}",
        headers=headers,
        json={"nickname": None, "placement": "outdoor", "species": None, "water_every_days": 3},
    )
    assert response.status_code == 200
    updated = response.json()
    assert updated["nickname"] == "Monty"  # can't be cleared, so null is ignored
    assert updated["placement"] == "outdoor"
    assert updated["species"] is None  # optional, so null clears it
    assert updated["notes"] == "by the window"  # not sent, so unchanged
    assert updated["water_every_days"] == 3
    assert parse(updated["updated_at"]) >= parse(plant["updated_at"])


def test_watering_moves_the_clock_forward_only(client: TestClient) -> None:
    headers = login_headers(client)
    plant = add_plant(client, headers, water_every_days=5)
    url = f"/plants/{plant['id']}/events"

    two_days_ago = datetime.now(UTC) - timedelta(days=2)
    response = client.post(url, headers=headers, json={"kind": "watered", "happened_at": two_days_ago.isoformat()})
    assert response.status_code == 201, response.text

    after = client.get(f"/plants/{plant['id']}", headers=headers).json()
    assert parse(after["last_watered_at"]) == two_days_ago  # stored in UTC, returned with its time zone
    assert parse(after["next_water_at"]) == parse(after["last_watered_at"]) + timedelta(days=5)

    # Logging an older watering later must not move the clock backwards.
    week_ago = datetime.now(UTC) - timedelta(days=7)
    client.post(url, headers=headers, json={"kind": "watered", "happened_at": week_ago.isoformat()})
    assert client.get(f"/plants/{plant['id']}", headers=headers).json()["last_watered_at"] == after["last_watered_at"]

    # Other kinds of care don't touch the watering clock, and history is newest first.
    client.post(url, headers=headers, json={"kind": "note", "note": "New leaf!"})
    history = client.get(url, headers=headers).json()
    assert [e["kind"] for e in history] == ["note", "watered", "watered"]
    assert history[0]["note"] == "New leaf!"

    future = (datetime.now(UTC) + timedelta(days=1)).isoformat()
    assert client.post(url, headers=headers, json={"kind": "watered", "happened_at": future}).status_code == 422
    assert client.post(url, headers=headers, json={"kind": "danced"}).status_code == 422


def test_users_cannot_touch_each_others_plants(client: TestClient) -> None:
    ana = login_headers(client, "ana@example.com")
    ben = login_headers(client, "ben@example.com")
    anas_plant = add_plant(client, ana)
    url = f"/plants/{anas_plant['id']}"

    assert client.get("/plants", headers=ben).json() == []
    # 404, not 403: Ben can't even tell that plant exists.
    assert client.get(url, headers=ben).status_code == 404
    assert client.patch(url, headers=ben, json={"nickname": "Mine now"}).status_code == 404
    assert client.delete(url, headers=ben).status_code == 404
    assert client.get(f"{url}/events", headers=ben).status_code == 404
    assert client.post(f"{url}/events", headers=ben, json={"kind": "watered"}).status_code == 404

    assert client.get(url, headers=ana).json()["nickname"] == "Monty"


def test_delete_plant_removes_its_tasks_and_history(client: TestClient, engine: Engine) -> None:
    headers = login_headers(client)
    plant = add_plant(client, headers)
    keep = add_plant(client, headers, nickname="Keeper")
    client.post(f"/plants/{plant['id']}/events", headers=headers, json={"kind": "watered"})
    client.post("/tasks", headers=headers, json={"plant_id": plant["id"], "title": "Repot"})
    client.post("/tasks", headers=headers, json={"plant_id": keep["id"], "title": "Prune"})

    assert client.delete(f"/plants/{plant['id']}", headers=headers).status_code == 204
    assert client.get(f"/plants/{plant['id']}", headers=headers).status_code == 404
    assert [t["title"] for t in client.get("/tasks", headers=headers).json()] == ["Prune"]
    with Session(engine) as session:
        assert session.exec(select(CareEvent).where(CareEvent.plant_id == plant["id"])).all() == []


def test_deleting_account_deletes_the_garden(client: TestClient, engine: Engine) -> None:
    headers = login_headers(client)
    plant = add_plant(client, headers)
    client.post(f"/plants/{plant['id']}/events", headers=headers, json={"kind": "watered"})
    client.post("/tasks", headers=headers, json={"plant_id": plant["id"], "title": "Repot"})

    assert client.delete("/me", headers=headers).status_code == 204
    with Session(engine) as session:
        for table in (Plant, CareTask, CareEvent):
            assert session.exec(select(table)).all() == [], f"{table.__name__} rows left behind"
