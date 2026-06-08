variable "network_name" {
  description = "Name of the Docker bridge network to create"
  type        = string
}

variable "subnet" {
  description = "CIDR subnet to allocate for the bridge network (e.g. 172.20.0.0/16)"
  type        = string
  default     = "172.20.0.0/16"

  validation {
    condition     = can(cidrnetmask(var.subnet))
    error_message = "subnet must be a valid CIDR block (e.g. 172.20.0.0/16)."
  }
}

variable "project_name" {
  description = "Project identifier used in Docker network labels"
  type        = string
}

variable "environment" {
  description = "Deployment environment label (local, staging, production)"
  type        = string
}
