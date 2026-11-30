variable "name" {
  type = string
}

variable "db_name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "subnet_ids" {
  type = list(string)
}

variable "retain_data" {
  type = bool
}

variable "database" {
  type = object({
    instance_class        = string
    multi_az              = bool
    allocated_storage_gib = number
    backup_retention_days = number
    deletion_protection   = bool
    performance_insights  = bool
  })
}
