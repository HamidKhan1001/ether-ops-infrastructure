# ============================================================
# Module: kafka
# Provisions a Bitnami Kafka 3.7.0 container running in
# KRaft mode (no ZooKeeper dependency):
#   - Single-node broker + controller combined role
#   - Auto topic creation configurable
#   - Healthcheck via kafka-broker-api-versions.sh
#   - Named volume for log persistence
# ============================================================

terraform {
  required_providers {
    docker = {
      source  = "kreuzwerker/docker"
      version = "~> 3.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

resource "random_uuid" "kafka_cluster_id" {}

resource "docker_image" "kafka" {
  name         = "bitnami/kafka:3.7.0"
  keep_locally = true
}

resource "docker_volume" "kafka_data" {
  name = "${var.container_name}-data"

  labels {
    label = "managed_by"
    value = "terraform"
  }

  labels {
    label = "environment"
    value = var.environment
  }
}

resource "docker_container" "kafka" {
  name  = var.container_name
  image = docker_image.kafka.image_id

  restart = "unless-stopped"

  ports {
    internal = 9092
    external = var.port
    protocol = "tcp"
  }

  ports {
    internal = 9093
    external = var.port + 1
    protocol = "tcp"
  }

  env = [
    # KRaft cluster identity
    "KAFKA_CFG_NODE_ID=1",
    "KAFKA_KRAFT_CLUSTER_ID=${random_uuid.kafka_cluster_id.result}",

    # Roles: this node acts as both broker and controller
    "KAFKA_CFG_PROCESS_ROLES=broker,controller",

    # Quorum voters: nodeId@host:controllerPort
    "KAFKA_CFG_CONTROLLER_QUORUM_VOTERS=1@${var.container_name}:9093",

    # Listener configuration
    "KAFKA_CFG_LISTENERS=PLAINTEXT://:9092,CONTROLLER://:9093",
    "KAFKA_CFG_ADVERTISED_LISTENERS=PLAINTEXT://${var.container_name}:9092",
    "KAFKA_CFG_LISTENER_SECURITY_PROTOCOL_MAP=CONTROLLER:PLAINTEXT,PLAINTEXT:PLAINTEXT",
    "KAFKA_CFG_CONTROLLER_LISTENER_NAMES=CONTROLLER",
    "KAFKA_CFG_INTER_BROKER_LISTENER_NAME=PLAINTEXT",

    # Topic defaults
    "KAFKA_CFG_AUTO_CREATE_TOPICS_ENABLE=${var.auto_create_topics}",
    "KAFKA_CFG_DEFAULT_REPLICATION_FACTOR=1",
    "KAFKA_CFG_NUM_PARTITIONS=3",
    "KAFKA_CFG_OFFSETS_TOPIC_REPLICATION_FACTOR=1",
    "KAFKA_CFG_TRANSACTION_STATE_LOG_REPLICATION_FACTOR=1",
    "KAFKA_CFG_TRANSACTION_STATE_LOG_MIN_ISR=1",

    # Log retention
    "KAFKA_CFG_LOG_RETENTION_HOURS=168",
    "KAFKA_CFG_LOG_SEGMENT_BYTES=1073741824",
    "KAFKA_CFG_LOG_RETENTION_CHECK_INTERVAL_MS=300000",

    # Performance tuning
    "KAFKA_CFG_SOCKET_SEND_BUFFER_BYTES=102400",
    "KAFKA_CFG_SOCKET_RECEIVE_BUFFER_BYTES=102400",
    "KAFKA_CFG_SOCKET_REQUEST_MAX_BYTES=104857600",

    # Bitnami helper
    "ALLOW_PLAINTEXT_LISTENER=yes",
  ]

  volumes {
    volume_name    = docker_volume.kafka_data.name
    container_path = "/bitnami/kafka"
  }

  networks_advanced {
    name = var.network_name
  }

  healthcheck {
    test = [
      "CMD-SHELL",
      "kafka-broker-api-versions.sh --bootstrap-server localhost:9092 || exit 1",
    ]
    interval     = "15s"
    timeout      = "10s"
    retries      = 6
    start_period = "30s"
  }

  labels {
    label = "project"
    value = "aether"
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
    value = "kafka"
  }

  labels {
    label = "version"
    value = "3.7.0"
  }

  labels {
    label = "mode"
    value = "kraft"
  }
}
