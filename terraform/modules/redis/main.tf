# ============================================================
# Module: redis
# Provisions a Redis 7.0-alpine Docker container with:
#   - Configurable maxmemory policy
#   - Named volume for persistence
#   - Healthcheck via redis-cli ping
#   - Project/environment labels
# ============================================================

terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
  }
}

resource "docker_image" "redis" {
  name         = "redis:7.0-alpine"
  keep_locally = true
}

resource "docker_volume" "redis_data" {
  name = "${var.container_name}-data"

  labels {
    label = "project"
    value = var.project_name
  }

  labels {
    label = "environment"
    value = var.environment
  }

  labels {
    label = "managed_by"
    value = "terraform"
  }
}

resource "docker_container" "redis" {
  name  = var.container_name
  image = docker_image.redis.image_id

  restart = "unless-stopped"

  # Start Redis with maxmemory and eviction policy configured
  command = [
    "redis-server",
    "--maxmemory", var.max_memory,
    "--maxmemory-policy", "allkeys-lru",
    "--appendonly", "yes",
    "--appendfsync", "everysec",
    "--loglevel", "notice",
  ]

  ports {
    internal = 6379
    external = var.port
    protocol = "tcp"
  }

  volumes {
    volume_name    = docker_volume.redis_data.name
    container_path = "/data"
  }

  networks_advanced {
    name = var.network_name
  }

  healthcheck {
    test         = ["CMD", "redis-cli", "ping"]
    interval     = "10s"
    timeout      = "5s"
    retries      = 5
    start_period = "10s"
  }

  labels {
    label = "project"
    value = var.project_name
  }

  labels {
    label = "environment"
    value = var.environment
  }

  labels {
    label = "managed_by"
    value = "terraform"
  }

  labels {
    label = "service"
    value = "redis"
  }

  labels {
    label = "version"
    value = "7.0-alpine"
  }
}
