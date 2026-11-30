"""The contract's endpoints in process, with a fake repository (no sockets, no database)."""

from __future__ import annotations

import pytest
from fastapi.testclient import TestClient

from sk_api_py_fastapi.items import Item

from .conftest import FakeRepository

PROBLEM = "application/problem+json"


def test_ping_needs_no_database(client: TestClient, repo: FakeRepository) -> None:
    repo.down = True
    response = client.get("/api/v1/ping")
    assert response.status_code == 200
    assert response.json() == {
        "message": "pong",
        "service": "svc",
        "version": "1.2.3",
        "env": "local",
    }


def test_items_default_limit_oldest_first(client: TestClient, repo: FakeRepository) -> None:
    body = client.get("/api/v1/items").json()
    assert [i["name"] for i in body["items"]] == ["apple", "banana", "cherry"]
    assert body["count"] == 3
    assert body["items"][0]["created_at"].startswith("2026-01-01T00:00:00")
    assert repo.limits == [20]


def test_items_limit(client: TestClient, repo: FakeRepository) -> None:
    body = client.get("/api/v1/items", params={"limit": 2}).json()
    assert body["count"] == 2
    assert repo.limits == [2]


@pytest.mark.parametrize("limit", ["0", "101", "abc", "-1"])
def test_items_invalid_limit_is_a_422_problem(client: TestClient, limit: str) -> None:
    response = client.get("/api/v1/items", params={"limit": limit})
    assert response.status_code == 422
    assert response.headers["content-type"].startswith(PROBLEM)
    body = response.json()
    assert body["status"] == 422
    assert body["title"] == "Unprocessable Content"
    assert "limit" in body["detail"]


def test_unknown_path_is_a_404_problem(client: TestClient) -> None:
    response = client.get("/api/v1/nope")
    assert response.status_code == 404
    assert response.headers["content-type"].startswith(PROBLEM)
    assert response.json()["instance"] == "/api/v1/nope"


def test_database_down_is_a_503_problem(client: TestClient, repo: FakeRepository) -> None:
    repo.down = True
    for path in ("/api/v1/items", "/readyz"):
        response = client.get(path)
        assert response.status_code == 503
        assert response.headers["content-type"].startswith(PROBLEM)


def test_health_and_readiness(client: TestClient) -> None:
    assert client.get("/healthz").json() == {"status": "ok"}
    assert client.get("/readyz").json() == {"status": "ready"}


def test_request_id_is_echoed_or_generated(client: TestClient) -> None:
    assert client.get("/healthz", headers={"X-Request-ID": "abc"}).headers["x-request-id"] == "abc"
    assert len(client.get("/healthz").headers["x-request-id"]) == 32


def test_unexpected_error_is_a_500_problem_without_details(
    client: TestClient, repo: FakeRepository
) -> None:
    def boom(limit: int) -> list[Item]:
        raise RuntimeError("secret internals")

    repo.list_items = boom  # type: ignore[method-assign]
    response = client.get("/api/v1/items")
    assert response.status_code == 500
    assert response.headers["content-type"].startswith(PROBLEM)
    assert "secret" not in response.text
