# Root module of the `prod` stage: its own state, its own provider settings, its config from config/prod.yaml.
locals {
  stage_config = yamldecode(file("${path.module}/../../config/prod.yaml"))
  # Promotion: `-var image_tag=<tag>` deploys exactly the image tested in the previous stage.
  config = var.image_tag == null ? local.stage_config : merge(local.stage_config, {
    service = merge(local.stage_config.service, { image_tag = var.image_tag })
  })
  # One image for every stage: the shared repository lives in the ci (tooling) account.
  image_account = yamldecode(file("${path.module}/../../config/ci.yaml")).account
}

module "stage" {
  source         = "../../modules/stage"
  config         = local.config
  service_name   = "sk-api-py-fastapi"
  container_port = 8000
  health_path    = "/healthz"
  repository_url = "${local.image_account}.dkr.ecr.${local.config.region}.amazonaws.com/sk-api-py-fastapi"
  run_tasks      = var.run_tasks
}

module "deploy_access" {
  source               = "../../modules/deploy_access"
  name                 = "sk-api-py-fastapi-prod"
  stage                = "prod"
  account              = local.config.account
  github_repository    = "OWNER/sk-api-py-fastapi"
  create_oidc_provider = local.config.github.create_oidc_provider
}

variable "image_tag" {
  type        = string
  default     = null
  description = "Override config/<stage>.yaml service.image_tag (the pipeline passes the tested image)"
}

variable "run_tasks" {
  type        = bool
  default     = true
  description = "false on local emulators (make deploy): they do not run containers"
}

output "deploy_role_arn" {
  value = module.deploy_access.role_arn
}

output "load_balancer_dns" {
  value = module.stage.load_balancer_dns
}
