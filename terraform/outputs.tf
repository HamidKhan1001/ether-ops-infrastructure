output "redis_url" {
  description = "Redis connection URL for application services"
  value       = module.redis.redis_url
}

output "kafka_bootstrap_servers" {
  description = "Kafka bootstrap server string for producer/consumer configuration"
  value       = module.kafka.bootstrap_servers
}

output "network_name" {
  description = "Docker bridge network name shared by all Aether services"
  value       = module.networking.network_name
}

output "generated_env_path" {
  description = "Absolute path of the auto-generated .env file"
  value       = local_file.env_file.filename
}

output "redis_container_id" {
  description = "Docker container ID for the Redis instance"
  value       = module.redis.container_id
  sensitive   = false
}

output "kafka_container_id" {
  description = "Docker container ID for the Kafka broker"
  value       = module.kafka.container_id
  sensitive   = false
}

output "network_subnet" {
  description = "CIDR subnet allocated to the Aether bridge network"
  value       = module.networking.subnet
}
