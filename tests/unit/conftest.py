from __future__ import annotations

from collections.abc import Iterator
from datetime import UTC, datetime

import pytest
from fastapi.testclient import TestClient

from sk_api_py_fastapi.config import Settings
from sk_api_py_fastapi.items import DatabaseUnavailableError, Item
from sk_api_py_fastapi.main import create_app

SEED = ["apple", "banana", "cherry"]


class FakeRepository:
    """In-memory ItemRepository; ``down = True`` simulates a database outage."""

    def __init__(self) -> None:
        created = datetime(2026, 1, 1, tzinfo=UTC)
        self.items = [
            Item(id=i, name=name, created_at=created) for i, name in enumerate(SEED, start=1)
        ]
        self.down = False
        self.limits: list[int] = []

    def list_items(self, limit: int) -> list[Item]:
        if self.down:
            raise DatabaseUnavailableError("down")
        self.limits.append(limit)
        return self.items[:limit]

    def ping(self) -> None:
        if self.down:
            raise DatabaseUnavailableError("down")


@pytest.fixture
def settings() -> Settings:
    return Settings(
        app_env="local", service_name="svc", version="1.2.3", log_format="text", _env_file=None
    )  # type: ignore[call-arg]


@pytest.fixture
def repo() -> FakeRepository:
    return FakeRepository()


@pytest.fixture
def client(settings: Settings, repo: FakeRepository) -> Iterator[TestClient]:
    with TestClient(create_app(settings, repo), raise_server_exceptions=False) as test_client:
        yield test_client
