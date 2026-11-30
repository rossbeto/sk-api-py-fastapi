# sk-api-py-fastapi Infra

sk-api-py-fastapi Infra: generated from the skeletons catalog

Generated from the `iac-terraform` template of the skeletons catalog: Terraform (OpenTofu-compatible HCL) that
deploys the **standard service shape** for the container service `sk-api-py-fastapi` in three stages, **ci**,
**stg** and **prod**. It builds the same resources as the `iac-cdk-py` template, from the same config format.

## Quick start

```bash
make ci             # init, fmt check, validate, tflint, Trivy, terraform test, config-check
make emu-up         # a local AWS emulator (Floci by default; AWS_TARGET=aws-emulator for the other one)
make deploy STAGE=ci
make destroy STAGE=ci && make emu-down
```

Docker is the only requirement: Terraform 1.17, tflint 0.66 and Trivy 0.76 run from pinned images
(`scripts/tf.sh`; set `TF_LOCAL=1` to use a local `terraform`). The AWS provider is cached across runs.

## Layout: one root per stage

```
config/<stage>.yaml   the stage's sizes and protection (read with yamldecode; same format as iac-cdk-py)
envs/shared/          the ECR repository (applied once, with the ci/tooling account)
envs/ci|stg|prod/     one root module each: its own state (S3 + native lockfile), provider, default tags
modules/stage/        composes network, data and service; validates the prod rules
modules/network/      VPC over explicit AZs, public/app/data subnets, NAT gateways, flow logs
modules/data/         RDS Postgres 17 with an RDS-managed master secret (no password in state or files)
modules/service/      ECS cluster, Fargate service behind an ALB, logs, autoscaling, alarms → SNS, WAF
```

A root per stage (not workspaces): each stage has its own state, backend and provider settings, and a pull request
shows exactly which stage changes. The prod rules (3 AZs, NAT per AZ, flow logs, ≥ 2 on-demand tasks, enhanced
Container Insights, Multi-AZ protected database with ≥ 30 days of backups, alarms, WAF in block mode, HTTPS, data
retained) are variable validations in `modules/stage`, checked at plan time, and also in `config/config-check.toml`,
checked in review.

## Tests

`terraform test` runs in plan mode with a mocked AWS provider (no credentials): every stage file plans; six unsafe
prod variants are refused; network, data and service each assert their own resources (HTTPS redirect, WAF block
in prod, the password injected from Secrets Manager and never an environment value, no tasks on emulators).
Accepted Trivy findings are in `.trivyignore`, each with a reason.

## Real AWS (a manual step)

1. Replace the account IDs, Region and certificate ARNs in `config/*.yaml`, and the state bucket names in
   `envs/*/backend.tf` (one bucket per account, versioned and encrypted).
2. With credentials for the stage's account: `ALLOW_REAL_AWS=yes make plan STAGE=ci`, then
   `terraform -chdir=envs/ci apply`. `allowed_account_ids` stops a run with the wrong credentials.

The catalog never applies to real AWS for you: `make deploy` refuses `AWS_TARGET=aws`.

## Local emulators: what was observed (ci stage, 2026-11-24)

`make deploy` writes a gitignored `emulator_override.tf` per root (local state in `.emulator/`, the emulator's
account, no default tags, path-style S3) and applies with `run_tasks=false` (emulators do not run containers).

| Root | Floci 2.5.0 | AWS Emulator 1.0.598 |
|---|---|---|
| shared | 2 resources applied | 2 resources applied |
| ci | 44 resources applied (RDS `available`, managed secret created) | 44 resources applied; `make destroy` removes all |
