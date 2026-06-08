variable "environment" {
  description = "Deployment environment — always 'production' in this environment config"
  type        = string
  default     = "production"
}

variable "project_name" {
  description = "Project identifier"
  type        = string
  default     = "aether"
}

variable "docker_host" {
  description = "Docker daemon socket or remote host URI (e.g. unix:///var/run/docker.sock or ssh://user@host)"
  type        = string
  # No default — must be explicitly set in production
}

variable "docker_cert_path" {
  description = "Path to directory containing TLS certificates for remote Docker daemon"
  type        = string
  default     = ""
}

variable "redis_port" {
  description = "Host port to expose Redis on"
  type        = number
  default     = 6379
}

variable "redis_max_memory" {
  description = "Maximum memory Redis may consume — use larger values in production"
  type        = string
  default     = "2gb"
}

variable "kafka_port" {
  description = "Host port to expose Kafka on"
  type        = number
  default     = 9092
}

variable "enable_monitoring" {
  description = "Deploy Prometheus + Grafana alongside core services"
  type        = bool
  default     = true
}
