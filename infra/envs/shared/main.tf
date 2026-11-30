# Resources shared by all stages, applied once with the ci (tooling) account: the image repository.
locals {
  config = yamldecode(file("${path.module}/../../config/ci.yaml"))
}

locals {
  # The stg and prod accounts pull the image that was tested in ci.
  pull_accounts = sort(distinct([
    for s in ["stg", "prod"] : yamldecode(file("${path.module}/../../config/${s}.yaml")).account
    if yamldecode(file("${path.module}/../../config/${s}.yaml")).account != local.config.account
  ]))
}

module "shared" {
  source        = "../../modules/shared"
  service       = "sk-api-py-fastapi"
  pull_accounts = local.pull_accounts
}

output "repository_url" {
  value = module.shared.repository_url
}
