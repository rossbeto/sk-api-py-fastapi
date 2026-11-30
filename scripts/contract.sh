#!/usr/bin/env bash
# The API family contract test (tests/contract/*.hurl) against a running stack, from the pinned hurl image.
#   scripts/contract.sh http://127.0.0.1:13100
set -euo pipefail
cd "$(dirname "$0")/.."
base=${1:?usage: scripts/contract.sh <base url>}
if [ "${TOOLCHAIN:-docker}" = local ] && command -v hurl >/dev/null; then
  exec hurl --test --color --variable "base=$base" tests/contract/*.hurl
fi
exec docker run --rm --network host -v "$PWD/tests/contract:/contract:ro" \
  ghcr.io/orange-opensource/hurl:8.1.0 --test --variable "base=$base" /contract/api.hurl

