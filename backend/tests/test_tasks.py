from datetime import UTC, datetime, timedelta

from fastapi.testclient import TestClient

from tests.conftest import login_headers


def setup_plant(client: TestClient) -> tuple[dict[str, str], int]:
    headers = login_headers(client)
    plant = client.post("/plants", headers=headers, json={"nickname": "Basil", "water_every_days": 2}).json()
    return headers, plant["id"]


def add_task(client: TestClient, headers: dict[str, str], plant_id: int, **fields: object) -> dict:
    response = client.post("/tasks", headers=headers, json={"plant_id": plant_id, "title": "Do it", **fields})
    assert response.status_code == 201, response.text
    return response.json()


def test_create_and_list_tasks_soonest_first(client: TestClient) -> None:
    headers, plant_id = setup_plant(client)
    now = datetime.now(UTC)
    later = add_task(client, headers, plant_id, title="Later", due_at=(now + timedelta(days=5)).isoformat())
    anytime = add_task(client, headers, plant_id, title="Anytime")
    soon = add_task(client, headers, plant_id, title="Soon", due_at=(now + timedelta(days=1)).isoformat(), priority="high")

    assert soon["priority"] == "high"
    assert soon["source"] == "user"
    assert soon["done_at"] is None
    assert anytime["category"] == "other"

    titles = [t["title"] for t in client.get("/tasks", headers=headers).json()]
    assert titles == ["Soon", "Later", "Anytime"]  # undated tasks last
    assert [t["id"] for t in client.get("/tasks", headers=headers, params={"plant_id": plant_id}).json()] == [
        soon["id"],
        later["id"],
        anytime["id"],
    ]


def test_finishing_a_task_writes_history(client: TestClient) -> None:
    headers, plant_id = setup_plant(client)
    water = add_task(client, headers, plant_id, title="Give it a deep soak", category="water")
    check = add_task(client, headers, plant_id, title="Look for aphids", category="check")

    done = client.patch(f"/tasks/{water['id']}", headers=headers, json={"done": True}).json()
    assert done["done_at"] is not None
    client.patch(f"/tasks/{check['id']}", headers=headers, json={"done": True})

    # The watering task reset the plant's watering clock and appears in its history.
    plant = client.get(f"/plants/{plant_id}", headers=headers).json()
    assert plant["last_watered_at"] == done["done_at"]
    history = client.get(f"/plants/{plant_id}/events", headers=headers).json()
    assert [(e["kind"], e["note"]) for e in history] == [("watered", "Give it a deep soak")]  # "check" adds nothing

    assert client.get("/tasks", headers=headers).json() == []
    assert len(client.get("/tasks", headers=headers, params={"status": "done"}).json()) == 2
    assert len(client.get("/tasks", headers=headers, params={"status": "all"}).json()) == 2

    # Ticking it off twice doesn't log twice; re-opening keeps the history.
    client.patch(f"/tasks/{water['id']}", headers=headers, json={"done": True})
    reopened = client.patch(f"/tasks/{water['id']}", headers=headers, json={"done": False}).json()
    assert reopened["done_at"] is None
    assert len(client.get(f"/plants/{plant_id}/events", headers=headers).json()) == 1


def test_edit_and_delete_task(client: TestClient) -> None:
    headers, plant_id = setup_plant(client)
    task = add_task(client, headers, plant_id, due_at=datetime.now(UTC).isoformat())

    edited = client.patch(
        f"/tasks/{task['id']}", headers=headers, json={"title": "Repot", "category": "repot", "due_at": None, "priority": None}
    ).json()
    assert (edited["title"], edited["category"], edited["due_at"], edited["priority"]) == ("Repot", "repot", None, "medium")

    assert client.delete(f"/tasks/{task['id']}", headers=headers).status_code == 204
    assert client.patch(f"/tasks/{task['id']}", headers=headers, json={"done": True}).status_code == 404


def test_tasks_are_private(client: TestClient) -> None:
    ana, anas_plant = setup_plant(client)
    task = add_task(client, ana, anas_plant)
    ben = login_headers(client, "ben@example.com")

    assert client.get("/tasks", headers=ben).json() == []
    assert client.patch(f"/tasks/{task['id']}", headers=ben, json={"done": True}).status_code == 404
    assert client.delete(f"/tasks/{task['id']}", headers=ben).status_code == 404
    # Ben can't attach a task to Ana's plant either.
    assert client.post("/tasks", headers=ben, json={"plant_id": anas_plant, "title": "Hi"}).status_code == 404


def test_task_validation(client: TestClient) -> None:
    headers, plant_id = setup_plant(client)
    assert client.post("/tasks", headers=headers, json={"plant_id": plant_id, "title": ""}).status_code == 422
    assert client.post("/tasks", headers=headers, json={"plant_id": plant_id, "title": "x", "category": "dance"}).status_code == 422
    assert client.get("/tasks", headers=headers, params={"status": "maybe"}).status_code == 422
