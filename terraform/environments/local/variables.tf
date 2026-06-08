variable "environment" {
  description = "Deployment environment — always 'local' in this environment config"
  type        = string
  default     = "local"
}

variable "project_name" {
  description = "Project identifier"
  type        = string
  default     = "aether"
}

variable "redis_port" {
  description = "Host port to expose Redis on"
  type        = number
  default     = 6379
}

variable "redis_max_memory" {
  description = "Maximum memory Redis may consume"
  type        = string
  default     = "512mb"
}

variable "kafka_port" {
  description = "Host port to expose Kafka on"
  type        = number
  default     = 9092
}

variable "enable_monitoring" {
  description = "Deploy Prometheus + Grafana alongside core services"
  type        = bool
  default     = false
}
