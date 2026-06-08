output "container_id" {
  description = "Docker container ID of the running Redis instance"
  value       = docker_container.redis.id
}

output "container_name" {
  description = "Docker container name of the Redis instance"
  value       = docker_container.redis.name
}

output "redis_url" {
  description = "Full Redis connection URL (redis://host:port/db)"
  value       = "redis://${docker_container.redis.name}:6379/0"
}

output "volume_name" {
  description = "Name of the Docker volume used for Redis data persistence"
  value       = docker_volume.redis_data.name
}
