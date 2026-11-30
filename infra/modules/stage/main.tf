# One deployment stage (ci, stg or prod): the same modules, sized by that stage's config.
locals {
  name    = "${var.service_name}-${var.config.stage}"
  db_name = replace(var.service_name, "-", "_")
}

module "network" {
  source       = "../network"
  name         = local.name
  region       = var.config.region
  cidr         = var.config.network.cidr
  az_count     = var.config.network.az_count
  nat_gateways = var.config.network.nat_gateways
  flow_logs    = var.config.network.flow_logs
}

module "data" {
  source      = "../data"
  count       = var.config.database == null ? 0 : 1
  name        = local.name
  db_name     = local.db_name
  vpc_id      = module.network.vpc_id
  subnet_ids  = module.network.data_subnet_ids
  retain_data = var.config.retain_data
  database    = var.config.database
}

module "service" {
  source            = "../service"
  name              = local.name
  stage             = var.config.stage
  region            = var.config.region
  vpc_id            = module.network.vpc_id
  public_subnet_ids = module.network.public_subnet_ids
  app_subnet_ids    = module.network.app_subnet_ids
  repository_url    = var.repository_url
  container_port    = var.container_port
  health_path       = var.health_path
  certificate_arn   = var.config.certificate_arn
  retain_data       = var.config.retain_data
  access_logs       = var.config.stage != "ci"
  run_tasks         = var.run_tasks
  service           = var.config.service
  alarms            = var.config.alarms
  waf               = var.config.waf
  database = var.config.database == null ? null : {
    address           = module.data[0].address
    port              = module.data[0].port
    db_name           = local.db_name
    secret_arn        = module.data[0].secret_arn
    security_group_id = module.data[0].security_group_id
  }
}
