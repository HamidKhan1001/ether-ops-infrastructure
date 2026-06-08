# Project Aether — Infrastructure as Code

Enterprise-grade Infrastructure-as-Code repository for **Project Aether**, a distributed agent orchestration mesh. Terraform provisions the Docker-based runtime; Docker Compose manages the six-microservice application layer.

```
  ___   _____ _   _ _____ ____
 / _ \ | ____| | | | ____|  _ \
| | | ||  _| | |_| |  _| | |_) |
| |_| || |___|  _  | |___|  _ <
 \___/ |_____|_| |_|_____|_| \_\

  Project Aether — Infrastructure
```

---

## Architecture

```
┌─────────────────────────────────────────────────────────────────┐
│                     Developer Machine / CI                       │
│                                                                  │
│  ┌──────────────────────────────────────────────────────────┐   │
│  │                  Terraform (IaC Layer)                    │   │
│  │                                                           │   │
│  │   ┌──────────────┐  ┌──────────────┐  ┌──────────────┐  │   │
│  │   │  networking  │  │    redis     │  │    kafka     │  │   │
│  │   │   module     │  │   module     │  │   module     │  │   │
│  │   │              │  │              │  │              │  │   │
│  │   │ bridge net   │  │ Redis 7.0    │  │ Kafka 3.7    │  │   │
│  │   │ 172.20.0/16  │  │ alpine       │  │ KRaft mode   │  │   │
│  │   └──────────────┘  └──────────────┘  └──────────────┘  │   │
│  └──────────────────────────────────────────────────────────┘   │
│                            │                                     │
│  ┌─────────────────────────▼────────────────────────────────┐   │
│  │              Docker Bridge Network (aether-net)           │   │
│  │                      172.20.0.0/16                        │   │
│  │                                                           │   │
│  │   ┌──────────┐  ┌──────────────┐  ┌──────────────────┐  │   │
│  │   │  gateway │  │ orchestrator │  │     worker       │  │   │
│  │   │  :8080   │  │    :8081     │  │      :8082       │  │   │
│  │   └────┬─────┘  └──────┬───────┘  └────────┬─────────┘  │   │
│  │        │               │                   │             │   │
│  │        └───────────────┼───────────────────┘             │   │
│  │                        │                                  │   │
│  │   ┌────────────────────▼───────────────────────────────┐ │   │
│  │   │                  telemetry :9000                   │ │   │
│  │   └────────────────────────────────────────────────────┘ │   │
│  │                                                           │   │
│  │   ┌────────────────┐  ┌──────────────────────────────┐  │   │
│  │   │  Redis 7.0     │  │     Kafka 3.7 (KRaft)        │  │   │
│  │   │  :6379         │  │     :9092                    │  │   │
│  │   │  allkeys-lru   │  │     auto-create topics       │  │   │
│  │   └────────────────┘  └──────────────────────────────┘  │   │
│  │                                                           │   │
│  │   [optional monitoring]                                   │   │
│  │   ┌────────────────┐  ┌──────────────────────────────┐  │   │
│  │   │  Prometheus    │  │         Grafana              │  │   │
│  │   │  :9090         │  │         :3000                │  │   │
│  │   └────────────────┘  └──────────────────────────────┘  │   │
│  └───────────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────────────┘
```

---

## Prerequisites

| Tool             | Minimum Version | Install                                                       |
|------------------|-----------------|---------------------------------------------------------------|
| Terraform        | 1.6.0           | https://developer.hashicorp.com/terraform/downloads           |
| Docker Engine    | 24.0            | https://docs.docker.com/engine/install/                       |
| Docker Compose   | 2.20 (plugin)   | Included with Docker Desktop / `apt install docker-compose-plugin` |
| GNU Make         | 3.81            | `brew install make` / `apt install make`                      |
| OpenSSL          | 1.1+            | Pre-installed on macOS/Linux                                  |
| redis-cli        | 7.0 (optional)  | `brew install redis` / `apt install redis-tools`              |

---

## Quickstart

```bash
# 1. Clone and enter the repo
git clone https://github.com/your-org/ether-ops-infrastructure.git
cd ether-ops-infrastructure

# 2. Bootstrap the full local infrastructure in one command
make bootstrap

# 3. Verify everything is healthy
make health
```

That's it. The `bootstrap` target:
1. Validates Docker and Terraform are available
2. Runs `terraform init && terraform apply` for the local environment
3. Waits for Redis and Kafka to pass their healthchecks
4. Writes a `.env` file to the repo root with all service URLs
5. Prints a summary of service endpoints

---

## Make Targets

### Terraform

