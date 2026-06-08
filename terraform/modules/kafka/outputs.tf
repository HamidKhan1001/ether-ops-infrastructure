output "container_id" {
  description = "Docker container ID of the running Kafka broker"
  value       = docker_container.kafka.id
}

output "bootstrap_servers" {
  description = "Kafka bootstrap server string (host:port) for producers and consumers"
  value       = "${docker_container.kafka.name}:9092"
}

output "container_name" {
  description = "Docker container name of the Kafka broker"
  value       = docker_container.kafka.name
}

output "volume_name" {
  description = "Name of the Docker volume used for Kafka log persistence"
  value       = docker_volume.kafka_data.name
}

output "cluster_id" {
  description = "KRaft cluster UUID assigned to this Kafka deployment"
  value       = random_uuid.kafka_cluster_id.result
}
