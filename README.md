# sk-api-py-fastapi

sk-api-py-fastapi: generated from the skeletons catalog

Generated from the `api-py-fastapi` template of the skeletons catalog: the **API family** starter in Python.
FastAPI on uvicorn (run directly, no Gunicorn: ECS scales tasks), SQLAlchemy Core on psycopg 3 with a bounded pool,
Alembic migrations, JSON logs with request ids, RFC 9457 problems, and Terraform for ECS Fargate in `infra/`.

> Generated in the catalog's generation pass (2026-11-30) and **not yet verified** by the catalog harness.

## Quick start

```bash
make setup      # uv sync (Python 3.14)
make quick      # lint + unit tests + config-check + infra checks (no Docker stack)
make up         # local mode: http://127.0.0.1:13100/api/v1/items
make contract   # the family's contract test against it
make down
```

## Endpoints (the API family contract)

| Path | Database | Returns |
|---|---|---|
| `GET /api/v1/ping` | no | `{"message": "pong", "service", "version", "env"}` |
| `GET /api/v1/items?limit=N` | yes | `{"items": [{"id", "name", "created_at"}], "count"}`; `limit` 1–100 (default 20), otherwise `422` |
| `GET /healthz` | no | `{"status": "ok"}`: liveness (Docker `HEALTHCHECK`, load balancer) |
| `GET /readyz` | yes (2 s) | `{"status": "ready"}` or `503` |

Errors are RFC 9457 problem details (`application/problem+json`). The contract is `contract/openapi.yaml`;
`tests/contract/api.hurl` checks a running stack against it (`make smoke`, `make contract`, `make sim-smoke`).
The same contract, Makefile targets and tests exist in the catalog's other `api-*` templates (Python, Go, Java,
.NET, Rust), so the languages can be compared one to one.

## Three modes

| Mode | `APP_ENV` | Start | What runs |
|---|---|---|---|
| **local** | `local` | `make up` (stop: `make down`) | compose: `postgres:18` + `migrate` (one shot) + the app on http://127.0.0.1:13100 |
| **localsim** | `localsim` | `make sim-up`, `make sim-smoke`, `make sim-down` | Terraform (`infra/`) applied to a local AWS emulator (Floci, or `AWS_TARGET=aws-emulator`), then the ECS task definition run locally on http://127.0.0.1:13101 |
| **cloud** | `ci` / `stg` / `prod` | `make -C infra ci`; real deploys by the pipeline | ECS Fargate behind an ALB, RDS Postgres, ECR (`infra/`) |

**One image, three commands:** `serve` (default), `migrate` (apply the migrations with Alembic, then
exit) and `healthcheck`. The app never migrates on start: compose runs `migrate` first, and the deploy pipeline
runs it as a one-off ECS task (`scripts/run-migrations.sh`) before the service update.

**Configuration:** environment variables, with the defaults per environment in `config/<APP_ENV>.env` (inside the
image). The task definition sets `APP_ENV`, `LOG_FORMAT` and the database location; ECS injects `DB_PASSWORD` from
Secrets Manager. A value starting with `secretsmanager:` is a reference, treated as "not set": a deployed
environment refuses to start without the real value. `make config-check` checks the five files.

### localsim: what it proves and what it does not

| Proven | Not proven (emulator limits) |
|---|---|
| `infra/` applies (ECR, ECS cluster/service/task definition, RDS, secret, ALB, IAM) | Fargate tasks: emulators run none, so the service has zero tasks there |
| The app starts with the task definition's exact environment and its secret (variable names, port, command) | Load balancer traffic, IAM policy evaluation, security groups |
| `migrate` + `serve` with the deployed configuration (JSON logs, `APP_ENV` rules) | RDS itself: the database is a compose Postgres (password from the emulated secret) |

If the emulator's ECR refuses pushes, the local image tag is used (the script says so). If the emulated RDS
leaves its managed secret empty, the script stores a generated password in the emulator's Secrets Manager.

## Commands

| Target | Does | Level |
|---|---|---|
| `make setup` | toolchain and dependencies | quick |
| `make lint` | formatter check + linters | quick |
| `make test` | unit tests (in process, fake repository), coverage ≥ 80 % | quick |
| `make config-check` | the five env files | quick |
| `make infra-ci` | `infra/`: fmt, validate, tflint, Trivy, `terraform test` (mocked provider) | quick |
| `make quick` | all of the above: no compose stack, no Testcontainers | quick |
| `make test-int` | one Testcontainers Postgres: migrations, the items query, readiness | full |
| `make docker-build` / `make smoke` | build the image / run it in compose + the contract test | full |
| `make ci` | `quick` + `test-int` + `docker-build` + `smoke` + `workflow-lint` | full |
| `make up` / `make down` / `make contract` | local mode | |
| `make sim-up` / `make sim-smoke` / `make sim-down` | localsim mode (slow; never in `make ci`) | slow |

## Cloud (AWS)

`infra/` is the catalog's `iac-terraform` template rendered for this service (container port 8000, health check
`/healthz`, RDS Postgres with a managed secret); see `infra/README.md`. Nothing here deploys to real AWS by itself:
`.github/workflows/deploy.yml` builds the image once and promotes it ci → stg → prod after the one-time setup
(the catalog's USER-ACTIONS U-09), running `migrate` as a one-off task before each service update.


## Layout

```
src/sk_api_py_fastapi/
  __main__.py   the image's commands: serve | migrate | healthcheck
  main.py       wiring: settings -> logging -> repository -> app (request id + access log middleware)
  api.py        the routes (plain `def`: database calls run in FastAPI's thread pool, never on the event loop)
  problems.py   RFC 9457 problem details
  items.py      the domain: Item, the ItemRepository port (framework-free; import-linter checks it)
  db.py         the Postgres adapter (SQLAlchemy Core, psycopg 3)
  config.py     settings: variables win over config/<APP_ENV>.env; rules per environment
migrations/     Alembic (0001: the items table + the seed rows)
tests/unit/     in process with a fake repository; settings; the OpenAPI contract paths
tests/integration/  one Postgres container: migrations, the query, readiness
```

Add a migration: `uv run alembic revision -m "what"`, edit it, `make migrate` (local) / `make test-int`.
