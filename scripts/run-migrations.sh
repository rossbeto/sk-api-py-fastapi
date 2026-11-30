#!/usr/bin/env bash
# Cloud migrations (D-82), run by the deploy pipeline before the service update:
#   scripts/run-migrations.sh <stage> <image tag>
# Registers a one-off "<family>-migrate" task definition (the service's, with the new image and the `migrate`
# command), runs it on Fargate in the service's subnets and security group, waits, and fails on a non-zero exit.
# On the very first deploy there is no service yet: it prints ran=false (GITHUB_OUTPUT) and the pipeline runs it
# again after the deploy. Needs the AWS CLI and python3 (both on GitHub's runners) and the stage's credentials.
set -euo pipefail
stage=${1:?stage}; tag=${2:?image tag}
service=sk-api-py-fastapi
out=${GITHUB_OUTPUT:-/dev/null}
cluster="$service-$stage-cluster"
svc=$(aws ecs list-services --cluster "$cluster" --query "serviceArns[?contains(@, '$service-$stage')] | [0]" --output text 2>/dev/null || true)
if [ -z "$svc" ] || [ "$svc" = None ]; then
  echo "no service in $cluster yet (first deploy): migrations run after it exists"
  echo "ran=false" >> "$out"
  exit 0
fi
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
current=$(aws ecs describe-services --cluster "$cluster" --services "$svc" --query 'services[0].taskDefinition' --output text)
aws ecs describe-task-definition --task-definition "$current" --query taskDefinition > "$work/current.json"
python3 - "$work/current.json" "$tag" > "$work/migrate.json" <<'PY'
import json
import sys

td = json.load(open(sys.argv[1], encoding="utf-8"))
keep = ("taskRoleArn", "executionRoleArn", "networkMode", "containerDefinitions", "volumes",
        "requiresCompatibilities", "cpu", "memory", "runtimePlatform")
out = {k: td[k] for k in keep if k in td}
out["family"] = td["family"] + "-migrate"
container = out["containerDefinitions"][0]
container["image"] = container["image"].rsplit(":", 1)[0] + ":" + sys.argv[2]
container["command"] = ["migrate"]
for key in ("portMappings", "healthCheck"):
    container.pop(key, None)
print(json.dumps(out))
PY
arn=$(aws ecs register-task-definition --cli-input-json "file://$work/migrate.json" --query taskDefinition.taskDefinitionArn --output text)
network=$(aws ecs describe-services --cluster "$cluster" --services "$svc" --query 'services[0].networkConfiguration' --output json)
task=$(aws ecs run-task --cluster "$cluster" --task-definition "$arn" --launch-type FARGATE \
  --network-configuration "$network" --started-by "migrate-$tag" --query 'tasks[0].taskArn' --output text)
echo "migrations: task $task ($arn)"
aws ecs wait tasks-stopped --cluster "$cluster" --tasks "$task"
code=$(aws ecs describe-tasks --cluster "$cluster" --tasks "$task" --query 'tasks[0].containers[0].exitCode' --output text)
echo "ran=true" >> "$out"
[ "$code" = 0 ] || { echo "migrations failed (exit $code): see the task's logs in CloudWatch" >&2; exit 1; }
echo "migrations: done"