| Target        | Description                                                  |
|---------------|--------------------------------------------------------------|
| `make init`   | Initialize the Terraform working directory; download providers |
| `make plan`   | Show what Terraform would create/change/destroy              |
| `make apply`  | Apply the Terraform plan (auto-approve for local env)        |
| `make destroy`| Destroy all Terraform-managed infrastructure                 |
| `make fmt`    | Format all `.tf` files in-place                              |
| `make validate`| Validate Terraform syntax and configuration                 |
| `make output` | Print Terraform output values                                |
| `make state-list` | List all resources tracked in state                      |

Pass `TF_ENV=production` to any Terraform target to switch environments:

```bash
make plan TF_ENV=production
```

### Docker Compose

| Target                | Description                                           |
|-----------------------|-------------------------------------------------------|
| `make up`             | Start all services with the local override            |
| `make down`           | Stop all services                                     |
| `make restart`        | Stop then start all services                          |
| `make logs`           | Follow aggregated logs (Ctrl+C to stop)               |
| `make ps`             | Show running container status                         |
| `make monitoring-up`  | Start Prometheus + Grafana alongside core services    |
| `make monitoring-down`| Stop the monitoring stack                             |

### Workflow

| Target                | Description                                           |
|-----------------------|-------------------------------------------------------|
| `make bootstrap`      | Full bootstrap: terraform apply + health wait         |
| `make teardown`       | Full teardown: stop services + destroy infra          |
| `make health`         | Run health checks against all services                |
| `make rotate-secrets` | Rotate Redis/Kafka/app secrets and update `.env`      |
| `make clean`          | Remove `.terraform/`, plan files, `.env`              |
| `make ci-check`       | Run fmt + validate + plan (mirrors CI pipeline)       |
| `make version`        | Show installed tool versions                          |
| `make env-show`       | Print `.env` with secret values masked                |

---

## Environment Configuration

### Local (default)

| Variable           | Default       | Description                                 |
|--------------------|---------------|---------------------------------------------|
| `environment`      | `local`       | Deployment environment tag                  |
| `project_name`     | `aether`      | Used for container/network naming           |
| `redis_port`       | `6379`        | Host port for Redis                         |
| `redis_max_memory` | `512mb`       | Redis maxmemory limit                       |
| `kafka_port`       | `9092`        | Host port for Kafka broker                  |
| `enable_monitoring`| `false`       | Deploy Prometheus + Grafana                 |

Configuration lives in `terraform/environments/local/terraform.tfvars`.

### Production

