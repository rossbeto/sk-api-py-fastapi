variable "name" {
  type = string
}

variable "stage" {
  type = string
}

variable "region" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "public_subnet_ids" {
  type = list(string)
}

variable "app_subnet_ids" {
  type = list(string)
}

variable "repository_url" {
  type = string
}

variable "container_port" {
  type = number
}

variable "health_path" {
  type = string
}

variable "certificate_arn" {
  type = string
}

variable "retain_data" {
  type = bool
}

variable "access_logs" {
  type        = bool
  description = "ALB access logs to S3 (stg and prod)"
}

variable "run_tasks" {
  type        = bool
  default     = true
  description = "false on local emulators: they run the ECS control plane but not containers"
}

variable "service" {
  type = object({
    cpu                = number
    memory_mib         = number
    min_count          = number
    max_count          = number
    spot               = bool
    log_retention_days = number
    container_insights = string
    image_tag          = string
  })
}

variable "alarms" {
  type = object({
    enabled = bool
    email   = string
  })
}

variable "waf" {
  type = string
}

variable "database" {
  description = "Connection details of the stage's database, or null without one"
  type = object({
    address           = string
    port              = number
    db_name           = string
    secret_arn        = string
    security_group_id = string
  })
  default = null
}
