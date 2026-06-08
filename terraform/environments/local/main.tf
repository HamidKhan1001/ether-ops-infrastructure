# ============================================================
# Environment: local
# Calls the root Aether Terraform module with local-dev
# settings. Docker provider targets the local Docker socket.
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

  # Local state — no remote backend for dev
  backend "local" {
    path = "terraform.tfstate"
  }
}

provider "docker" {
  host = "unix:///var/run/docker.sock"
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

# ── Convenience Outputs ──────────────────────────────────────
output "redis_url" {
  description = "Redis connection URL"
  value       = module.aether.redis_url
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
