"""The Postgres adapter: SQLAlchemy Core on psycopg 3, a bounded pool, 2 s connect timeout."""

from __future__ import annotations

from sqlalchemy import Engine, create_engine, select, text
from sqlalchemy.engine import URL
from sqlalchemy.exc import SQLAlchemyError

from sk_api_py_fastapi.config import Settings
from sk_api_py_fastapi.items import DatabaseUnavailableError, Item


def database_url(settings: Settings) -> URL:
    return URL.create(
        "postgresql+psycopg",
        username=settings.db_user,
        password=settings.password or None,
        host=settings.db_host or "127.0.0.1",
        port=settings.db_port,
        database=settings.db_name,
        query={"sslmode": settings.db_sslmode, "connect_timeout": "2"},
    )


def make_engine(settings: Settings) -> Engine:
    """Connections open lazily: the app starts (and /healthz answers) while the database is down."""
    return create_engine(
        database_url(settings),
        pool_size=settings.db_pool_max,
        max_overflow=0,
        pool_timeout=2,
        pool_pre_ping=True,
    )


class SqlItemRepository:
    def __init__(self, engine: Engine) -> None:
        self._engine = engine

    def list_items(self, limit: int) -> list[Item]:
        query = text("SELECT id, name, created_at FROM items ORDER BY id LIMIT :limit")
        try:
            with self._engine.connect() as conn:
                rows = conn.execute(query, {"limit": limit}).all()
        except SQLAlchemyError as exc:
            raise DatabaseUnavailableError(str(exc.__class__.__name__)) from exc
        return [Item(id=row.id, name=row.name, created_at=row.created_at) for row in rows]

    def ping(self) -> None:
        try:
            with self._engine.connect() as conn:
                conn.execute(select(1))
        except SQLAlchemyError as exc:
            raise DatabaseUnavailableError(str(exc.__class__.__name__)) from exc
