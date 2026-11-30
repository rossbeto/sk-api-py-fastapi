"""The contract file, the entrypoint, the database URL and the JSON log format."""

from __future__ import annotations

import json
import logging
from pathlib import Path

import pytest
import yaml
from fastapi.testclient import TestClient
from pydantic import SecretStr

from sk_api_py_fastapi import __main__ as entry
from sk_api_py_fastapi import logs
from sk_api_py_fastapi.config import Settings
from sk_api_py_fastapi.db import database_url

ROOT = Path(__file__).resolve().parents[2]


def test_the_app_serves_exactly_the_contract_paths(client: TestClient) -> None:
    contract = yaml.safe_load((ROOT / "contract" / "openapi.yaml").read_text())
    served = client.app.openapi()  # type: ignore[attr-defined]
    assert set(served["paths"]) == set(contract["paths"])
    for path, operations in contract["paths"].items():
        assert set(operations) == set(served["paths"][path]), path


def test_entrypoint_rejects_unknown_commands(capsys: pytest.CaptureFixture[str]) -> None:
    assert entry.main(["bogus"]) == 2
    assert "serve|migrate|healthcheck" in capsys.readouterr().err


def test_healthcheck_fails_without_a_server() -> None:
    assert entry.healthcheck(port=9) == 1


def test_database_url() -> None:
    settings = Settings(
        app_env="local", db_host="h", db_user="u", db_password=SecretStr("p w"), _env_file=None
    )  # type: ignore[call-arg]
    url = database_url(settings)
    assert url.drivername == "postgresql+psycopg"
    assert (url.host, url.username, url.password, url.database) == (
        "h",
        "u",
        "p w",
        settings.db_name,
    )
    assert url.query["connect_timeout"] == "2"
    assert url.query["sslmode"] == "require"


def test_json_log_line(capsys: pytest.CaptureFixture[str]) -> None:
    logs.configure(level="INFO", fmt="json", service="svc", env="ci", version="1")
    logging.getLogger("t").info("hello", extra={"request_id": "r1"})
    line = json.loads(capsys.readouterr().out.strip().splitlines()[-1])
    assert line["message"] == "hello"
    assert (line["service"], line["env"], line["request_id"], line["level"]) == (
        "svc",
        "ci",
        "r1",
        "info",
    )
    logs.configure(level="INFO", fmt="text", service="svc", env="local", version="1")
