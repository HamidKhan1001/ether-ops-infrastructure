variable "environment" {
  description = "Deployment environment (local, staging, production)"
  type        = string
  default     = "local"

  validation {
    condition     = contains(["local", "staging", "production"], var.environment)
    error_message = "Environment must be one of: local, staging, production."
  }
}

variable "redis_port" {
  description = "Host port to expose Redis on"
  type        = number
  default     = 6379

  validation {
    condition     = var.redis_port > 1024 && var.redis_port < 65535
    error_message = "Redis port must be between 1025 and 65534."
  }
}

variable "redis_max_memory" {
  description = "Maximum memory Redis is allowed to consume (e.g. 512mb, 1gb)"
  type        = string
  default     = "512mb"

  validation {
    condition     = can(regex("^[0-9]+(mb|gb|kb)$", var.redis_max_memory))
    error_message = "redis_max_memory must be a number followed by kb, mb, or gb (e.g. 512mb)."
  }
}

variable "kafka_port" {
  description = "Host port to expose Kafka broker on"
  type        = number
  default     = 9092

  validation {
    condition     = var.kafka_port > 1024 && var.kafka_port < 65535
    error_message = "Kafka port must be between 1025 and 65534."
  }
}

variable "project_name" {
  description = "Name of the project — used for resource naming and labels"
  type        = string
  default     = "aether"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,28}[a-z0-9]$", var.project_name))
    error_message = "project_name must be lowercase alphanumeric with hyphens, 3–30 characters."
  }
}

variable "enable_monitoring" {
  description = "Whether to deploy the Prometheus + Grafana monitoring stack alongside core services"
  type        = bool
  default     = false
}