| Variable           | Default       | Description                                 |
|--------------------|---------------|---------------------------------------------|
| `environment`      | `production`  | Deployment environment tag                  |
| `docker_host`      | **required**  | Docker daemon URI (ssh://, tcp://, unix://) |
| `redis_max_memory` | `2gb`         | Larger allocation for production            |
| `enable_monitoring`| `true`        | Monitoring always on in production          |

Copy `terraform/environments/production/terraform.tfvars.example` to
`terraform.tfvars` and fill in all `FILL_IN` placeholders.

---

## Local vs Production Comparison

| Aspect              | Local                             | Production                           |
|---------------------|-----------------------------------|--------------------------------------|
| Terraform state     | Local file (`terraform.tfstate`)  | Remote backend (S3 / GCS)            |
| Docker host         | `unix:///var/run/docker.sock`     | SSH / TLS remote daemon              |
| Auto-approve apply  | Yes                               | No — manual confirmation required    |
| Redis memory        | 512 MB                            | 2 GB (configurable)                  |
| Monitoring stack    | Optional (`enable_monitoring`)    | Always enabled                       |
| Secret rotation     | Manual (`make rotate-secrets`)    | Automated via CI/CD + secret manager |
| `terraform.tfvars`  | Committed to repo                 | `.gitignore`d — use `.example`       |

---

## GitHub Actions Workflows

```
Pull Request to main                Push to main (after merge)
         │                                    │
         ▼                                    ▼
┌─────────────────┐              ┌──────────────────────────┐
│ terraform-plan  │              │    terraform-apply       │
│                 │              │                          │
│ 1. fmt -check   │              │ ┌────────────────────┐   │
│ 2. init         │              │ │  terraform-replan  │   │
│ 3. validate     │              │ │  1. fmt -check     │   │
│ 4. plan -out    │              │ │  2. init           │   │
│ 5. Upload       │              │ │  3. validate       │   │
│    artifact     │              │ │  4. plan -out      │   │
│ 6. PR comment   │              │ │  5. Upload artifact│   │
│    with summary │              │ └────────────────────┘   │
└─────────────────┘              │          │               │
                                 │          ▼               │
                                 │ ┌────────────────────┐   │
                                 │ │  terraform-apply   │   │
                                 │ │  [requires         │   │
                                 │ │  "production"      │   │
                                 │ │  env approval]     │   │
                                 │ │                    │   │
                                 │ │  1. Download plan  │   │
                                 │ │  2. terraform apply│   │
                                 │ │  3. Post summary   │   │
                                 │ └────────────────────┘   │
                                 └──────────────────────────┘
```

### Configuring Production Approvals

1. Go to **Repository → Settings → Environments**
2. Create an environment named exactly `production`
3. Add **Required reviewers** (team leads / ops team)
4. The apply job will pause and wait for approval before executing

---

## Module Reference

### `terraform/modules/networking`

Creates a Docker bridge network with a fixed subnet.

| Input          | Type   | Default           | Description                  |
|----------------|--------|-------------------|------------------------------|
| `network_name` | string | —                 | Name of the Docker network   |
| `subnet`       | string | `172.20.0.0/16`   | CIDR block for the network   |
| `project_name` | string | —                 | Label value                  |
| `environment`  | string | —                 | Label value                  |

| Output         | Description                          |
|----------------|--------------------------------------|
| `network_name` | Created network name                 |
| `network_id`   | Docker network ID                    |
| `subnet`       | Allocated CIDR                       |
| `gateway`      | Gateway IP (first host in subnet)    |

### `terraform/modules/redis`

Deploys Redis 7.0-alpine with persistence and health monitoring.

| Input            | Type   | Default  | Description                     |
|------------------|--------|----------|---------------------------------|
| `container_name` | string | —        | Docker container name           |
| `port`           | number | `6379`   | Host port binding               |
| `max_memory`     | string | `512mb`  | Redis `maxmemory` setting       |
| `network_name`   | string | —        | Docker network to join          |
| `environment`    | string | —        | Label value                     |
| `project_name`   | string | —        | Label value                     |

| Output           | Description                              |
|------------------|------------------------------------------|
| `container_id`   | Docker container ID                      |
| `container_name` | Docker container name                    |
| `redis_url`      | `redis://<name>:6379/0`                  |
| `volume_name`    | Persistent data volume name              |

### `terraform/modules/kafka`

Deploys Bitnami Kafka 3.7.0 in KRaft mode (no ZooKeeper).

| Input               | Type   | Default  | Description                         |
|---------------------|--------|----------|-------------------------------------|
| `container_name`    | string | —        | Docker container name               |
| `port`              | number | `9092`   | Host port for PLAINTEXT listener    |
| `network_name`      | string | —        | Docker network to join              |
| `environment`       | string | —        | Label value                         |
| `auto_create_topics`| bool   | `true`   | `KAFKA_CFG_AUTO_CREATE_TOPICS_ENABLE` |

| Output              | Description                              |
|---------------------|------------------------------------------|
| `container_id`      | Docker container ID                      |
| `bootstrap_servers` | `<name>:9092` bootstrap string           |
| `container_name`    | Docker container name                    |
| `volume_name`       | Persistent log volume name               |
| `cluster_id`        | KRaft cluster UUID                       |

---

## Services

| Service           | Port   | Description                                            |
|-------------------|--------|--------------------------------------------------------|
| `aether-redis`    | 6379   | Session cache, pub/sub, distributed locks              |
| `aether-kafka`    | 9092   | Event streaming backbone (KRaft mode)                  |
| `aether-gateway`  | 8080   | API gateway — routes external requests to services     |
| `aether-orchestrator` | 8081 | Agent orchestration mesh — manages task distribution |
| `aether-worker`   | 8082   | Distributed task executor                              |
| `aether-telemetry`| 9000   | Metrics collection and event tracing                   |

---

## Secret Rotation

Secrets should be rotated regularly in all environments.

```bash
# Interactive rotation with confirmation
make rotate-secrets

# Dry run — see what would change without writing files
./scripts/rotate-secrets.sh --dry-run

# Skip confirmation prompt (for CI environments)
./scripts/rotate-secrets.sh --force
```

After rotation, **all services must be restarted** to pick up new credentials:

```bash
make down && make up
```

---

## Health Checks

```bash
# Human-readable health report
make health

# JSON output (useful for monitoring integrations)
./scripts/health-check.sh --json

# Quiet mode (only exit code — 0=all healthy, 1=any unhealthy)
./scripts/health-check.sh --quiet
```

---

## Contributing

1. Fork the repository and create a feature branch
2. Make changes to Terraform or scripts
3. Run `make ci-check` locally before pushing
4. Open a PR targeting `main` — the plan workflow runs automatically
5. After review and approval, merge — the apply workflow requires production approval

---

## License

MIT — see `LICENSE` file.
