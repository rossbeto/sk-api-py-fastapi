"""Settings per environment: file defaults, variables win, references are not values, deployed rules."""

from __future__ import annotations

from pathlib import Path
from typing import Any

import pytest
from pydantic import ValidationError

from sk_api_py_fastapi.config import Settings, get_settings, load_settings

ROOT = Path(__file__).resolve().parents[2]
DEPLOYED_OK = {
    "db_host": "db.internal",
    "db_password": "s3cret",
    "db_sslmode": "require",
    "log_format": "json",
}


def make(**values: Any) -> Settings:
    return Settings(_env_file=None, **values)  # type: ignore[call-arg]


@pytest.mark.parametrize("env", ["local", "localsim", "ci", "stg", "prod"])
def test_every_env_file_loads_with_what_the_platform_injects(
    env: str, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.chdir(ROOT)
    monkeypatch.setenv("APP_ENV", env)
    if env != "local":
        monkeypatch.setenv("DB_PASSWORD", "injected")
        monkeypatch.setenv("DB_HOST", "db.internal")
    settings = load_settings()
    assert settings.app_env == env
    assert settings.port == 8000


def test_variables_win_over_the_file(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.chdir(ROOT)
    monkeypatch.setenv("APP_ENV", "local")
    monkeypatch.setenv("DB_POOL_MAX", "7")
    assert load_settings().db_pool_max == 7


def test_a_reference_is_not_a_value() -> None:
    assert make(db_password="secretsmanager:x/ci/db").db_password is None
    assert make(db_password="").password == ""
    assert make(db_password="real").password == "real"


@pytest.mark.parametrize("env", ["ci", "stg", "prod"])
def test_deployed_rules(env: str) -> None:
    assert make(app_env=env, **DEPLOYED_OK).app_env == env
    for broken, message in [
        ({"db_host": ""}, "DB_HOST"),
        ({"db_password": "secretsmanager:x"}, "DB_PASSWORD"),
        ({"db_sslmode": "disable"}, "DB_SSLMODE"),
        ({"log_format": "text"}, "LOG_FORMAT"),
    ]:
        with pytest.raises(ValidationError, match=message):
            make(app_env=env, **{**DEPLOYED_OK, **broken})


def test_localsim_needs_the_password() -> None:
    with pytest.raises(ValidationError, match="DB_PASSWORD"):
        make(app_env="localsim")
    assert make(app_env="localsim", db_password="x").app_env == "localsim"


def test_bounds() -> None:
    with pytest.raises(ValidationError):
        make(app_env="local", db_pool_max=0)
    with pytest.raises(ValidationError):
        make(app_env="bogus")


def test_get_settings_is_cached(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.chdir(ROOT)
    monkeypatch.setenv("APP_ENV", "local")
    get_settings.cache_clear()
    assert get_settings() is get_settings()
    get_settings.cache_clear()
