#!/usr/bin/env bash
# localsim (D-84): the ECS deploy simulated on a local AWS emulator, then the task definition run locally.
#   scripts/sim.sh up|smoke|down        (make sim-up / sim-smoke / sim-down; AWS_TARGET=floci|aws-emulator)
#
# up:   1. start the emulator and apply infra/ (envs/shared + envs/ci) to it: ECR, ECS service with zero tasks
#          (emulators run no Fargate tasks), RDS with its managed secret, load balancer
#       2. push the image to the emulator's ECR when it accepts pushes (otherwise the local tag is used)
#       3. read the service's task definition back: its environment and its secrets (resolved in the emulator's
#          Secrets Manager); write them to .sim/task.env
#       4. start Postgres with that password, run `migrate`, then the app with the task's environment
# Limits: no load balancer traffic, no IAM evaluation, the database is the compose one (README "localsim").
set -euo pipefail
cd "$(dirname "$0")/.."
cmd=${1:-up}
target=${AWS_TARGET:-floci}
stage=ci
service=sk-api-py-fastapi
region=$(awk '/^region:/ {print $2}' "infra/config/$stage.yaml")
image=${IMAGE:-sk-api-py-fastapi:local}
url="http://127.0.0.1:13101"
# shellcheck disable=SC1090 # the environment is generated per target
awsx() { ( . <(infra/scripts/aws-env.sh "$target" "$region") && aws "$@" ); }
sim() { docker compose -f compose.sim.yaml "$@"; }

up() {
  [ "$target" != aws ] || { echo "refused: localsim never talks to real AWS" >&2; exit 3; }
  docker image inspect "$image" >/dev/null 2>&1 || { echo "no image $image: run make docker-build" >&2; exit 1; }
  make -C infra emu-up AWS_TARGET="$target"
  make -C infra deploy STAGE="$stage" AWS_TARGET="$target"

  sim_image=$image
  repo=$(awsx ecr describe-repositories --repository-names "$service" --query 'repositories[0].repositoryUri' --output text 2>/dev/null || true)
  if [ -n "$repo" ] && [ "$repo" != None ] && docker tag "$image" "$repo:sim" && docker push -q "$repo:sim" >/dev/null 2>&1; then
    sim_image="$repo:sim"
    echo "localsim: pushed $sim_image"
  else
    echo "localsim: the emulator's ECR does not accept pushes here; running the local image $image"
  fi

  cluster=$(awsx ecs list-clusters --query "clusterArns[?contains(@, '$service-$stage')] | [0]" --output text)
  [ -n "$cluster" ] && [ "$cluster" != None ] || { echo "localsim: no ECS cluster $service-$stage in the emulator" >&2; exit 1; }
  svc=$(awsx ecs list-services --cluster "$cluster" --query 'serviceArns[0]' --output text)
  taskdef=$(awsx ecs describe-services --cluster "$cluster" --services "$svc" --query 'services[0].taskDefinition' --output text)
  echo "localsim: task definition $taskdef"

  mkdir -p .sim && chmod 700 .sim
  : > .sim/task.env && chmod 600 .sim/task.env
  awsx ecs describe-task-definition --task-definition "$taskdef" \
    --query 'taskDefinition.containerDefinitions[0].environment[].[name,value]' --output text |
    awk -F'\t' 'NF == 2 {print $1 "=" $2}' >> .sim/task.env
  [ -s .sim/task.env ] || { echo "localsim: the task definition has no environment" >&2; exit 1; }

  while IFS=$'\t' read -r name value_from; do
    [ -n "$name" ] || continue
    key=$(awk -F: '{print $(NF-2)}' <<<"$value_from")   # arn:...:secret:<id>:<json key>::
    arn=${value_from%":$key::"}
    json=$(awsx secretsmanager get-secret-value --secret-id "$arn" --query SecretString --output text 2>/dev/null || true)
    value=$(sed -n "s/.*\"$key\" *: *\"\([^\"]*\)\".*/\1/p" <<<"$json")
    if [ -z "$value" ]; then
      value=$(head -c 18 /dev/urandom | od -An -tx1 | tr -d ' \n')
      awsx secretsmanager put-secret-value --secret-id "$arn" \
        --secret-string "{\"username\":\"appadmin\",\"$key\":\"$value\"}" >/dev/null
      echo "localsim: the emulator left $name empty; stored a generated value in its Secrets Manager"
    fi
    echo "$name=$value" >> .sim/task.env
  done < <(awsx ecs describe-task-definition --task-definition "$taskdef" \
    --query 'taskDefinition.containerDefinitions[0].secrets[].[name,valueFrom]' --output text)

  get() { sed -n "s/^$1=//p" .sim/task.env | tail -1; }
  SIM_DB_NAME=$(get DB_NAME); SIM_DB_USER=$(get DB_USER); SIM_DB_PASSWORD=$(get DB_PASSWORD)
  export SIM_IMAGE=$sim_image SIM_DB_NAME SIM_DB_USER SIM_DB_PASSWORD
  [ -n "$SIM_DB_PASSWORD" ] || { echo "localsim: no DB_PASSWORD secret in the task definition" >&2; exit 1; }
  if ! sim up -d --wait --wait-timeout 180 app; then
    sim logs --no-color --tail 60 >&2
    exit 1
  fi
  echo "localsim: $url (APP_ENV=localsim, environment from $taskdef)"
}

case "$cmd" in
  up) up ;;
  smoke) scripts/contract.sh "$url" ;;
  down)
    SIM_IMAGE=x SIM_DB_NAME=x SIM_DB_USER=x SIM_DB_PASSWORD=x sim down -v --remove-orphans || true
    make -C infra destroy STAGE="$stage" AWS_TARGET="$target" || true
    make -C infra emu-down
    rm -rf .sim ;;
  *) echo "usage: scripts/sim.sh up|smoke|down" >&2; exit 2 ;;
esac

