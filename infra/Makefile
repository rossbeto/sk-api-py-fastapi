# sk-api-py-fastapi Infra: the skeleton contract for IaC (masterplan §4.1, §6). `make help` lists the targets.
# Terraform, tflint and Trivy run from pinned container images (scripts/tf.sh): Docker is the only requirement.
.DEFAULT_GOAL := help
.PHONY: help setup fmt lint validate tflint trivy test config-check plan emu-up emu-down deploy destroy ci deploy-shared-aws deploy-aws

STAGE ?= ci
IMAGE_TAG ?= latest
AWS_TARGET ?= floci
TF := scripts/tf.sh terraform
ROOTS := envs/shared envs/ci envs/stg envs/prod
MODULES := modules/network modules/data modules/service modules/shared modules/deploy_access modules/stage
REGION = $(shell awk '/^region:/ {print $$2}' config/$(STAGE).yaml)

help: ## List targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-14s %s\n", $$1, $$2}'

setup: ## Initialise every root and module without a backend (downloads the AWS provider once, cached)
	@for d in $(ROOTS) $(MODULES); do $(TF) -chdir=$$d init -backend=false -input=false >/dev/null || exit 1; done
	@echo "initialised $(words $(ROOTS) $(MODULES)) directories"

fmt: ## Format all HCL
	$(TF) fmt -recursive

lint: validate tflint trivy ## fmt check, validate, tflint, Trivy config scan
	$(TF) fmt -check -recursive

validate: ## terraform validate for every root and module
	@for d in $(ROOTS) $(MODULES); do $(TF) -chdir=$$d validate -no-color >/dev/null || exit 1; echo "valid: $$d"; done

tflint: ## tflint (terraform + aws rule sets) on every directory
	scripts/tf.sh tflint --init >/dev/null
	scripts/tf.sh tflint --recursive --config /work/.tflint.hcl

trivy: ## Trivy misconfiguration scan (HIGH and CRITICAL fail; accepted findings in .trivyignore)
	scripts/tf.sh trivy config --quiet --exit-code 1 --severity HIGH,CRITICAL --ignorefile .trivyignore --skip-dirs '**/.terraform' .

test: ## terraform test (plan only, mocked provider, no credentials) for every module
	@for d in $(MODULES); do echo "== $$d"; $(TF) -chdir=$$d test -no-color || exit 1; done

config-check: ## Validate config/{ci,stg,prod}.yaml (parity, no secrets, prod invariants)
	uv run --quiet --with pyyaml python scripts/config_check.py

plan: ## terraform plan for STAGE against real AWS (needs your credentials and ALLOW_REAL_AWS=yes)
	@[ "$$ALLOW_REAL_AWS" = yes ] || { echo "refused: set ALLOW_REAL_AWS=yes to talk to real AWS"; exit 3; }
	terraform -chdir=envs/$(STAGE) init -input=false && terraform -chdir=envs/$(STAGE) plan

emu-up: ## Start the local AWS emulator: AWS_TARGET=floci|aws-emulator
	scripts/emu.sh up $(AWS_TARGET)

emu-down: ## Stop the local AWS emulators
	scripts/emu.sh down

deploy: ## Apply envs/shared + envs/STAGE to the local emulator (local state in .emulator/)
	scripts/tf-emulator.sh apply $(AWS_TARGET) $(REGION) envs/shared envs/$(STAGE)

destroy: ## Destroy STAGE (and shared) on the local emulator
	scripts/tf-emulator.sh destroy $(AWS_TARGET) $(REGION) envs/$(STAGE) envs/shared

deploy-shared-aws: ## Real AWS: apply envs/shared (ci account; ALLOW_REAL_AWS=yes; TF_LOCAL=1 in CI)
	@[ "$$ALLOW_REAL_AWS" = yes ] || { echo "refused: set ALLOW_REAL_AWS=yes (the deploy pipeline does; see the README)"; exit 3; }
	$(TF) -chdir=envs/shared init -input=false
	$(TF) -chdir=envs/shared apply -input=false -auto-approve

deploy-aws: ## Real AWS: apply envs/STAGE with IMAGE_TAG (ALLOW_REAL_AWS=yes; used by the deploy pipeline)
	@[ "$$ALLOW_REAL_AWS" = yes ] || { echo "refused: set ALLOW_REAL_AWS=yes (the deploy pipeline does; see the README)"; exit 3; }
	$(TF) -chdir=envs/$(STAGE) init -input=false
	$(TF) -chdir=envs/$(STAGE) apply -input=false -auto-approve -var image_tag=$(IMAGE_TAG)

ci: setup lint test config-check ## Everything the PR pipeline runs
