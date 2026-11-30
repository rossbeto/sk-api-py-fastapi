variable "name" {
  type        = string
  description = "Name prefix: <service>-<stage>"
}

variable "region" {
  type = string
}

variable "cidr" {
  type = string
}

variable "az_count" {
  type = number
  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "nat_gateways" {
  type = number
}

variable "flow_logs" {
  type = bool
}
