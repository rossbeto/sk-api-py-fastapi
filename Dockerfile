# syntax=docker/dockerfile:1
# Multi-stage: uv builds a virtualenv from the lock file; the runtime image has no build tools, runs as a non-root
# user with a read-only root file system, and takes the family's commands: serve (default) | migrate | healthcheck.
ARG PYTHON_VERSION=3.14

FROM ghcr.io/astral-sh/uv:0.11.3 AS uv

FROM python:${PYTHON_VERSION}-slim-trixie AS build
COPY --from=uv /uv /bin/uv
ENV UV_COMPILE_BYTECODE=1 UV_LINK_MODE=copy UV_PYTHON_DOWNLOADS=never UV_PROJECT_ENVIRONMENT=/app/.venv
WORKDIR /app
COPY pyproject.toml uv.lock ./
RUN --mount=type=cache,target=/root/.cache/uv uv sync --frozen --no-dev --no-install-project
COPY README.md ./
COPY src ./src
RUN --mount=type=cache,target=/root/.cache/uv uv sync --frozen --no-dev --no-editable

FROM python:${PYTHON_VERSION}-slim-trixie AS runtime
ARG VERSION=dev
LABEL org.opencontainers.image.title="sk-api-py-fastapi" \
      org.opencontainers.image.description="sk-api-py-fastapi: generated from the skeletons catalog" \
      org.opencontainers.image.version="${VERSION}"
RUN useradd --uid 10001 --no-create-home --shell /usr/sbin/nologin app
WORKDIR /app
COPY --from=build /app/.venv /app/.venv
COPY config ./config
COPY alembic.ini ./
COPY migrations ./migrations
ENV PATH=/app/.venv/bin:$PATH PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1 VERSION=${VERSION} APP_ENV=prod
USER 10001
EXPOSE 8000
HEALTHCHECK --interval=10s --timeout=3s --start-period=10s --retries=3 \
  CMD ["python", "-m", "sk_api_py_fastapi", "healthcheck"]
ENTRYPOINT ["python", "-m", "sk_api_py_fastapi"]
CMD ["serve"]
