from fastapi.testclient import TestClient
from sqlalchemy import Engine
from sqlmodel import Session, select

from app.models import CatalogPlant
from app.seed import load_catalog_seed, seed_catalog


def test_catalog_is_public_and_sorted(client: TestClient) -> None:
    response = client.get("/catalog")  # no login needed
    assert response.status_code == 200
    plants = response.json()
    assert len(plants) == 50
    names = [p["common_name"] for p in plants]
    assert names == sorted(names)
    assert {"id", "slug", "tips", "common_problems", "water_every_days"} <= plants[0].keys()


def test_catalog_filters(client: TestClient) -> None:
    def names(**params: str) -> set[str]:
        response = client.get("/catalog", params=params)
        assert response.status_code == 200, response.text
        return {p["common_name"] for p in response.json()}

    pet_safe = client.get("/catalog", params={"pet_safe": "true"}).json()
    assert pet_safe and all(p["pet_safe"] for p in pet_safe)

    assert "Snake plant" in names(light="low")
    assert "Basil" not in names(light="low")

    herbs = names(category="herb", edible="true")
    assert {"Basil", "Mint", "Rosemary"} <= herbs

    assert "Cherry tomato" in names(placement="outdoor")
    assert "Cherry tomato" not in names(placement="indoor")

    # Filters combine with AND: easy, pet-safe, small houseplants for a desk.
    for plant in client.get(
        "/catalog", params={"difficulty": "easy", "pet_safe": "true", "size": "small", "category": "houseplant"}
    ).json():
        assert (plant["difficulty"], plant["pet_safe"], plant["size"]) == ("easy", True, "small")


def test_catalog_search(client: TestClient) -> None:
    def search(q: str) -> set[str]:
        return {p["common_name"] for p in client.get("/catalog", params={"q": q}).json()}

    assert search("palm") == {"Parlor palm", "Areca palm", "Ponytail palm"}
    assert search("FICUS") == {"Rubber plant", "Fiddle leaf fig"}  # scientific name, any case
    assert search("no such plant") == set()


def test_catalog_detail_and_errors(client: TestClient) -> None:
    first = client.get("/catalog").json()[0]
    assert client.get(f"/catalog/{first['id']}").json() == first
    assert client.get("/catalog/99999").status_code == 404
    assert client.get("/catalog", params={"light": "moonlight"}).status_code == 422


def test_seed_updates_in_place(engine: Engine) -> None:
    """Re-running the seed must not duplicate rows or change ids (users' plants point at them)."""
    entries = load_catalog_seed()
    with Session(engine) as session:
        before = {row.slug: row.id for row in session.exec(select(CatalogPlant)).all()}

        entries[0] = entries[0].model_copy(update={"description": "Edited description."})
        seed_catalog(session, entries)

        rows = session.exec(select(CatalogPlant)).all()
        assert {row.slug: row.id for row in rows} == before
        edited = session.exec(select(CatalogPlant).where(CatalogPlant.slug == entries[0].slug)).one()
        assert edited.description == "Edited description."
