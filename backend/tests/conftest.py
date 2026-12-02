"""Test setup: every test gets a fresh in-memory SQLite DB, so tests never touch data/garden.db."""

from collections.abc import Iterator

import pytest
from fastapi.testclient import TestClient
from sqlmodel import Session, SQLModel, create_engine
from sqlmodel.pool import StaticPool

import app.models  # noqa: F401  (registers tables)
from app.db import get_session
from app.main import app


@pytest.fixture
def client() -> Iterator[TestClient]:
    engine = create_engine("sqlite://", connect_args={"check_same_thread": False}, poolclass=StaticPool)
    SQLModel.metadata.create_all(engine)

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
