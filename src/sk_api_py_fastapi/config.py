"""Settings (API family contract): environment variables win over ``config/<APP_ENV>.env``.

A value starting with ``secretsmanager:`` (or ``ssm:``, ``env:``) is a reference, not a value: it counts as "not
set". Deployed environments (ci, stg, prod) refuse to start without the database host and password, and with
plain-text database connections or text logs.
"""

from __future__ import annotations

import os
from functools import lru_cache
from pathlib import Path
from typing import Any, Literal, Self

from pydantic import Field, SecretStr, field_validator, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

Environment = Literal["local", "localsim", "ci", "stg", "prod"]
DEPLOYED: frozenset[str] = frozenset({"ci", "stg", "prod"})
REFERENCE_PREFIXES = ("secretsmanager:", "ssm:", "env:")


def config_file(app_env: str) -> Path:
    return Path(os.environ.get("APP_CONFIG_DIR", "config")) / f"{app_env}.env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file_encoding="utf-8", extra="ignore", frozen=True)

    app_env: Environment = "prod"
    service_name: str = "sk-api-py-fastapi"
    version: str = "dev"
    port: int = Field(default=8000, ge=1, le=65535)
    log_level: Literal["DEBUG", "INFO", "WARNING", "ERROR"] = "INFO"
    log_format: Literal["text", "json"] = "json"
    db_host: str = ""
    db_port: int = Field(default=5432, ge=1, le=65535)
    db_name: str = "sk_api_py_fastapi"
    db_user: str = "sk_api_py_fastapi"
    db_password: SecretStr | None = None
    db_sslmode: Literal["disable", "prefer", "require", "verify-ca", "verify-full"] = "require"
    db_pool_max: int = Field(default=5, ge=1, le=100)

    @field_validator("db_password", mode="before")
    @classmethod
    def _reference_is_not_a_value(cls, value: Any) -> Any:
        if isinstance(value, str) and (value == "" or value.startswith(REFERENCE_PREFIXES)):
            return None
        return value

    @model_validator(mode="after")
    def _environment_rules(self) -> Self:
        problems = []
        if self.app_env in DEPLOYED:
            if not self.db_host:
                problems.append("DB_HOST is not set (the task definition sets it)")
            if self.db_sslmode in {"disable", "prefer"}:
                problems.append("DB_SSLMODE must require TLS")
            if self.log_format != "json":
                problems.append("LOG_FORMAT must be json")
        if self.app_env in DEPLOYED | {"localsim"} and self.db_password is None:
            problems.append("DB_PASSWORD is not set (ECS injects it from Secrets Manager)")
        if problems:
            raise ValueError(f"{self.app_env}: " + "; ".join(problems))
        return self

    @property
    def password(self) -> str:
        return self.db_password.get_secret_value() if self.db_password else ""


def load_settings(**overrides: Any) -> Settings:
    app_env = os.environ.get("APP_ENV", overrides.get("app_env", "prod"))
    overrides.setdefault("_env_file", config_file(app_env))
    return Settings(**overrides)


@lru_cache
def get_settings() -> Settings:
    return load_settings()
