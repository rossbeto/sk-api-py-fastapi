# sk-api-py-fastapi: the API family contract in Python (FastAPI). `make help` lists the targets.
.DEFAULT_GOAL := help
.PHONY: help setup fmt lint test test-int run migrate audit config-check infra-ci quick up down docker-build smoke contract sim-up sim-smoke sim-down workflow-lint ci

UV ?= uv
APP_ENV ?= local
export APP_ENV

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

setup: ## Install dependencies (creates uv.lock: commit it) and the git hooks
	$(UV) sync
	-$(UV) run pre-commit install --hook-type pre-commit --hook-type commit-msg

fmt: ## Format and auto-fix
	$(UV) run ruff format .
	$(UV) run ruff check --fix .

lint: ## ruff (lint + format check), import-linter (layers), deptry (dependencies), mypy --strict
	$(UV) run ruff check .
	$(UV) run ruff format --check .
	$(UV) run lint-imports
	$(UV) run deptry src
	$(UV) run mypy

test: ## Unit tests in process (fake repository), coverage >= 80 %
	$(UV) run pytest -m "not integration" --cov --cov-report=term

test-int: ## One Testcontainers Postgres: alembic upgrade, the items query, readiness (needs Docker)
	timeout 600 $(UV) run pytest -m integration -p no:cacheprovider

run: ## Run on the host with reload (needs `make up` for the database, or DB_* variables)
	$(UV) run uvicorn sk_api_py_fastapi.main:create_app_from_env --factory --reload --host 127.0.0.1 --port 13100

migrate: ## Apply the migrations for APP_ENV (default local)
	$(UV) run python -m sk_api_py_fastapi migrate

audit: ## Known vulnerabilities in dependencies (needs network)
	$(UV) run pip-audit --progress-spinner off --skip-editable

# --- shared API family targets (templates/_fragments/apifam; contract in the phase 032 plan) -----------------
IMAGE ?= sk-api-py-fastapi:local
VERSION ?= $(shell git rev-parse --short HEAD 2>/dev/null || echo dev)
AWS_TARGET ?= floci

config-check: ## The five env files: same keys, no secret values, deployed/prod rules (stdlib Python)
	python3 scripts/config_check.py

infra-ci: ## infra/ checks: fmt, validate, tflint, Trivy, terraform test with a mocked provider (no AWS)
	$(MAKE) -C infra ci

quick: setup lint test config-check infra-ci ## The cheap level: no compose stack, no Testcontainers

up: ## Local mode: Postgres + migrate + app on http://127.0.0.1:13100
	VERSION=$(VERSION) docker compose up -d --build --wait --wait-timeout 300

down: ## Stop the local stack and remove its volumes
	docker compose down -v --remove-orphans

docker-build: ## Build the image ($(IMAGE), labelled with the git SHA)
	docker build --build-arg VERSION=$(VERSION) -t $(IMAGE) .

smoke: ## The built image in compose (ephemeral ports) + the contract test
	scripts/smoke.sh $(IMAGE)

contract: ## The contract test against the running local stack (make up first)
	scripts/contract.sh http://127.0.0.1:13100

sim-up: docker-build ## localsim: Terraform on the emulator, then the ECS task definition run locally (slow)
	AWS_TARGET=$(AWS_TARGET) IMAGE=$(IMAGE) scripts/sim.sh up

sim-smoke: ## localsim: the contract test against http://127.0.0.1:13101
	scripts/sim.sh smoke

sim-down: ## localsim: stop the stack, destroy the emulator deploy, stop the emulator
	AWS_TARGET=$(AWS_TARGET) scripts/sim.sh down

workflow-lint: ## actionlint (with shellcheck) on the GitHub workflows, from its pinned image
	docker run --rm -v "$(CURDIR):/repo" -w /repo rhysd/actionlint:1.7.9 -no-color

ci: quick test-int docker-build smoke workflow-lint ## Everything the PR pipeline runs (the full level)

