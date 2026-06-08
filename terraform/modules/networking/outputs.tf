output "network_name" {
  description = "Name of the created Docker bridge network"
  value       = docker_network.aether.name
}

output "network_id" {
  description = "Docker network ID (SHA256 prefix)"
  value       = docker_network.aether.id
}

output "subnet" {
  description = "CIDR subnet allocated to the bridge network"
  value       = var.subnet
}

output "gateway" {
  description = "Gateway IP address for the bridge network"
  value       = cidrhost(var.subnet, 1)
}
