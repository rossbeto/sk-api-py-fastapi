"""Wiring: settings -> logging -> repository -> FastAPI app with request ids, access log and problem details."""

from __future__ import annotations

import logging
import time
import uuid
from collections.abc import AsyncIterator, Awaitable, Callable
from contextlib import asynccontextmanager

from fastapi import FastAPI, Request, Response

from sk_api_py_fastapi import logs, problems
from sk_api_py_fastapi.api import router
from sk_api_py_fastapi.config import Settings, get_settings
from sk_api_py_fastapi.items import ItemRepository

access = logging.getLogger("sk_api_py_fastapi.access")


def create_app(
    settings: Settings, repository: ItemRepository, *, on_shutdown: Callable[[], None] | None = None
) -> FastAPI:
    @asynccontextmanager
    async def lifespan(_: FastAPI) -> AsyncIterator[None]:
        yield
        if on_shutdown is not None:
            on_shutdown()

    app = FastAPI(
        title=settings.service_name,
        version=settings.version,
        lifespan=lifespan,
        docs_url=None if settings.app_env == "prod" else "/docs",
        redoc_url=None,
    )
    app.state.repository = repository
    app.state.info = {
        "service": settings.service_name,
        "version": settings.version,
        "env": settings.app_env,
    }
    problems.install(app)
    app.include_router(router)

    @app.middleware("http")
    async def request_id_and_access_log(
        request: Request, call_next: Callable[[Request], Awaitable[Response]]
    ) -> Response:
        request_id = request.headers.get("x-request-id") or uuid.uuid4().hex
        started = time.perf_counter()
        response = await call_next(request)
        response.headers["X-Request-ID"] = request_id
        access.info(
            "request",
            extra={
                "method": request.method,
                "path": request.url.path,
                "status": response.status_code,
                "duration_ms": round((time.perf_counter() - started) * 1000, 1),
                "request_id": request_id,
            },
        )
        return response

    return app


def create_app_from_env() -> FastAPI:  # pragma: no cover - exercised by the smoke test and test-int
    from sk_api_py_fastapi.db import SqlItemRepository, make_engine  # noqa: PLC0415

    settings = get_settings()
    logs.configure(
        level=settings.log_level,
        fmt=settings.log_format,
        service=settings.service_name,
        env=settings.app_env,
        version=settings.version,
    )
    engine = make_engine(settings)
    return create_app(settings, SqlItemRepository(engine), on_shutdown=engine.dispose)
