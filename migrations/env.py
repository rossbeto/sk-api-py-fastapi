"""Alembic environment: online migrations with the app's own settings (APP_ENV + config/<env>.env + variables)."""

from __future__ import annotations

from alembic import context
from sqlalchemy import create_engine, pool

from sk_api_py_fastapi.config import load_settings
from sk_api_py_fastapi.db import database_url


def run() -> None:
    engine = create_engine(database_url(load_settings()), poolclass=pool.NullPool)
    with engine.connect() as connection:
        context.configure(connection=connection, target_metadata=None)
        with context.begin_transaction():
            context.run_migrations()


run()
