variable "container_name" {
  description = "Name of the Redis Docker container"
  type        = string
}

variable "port" {
  description = "Host port to bind Redis on"
  type        = number
  default     = 6379

  validation {
    condition     = var.port > 1024 && var.port < 65535
    error_message = "Port must be between 1025 and 65534."
  }
}

variable "max_memory" {
  description = "Maximum memory Redis may use before eviction kicks in (e.g. 512mb)"
  type        = string
  default     = "512mb"
}

variable "network_name" {
  description = "Docker network to attach the Redis container to"
  type        = string
}

variable "environment" {
  description = "Deployment environment label (local, staging, production)"
  type        = string
}

variable "project_name" {
  description = "Project identifier used in labels and volume names"
  type        = string
}
