# ============================================================
# Project Aether — Root Terraform Module
# Orchestrates the full local infrastructure mesh:
#   - Networking (bridge network + subnet)
#   - Redis 7.0 (session cache + pub/sub)
#   - Kafka 3.7 KRaft (event streaming backbone)
#   - Generated .env for all microservices
# ============================================================

locals {
  common_labels = {
    project     = var.project_name
    environment = var.environment
    managed_by  = "terraform"
  }

  env_file_path = "${path.root}/../.env"
}

# ── Networking ──────────────────────────────────────────────
module "networking" {
  source = "./modules/networking"

  network_name = "${var.project_name}-${var.environment}-net"
  subnet       = "172.20.0.0/16"
  project_name = var.project_name
  environment  = var.environment
}

# ── Redis ────────────────────────────────────────────────────
module "redis" {
  source = "./modules/redis"

  container_name = "${var.project_name}-redis"
  port           = var.redis_port
  max_memory     = var.redis_max_memory
  network_name   = module.networking.network_name
  environment    = var.environment
  project_name   = var.project_name

  depends_on = [module.networking]
}

# ── Kafka ────────────────────────────────────────────────────
module "kafka" {
  source = "./modules/kafka"

  container_name     = "${var.project_name}-kafka"
  port               = var.kafka_port
  network_name       = module.networking.network_name
  environment        = var.environment
  auto_create_topics = true

  depends_on = [module.networking]
}

# ── Generated .env ───────────────────────────────────────────
# Written to the repo root so all microservices can source it.
resource "local_file" "env_file" {
  filename        = local.env_file_path
  file_permission = "0600"

  content = templatefile("${path.module}/templates/env.tftpl", {
    environment             = var.environment
    project_name            = var.project_name
    redis_url               = module.redis.redis_url
    kafka_bootstrap_servers = module.kafka.bootstrap_servers
    network_name            = module.networking.network_name
    redis_port              = var.redis_port
    kafka_port              = var.kafka_port
    enable_monitoring       = var.enable_monitoring
  })

  depends_on = [module.redis, module.kafka]
}
