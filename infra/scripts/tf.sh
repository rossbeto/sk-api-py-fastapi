#!/usr/bin/env bash
# Run Terraform, tflint or Trivy from pinned container images: nothing is installed on the host, no sudo.
# TF_LOCAL=1 uses a local `terraform` binary instead of the image.
#   scripts/tf.sh terraform <args>      scripts/tf.sh tflint <args>      scripts/tf.sh trivy <args>
# Extra `docker run` options can be passed in TF_DOCKER_OPTS (used by `make deploy` for the emulator).
set -euo pipefail
cd "$(dirname "$0")/.."
TERRAFORM_IMAGE=hashicorp/terraform:1.17.2
TFLINT_IMAGE=ghcr.io/terraform-linters/tflint:v0.66.0
TRIVY_IMAGE=aquasec/trivy:0.76.2
tool=${1:?terraform|tflint|trivy}; shift
cache="${XDG_CACHE_HOME:-$HOME/.cache}/skeletons"
mkdir -p "$cache/terraform-plugins" "$cache/tflint" "$cache/trivy"
# shellcheck disable=SC2206
extra=(${TF_DOCKER_OPTS:-})
run() {
  docker run --rm -u "$(id -u):$(id -g)" -e HOME=/tmp -v "$PWD:/work" -w /work "${extra[@]}" "$@"
}
case "$tool" in
  terraform)
    if [ "${TF_LOCAL:-0}" = 1 ]; then
      TF_PLUGIN_CACHE_DIR="$cache/terraform-plugins" exec terraform "$@"
    fi
    run -e TF_IN_AUTOMATION=1 -e TF_PLUGIN_CACHE_DIR=/cache/plugins -e TF_PLUGIN_CACHE_MAY_BREAK_DEPENDENCY_LOCK_FILE=1 \
      -v "$cache/terraform-plugins:/cache/plugins" "$TERRAFORM_IMAGE" "$@" ;;
  tflint)
    run -v "$cache/tflint:/tmp/.tflint.d" "$TFLINT_IMAGE" "$@" ;;
  trivy)
    run -v "$cache/trivy:/tmp/.cache/trivy" "$TRIVY_IMAGE" --cache-dir /tmp/.cache/trivy "$@" ;;
  *) echo "unknown tool $tool" >&2; exit 2 ;;
esac
