variable "service_name" {
  type = string
}

variable "container_port" {
  type = number
}

variable "health_path" {
  type = string
}

variable "repository_url" {
  type = string
}

variable "run_tasks" {
  type    = bool
  default = true
}

# config/<stage>.yaml, decoded. The same file format as the CDK template (masterplan §6.1), and the same rules:
# the validations below refuse an unsafe prod at plan time; make config-check refuses it in review.
variable "config" {
  type = object({
    stage           = string
    account         = string
    region          = string
    certificate_arn = string
    retain_data     = bool
    network = object({
      cidr         = string
      az_count     = number
      nat_gateways = number
      flow_logs    = bool
    })
    service = object({
      cpu                = number
      memory_mib         = number
      min_count          = number
      max_count          = number
      spot               = bool
      log_retention_days = number
      container_insights = string
      image_tag          = string
    })
    database = optional(object({
      instance_class        = string
      multi_az              = bool
      allocated_storage_gib = number
      backup_retention_days = number
      deletion_protection   = bool
      performance_insights  = bool
    }))
    alarms = object({
      enabled = bool
      email   = string
    })
    github = object({
      create_oidc_provider = bool
    })
    waf = string
  })

  validation {
    condition     = contains(["ci", "stg", "prod"], var.config.stage)
    error_message = "stage must be ci, stg or prod."
  }
  validation {
    condition     = can(regex("^\\d{12}$", var.config.account))
    error_message = "account must be a 12-digit AWS account ID."
  }
  validation {
    condition     = contains(["off", "count", "block"], var.config.waf)
    error_message = "waf must be off, count or block."
  }
  validation {
    condition     = var.config.service.min_count <= var.config.service.max_count
    error_message = "service.min_count must not exceed service.max_count."
  }
  validation {
    condition = var.config.stage != "prod" || (
      var.config.network.az_count == 3 && var.config.network.nat_gateways == 3 && var.config.network.flow_logs
    )
    error_message = "prod rules: 3 AZs, one NAT gateway per AZ, flow logs on."
  }
  validation {
    condition = var.config.stage != "prod" || (
      var.config.service.min_count >= 2 && !var.config.service.spot && var.config.service.container_insights == "enhanced"
    )
    error_message = "prod rules: service.min_count >= 2, no Spot, enhanced Container Insights."
  }
  validation {
    condition = var.config.stage != "prod" || var.config.database == null || try(
      var.config.database.multi_az && var.config.database.deletion_protection && var.config.database.backup_retention_days >= 30,
      false,
    )
    error_message = "prod rules: database Multi-AZ, deletion protection, backups >= 30 days."
  }
  validation {
    condition = var.config.stage != "prod" || (
      var.config.alarms.enabled && var.config.waf == "block" && var.config.retain_data && var.config.certificate_arn != ""
    )
    error_message = "prod rules: alarms on, WAF in block mode, retain_data on, certificate_arn set."
  }
}
