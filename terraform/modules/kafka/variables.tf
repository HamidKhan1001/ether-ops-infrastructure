variable "container_name" {
  description = "Name of the Kafka Docker container"
  type        = string
}

variable "port" {
  description = "Host port to bind the Kafka broker (PLAINTEXT listener) on"
  type        = number
  default     = 9092

  validation {
    condition     = var.port > 1024 && var.port < 65534
    error_message = "Kafka port must be between 1025 and 65533 (port+1 is also used for the controller)."
  }
}

variable "network_name" {
  description = "Docker network to attach the Kafka container to"
  type        = string
}

variable "environment" {
  description = "Deployment environment label (local, staging, production)"
  type        = string
}

variable "auto_create_topics" {
  description = "Whether Kafka should automatically create topics on first message produce"
  type        = bool
  default     = true
}
