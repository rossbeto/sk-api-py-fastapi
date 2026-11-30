"""The domain: an item and the repository port. No framework imports (import-linter checks it)."""

from __future__ import annotations

from dataclasses import dataclass
from datetime import datetime
from typing import Protocol

DEFAULT_LIMIT = 20
MAX_LIMIT = 100


@dataclass(frozen=True, slots=True)
class Item:
    id: int
    name: str
    created_at: datetime


class ItemRepository(Protocol):
    def list_items(self, limit: int) -> list[Item]:
        """The first ``limit`` items, oldest first."""
        ...

    def ping(self) -> None:
        """Raise when the database does not answer."""
        ...


class DatabaseUnavailableError(Exception):
    """The database did not answer (mapped to 503)."""
