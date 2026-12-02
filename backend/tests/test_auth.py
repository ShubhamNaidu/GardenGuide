from fastapi.testclient import TestClient

from tests.conftest import bearer, register


def test_health(client: TestClient) -> None:
    assert client.get("/health").json() == {"status": "ok"}


def test_register_returns_tokens_and_user(client: TestClient) -> None:
    body = register(client, email="Ana@Example.com")
    assert body["access_token"] and body["refresh_token"]
    assert body["user"]["email"] == "ana@example.com"  # stored lower-case
    assert body["user"]["experience_level"] == "beginner"
    assert "password" not in str(body["user"])


def test_register_duplicate_email_is_409(client: TestClient) -> None:
    register(client)
    response = client.post("/auth/register", json={"email": "ANA@example.com", "password": "another123", "name": "A"})
    assert response.status_code == 409


def test_register_validates_input(client: TestClient) -> None:
    assert client.post("/auth/register", json={"email": "nope", "password": "secret123", "name": "A"}).status_code == 422
    assert client.post("/auth/register", json={"email": "a@b.com", "password": "short", "name": "A"}).status_code == 422
    assert client.post("/auth/register", json={"email": "a@b.com", "password": "secret123", "name": "   "}).status_code == 422


def test_login(client: TestClient) -> None:
    register(client)
    ok = client.post("/auth/login", json={"email": "ana@example.com", "password": "secret123"})
    assert ok.status_code == 200
    assert ok.json()["user"]["name"] == "Ana"

    wrong_password = client.post("/auth/login", json={"email": "ana@example.com", "password": "wrong-one"})
    unknown_email = client.post("/auth/login", json={"email": "who@example.com", "password": "secret123"})
    assert wrong_password.status_code == unknown_email.status_code == 401
    assert wrong_password.json() == unknown_email.json()  # no hint about which emails exist


def test_me_requires_valid_access_token(client: TestClient) -> None:
    tokens = register(client)
    assert client.get("/me").status_code == 401
    assert client.get("/me", headers=bearer("garbage")).status_code == 401
    # A refresh token must not work as an access token.
    assert client.get("/me", headers=bearer(tokens["refresh_token"])).status_code == 401

    me = client.get("/me", headers=bearer(tokens["access_token"]))
    assert me.status_code == 200
    assert me.json()["email"] == "ana@example.com"


def test_refresh_issues_new_pair(client: TestClient) -> None:
    tokens = register(client)
    refreshed = client.post("/auth/refresh", json={"refresh_token": tokens["refresh_token"]})
    assert refreshed.status_code == 200
    assert client.get("/me", headers=bearer(refreshed.json()["access_token"])).status_code == 200

    # An access token must not work as a refresh token.
    assert client.post("/auth/refresh", json={"refresh_token": tokens["access_token"]}).status_code == 401


def test_update_profile(client: TestClient) -> None:
    tokens = register(client)
    headers = bearer(tokens["access_token"])
    response = client.patch(
        "/me", headers=headers, json={"location": "Pune, India", "has_pets": True, "name": None}
    )
    assert response.status_code == 200
    assert response.json()["location"] == "Pune, India"
    assert response.json()["has_pets"] is True
    assert response.json()["name"] == "Ana"  # null name is ignored

    assert client.patch("/me", headers=headers, json={"experience_level": "wizard"}).status_code == 422


def test_delete_account(client: TestClient) -> None:
    tokens = register(client)
    assert client.delete("/me", headers=bearer(tokens["access_token"])).status_code == 204
    # Old tokens stop working and the login is gone.
    assert client.get("/me", headers=bearer(tokens["access_token"])).status_code == 401
    assert client.post("/auth/refresh", json={"refresh_token": tokens["refresh_token"]}).status_code == 401
    assert client.post("/auth/login", json={"email": "ana@example.com", "password": "secret123"}).status_code == 401
    # The email can be used again.
    register(client)
