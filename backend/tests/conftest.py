"""Test setup: every test gets a fresh in-memory SQLite DB, so tests never touch data/garden.db.

The catalog is seeded from the real seed/catalog.json, so tests also prove that file is valid.
"""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import Engine
from sqlmodel import Session, SQLModel, create_engine
from sqlmodel.pool import StaticPool

import app.models  # noqa: F401  (registers tables)
from app.db import get_session
from app.main import app
from app.seed import seed_catalog


@pytest.fixture
def engine() -> Iterator[Engine]:
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    SQLModel.metadata.create_all(engine)
    with Session(engine) as session:
        seed_catalog(session)
    yield engine
    engine.dispose()


@pytest.fixture
def client(engine: Engine) -> Iterator[TestClient]:
    def override_session() -> Iterator[Session]:
        with Session(engine) as session:
            yield session

    app.dependency_overrides[get_session] = override_session
    # Not used as a context manager, so the app's lifespan (which creates the real DB file) doesn't run.
    yield TestClient(app)
    app.dependency_overrides.clear()


def register(client: TestClient, email: str = "ana@example.com", password: str = "secret123", name: str = "Ana") -> dict:
    response = client.post("/auth/register", json={"email": email, "password": password, "name": name})
    assert response.status_code == 201, response.text
    return response.json()


def bearer(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def login_headers(client: TestClient, email: str = "ana@example.com") -> dict[str, str]:
    """Register a user and return the headers that make requests as them."""
    return bearer(register(client, email=email)["access_token"])


def catalog_id(client: TestClient, slug: str) -> int:
    """Look up a catalog entry's numeric id by its slug, e.g. "monstera"."""
    matches = [p for p in client.get("/catalog").json() if p["slug"] == slug]
    assert matches, f"{slug} is not in the catalog"
    return matches[0]["id"]
