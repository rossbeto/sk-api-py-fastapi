"""RFC 9457 problem details for every error the API returns (never a stack trace)."""

from __future__ import annotations

import logging
from http import HTTPStatus

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException

from .items import DatabaseUnavailableError

PROBLEM_JSON = "application/problem+json"
log = logging.getLogger(__name__)


def problem(request: Request, status: int, detail: str | None = None) -> JSONResponse:
    phrase = HTTPStatus(status).phrase
    body: dict[str, object] = {
        "type": f"https://httpstatuses.io/{status}",
        "title": phrase,
        "status": status,
        "instance": request.url.path,
    }
    if detail:
        body["detail"] = detail
    return JSONResponse(body, status_code=status, media_type=PROBLEM_JSON)


async def _http_error(request: Request, exc: Exception) -> JSONResponse:
    assert isinstance(exc, HTTPException)  # noqa: S101 - registered for HTTPException only
    detail = exc.detail if isinstance(exc.detail, str) and exc.status_code != 404 else None
    return problem(request, exc.status_code, detail)


async def _validation_error(request: Request, exc: Exception) -> JSONResponse:
    assert isinstance(exc, RequestValidationError)  # noqa: S101
    fields = ", ".join(".".join(str(p) for p in error["loc"]) for error in exc.errors())
    return problem(request, 422, f"invalid: {fields}")


async def _database_error(request: Request, exc: Exception) -> JSONResponse:
    log.warning("database unavailable", extra={"error": str(exc), "path": request.url.path})
    return problem(request, 503, "the database is not reachable")


async def _unexpected(request: Request, _exc: Exception) -> JSONResponse:
    log.exception("unhandled error", extra={"path": request.url.path})
    return problem(request, 500)


def install(app: FastAPI) -> None:
    app.add_exception_handler(HTTPException, _http_error)
    app.add_exception_handler(RequestValidationError, _validation_error)
    app.add_exception_handler(DatabaseUnavailableError, _database_error)
    app.add_exception_handler(Exception, _unexpected)
