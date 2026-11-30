"""One Postgres container for the session: Alembic upgrade, the items query, readiness (test-strategy-v2)."""

from __future__ import annotations

import os
from collections.abc import Iterator
from pathlib import Path

import pytest
from alembic import command
from alembic.config import Config
from testcontainers.community.postgres import PostgresContainer

from sk_api_py_fastapi.config import load_settings
from sk_api_py_fastapi.db import SqlItemRepository, make_engine

pytestmark = pytest.mark.integration
ROOT = Path(__file__).resolve().parents[2]


@pytest.fixture(scope="session")
def database() -> Iterator[None]:
    with PostgresContainer("postgres:18", driver=None) as pg:
        values = {
            "APP_ENV": "local",
            "DB_HOST": pg.get_container_host_ip(),
            "DB_PORT": str(pg.get_exposed_port(5432)),
            "DB_NAME": pg.dbname,
            "DB_USER": pg.username,
            "DB_PASSWORD": pg.password,
            "DB_SSLMODE": "disable",
        }
        saved = {k: os.environ.get(k) for k in values}
        os.environ.update(values)
        cwd = Path.cwd()
        os.chdir(ROOT)
        try:
            command.upgrade(Config("alembic.ini"), "head")
            yield
        finally:
            os.chdir(cwd)
            for key, value in saved.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value


def test_migrations_seed_and_query(database: None) -> None:
    engine = make_engine(load_settings())
    try:
        repo = SqlItemRepository(engine)
        assert [i.name for i in repo.list_items(20)] == ["apple", "banana", "cherry"]
        assert len(repo.list_items(2)) == 2
        repo.ping()
    finally:
        engine.dispose()
