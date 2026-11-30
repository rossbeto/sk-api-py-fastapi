#!/usr/bin/env bash
# Smoke test of the built image: the compose stack (Postgres, migrate, app) under a unique project name with
# ephemeral host ports (parallel runs never clash), wait for the healthchecks, run the contract test, tear down.
set -euo pipefail
cd "$(dirname "$0")/.."
image=${1:-sk-api-py-fastapi:local}
project="sk-api-py-fastapi-smoke-$$"
export IMAGE="$image" APP_PORT="" DB_PORT_HOST=""
compose() { docker compose -p "$project" "$@"; }
trap 'compose down -v --remove-orphans >/dev/null 2>&1 || true' EXIT
if ! compose up -d --no-build --wait --wait-timeout 180 app; then
  compose logs --no-color --tail 60 >&2
  exit 1
fi
address=$(compose port app 8000)
echo "smoke: app on http://$address"
scripts/contract.sh "http://$address"
echo "smoke: contract test passed"

