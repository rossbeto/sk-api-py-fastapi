"""The routes of the API family contract. Handlers are plain ``def``: database calls block, so FastAPI runs them
in its thread pool instead of on the event loop."""

from __future__ import annotations

from datetime import datetime
from typing import Annotated, Literal

from fastapi import APIRouter, Depends, Query, Request
from pydantic import BaseModel

from .items import DEFAULT_LIMIT, MAX_LIMIT, ItemRepository


class Ping(BaseModel):
    message: Literal["pong"] = "pong"
    service: str
    version: str
    env: str


class ItemOut(BaseModel):
    id: int
    name: str
    created_at: datetime


class ItemList(BaseModel):
    items: list[ItemOut]
    count: int


class Status(BaseModel):
    status: Literal["ok", "ready"]


def repository(request: Request) -> ItemRepository:
    repo: ItemRepository = request.app.state.repository
    return repo


Repository = Annotated[ItemRepository, Depends(repository)]
router = APIRouter()


@router.get("/api/v1/ping")
def ping(request: Request) -> Ping:
    info = request.app.state.info
    return Ping(service=info["service"], version=info["version"], env=info["env"])


@router.get("/api/v1/items")
def list_items(
    repo: Repository,
    limit: Annotated[int, Query(ge=1, le=MAX_LIMIT)] = DEFAULT_LIMIT,
) -> ItemList:
    items = [ItemOut(id=i.id, name=i.name, created_at=i.created_at) for i in repo.list_items(limit)]
    return ItemList(items=items, count=len(items))


@router.get("/healthz")
def healthz() -> Status:
    return Status(status="ok")


@router.get("/readyz")
def readyz(repo: Repository) -> Status:
    repo.ping()  # DatabaseUnavailableError -> 503 problem
    return Status(status="ready")
