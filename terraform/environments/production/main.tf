# ============================================================
# Environment: production
# Calls the root Aether Terraform module with production
# hardened settings. Remote state backend and strict
# provider configuration required.
# ============================================================

terraform {
  required_version = ">= 1.6"

  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state — configure backend before first apply.
  # Uncomment and fill in your S3/GCS/Terraform Cloud details:
  #
  # backend "s3" {
  #   bucket         = "aether-terraform-state-prod"
  #   key            = "production/terraform.tfstate"
  #   region         = "us-east-1"
  #   encrypt        = true
  #   dynamodb_table = "aether-terraform-locks"
  # }
  #
  # backend "gcs" {
  #   bucket = "aether-tfstate-prod"
  #   prefix = "terraform/production"
  # }
}

provider "docker" {
  # Production deployments connect to a remote Docker host or
  # a container runtime socket exposed via SSH / TLS.
  # Set DOCKER_HOST environment variable before running apply.
  # Example: DOCKER_HOST=ssh://deploy@prod-host.example.com
  host = var.docker_host

  # TLS certificates for remote Docker daemon (if applicable)
  # cert_path = var.docker_cert_path
}

module "aether" {
  source = "../../"

  environment       = var.environment
  project_name      = var.project_name
  redis_port        = var.redis_port
  redis_max_memory  = var.redis_max_memory
  kafka_port        = var.kafka_port
  enable_monitoring = var.enable_monitoring
}

# ── Production Outputs ───────────────────────────────────────
output "redis_url" {
  description = "Redis connection URL"
  value       = module.aether.redis_url
  sensitive   = false
}

output "kafka_bootstrap_servers" {
  description = "Kafka bootstrap servers"
  value       = module.aether.kafka_bootstrap_servers
}

output "network_name" {
  description = "Docker network name"
  value       = module.aether.network_name
}

output "generated_env_path" {
  description = "Path to the generated .env file"
  value       = module.aether.generated_env_path
}
