"""The image's entrypoint: ``python -m sk_api_py_fastapi serve | migrate | healthcheck`` (API family contract)."""

from __future__ import annotations

import sys
import urllib.request
from pathlib import Path

USAGE = "usage: python -m sk_api_py_fastapi serve|migrate|healthcheck"


def serve() -> int:  # pragma: no cover - exercised by the smoke test
    import uvicorn  # noqa: PLC0415 - only the serve command needs the server

    from sk_api_py_fastapi.config import load_settings  # noqa: PLC0415

    settings = load_settings()
    uvicorn.run(
        "sk_api_py_fastapi.main:create_app_from_env",
        factory=True,
        host="0.0.0.0",  # noqa: S104 - inside the container; compose binds the host side to 127.0.0.1
        port=settings.port,
        log_config=None,
        access_log=False,
        server_header=False,
        proxy_headers=True,
        forwarded_allow_ips="*",
        timeout_graceful_shutdown=20,
    )
    return 0


def migrate() -> int:  # pragma: no cover - exercised by test-int and the smoke test
    from alembic import command  # noqa: PLC0415
    from alembic.config import Config  # noqa: PLC0415

    command.upgrade(Config(str(Path("alembic.ini"))), "head")
    return 0


def healthcheck(port: int = 8000) -> int:
    try:
        with urllib.request.urlopen(f"http://127.0.0.1:{port}/healthz", timeout=2) as response:
            return 0 if response.status == 200 else 1
    except OSError:
        return 1


def main(argv: list[str]) -> int:
    command = argv[0] if argv else "serve"
    commands = {"serve": serve, "migrate": migrate, "healthcheck": healthcheck}
    if command not in commands:
        print(USAGE, file=sys.stderr)
        return 2
    return commands[command]()


if __name__ == "__main__":  # pragma: no cover
    sys.exit(main(sys.argv[1:]))
