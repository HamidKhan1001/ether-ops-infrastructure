#!/usr/bin/env bash
# ============================================================
# Project Aether — Bootstrap Script
#
# Provisions the full local infrastructure stack:
#   1. Pre-flight checks (Docker, Terraform)
#   2. Terraform init + apply (Redis, Kafka, networking)
#   3. Waits for all services to report healthy
#   4. Prints service URLs on success
#
# Usage: ./scripts/bootstrap.sh [--skip-terraform]
# ============================================================

set -euo pipefail

# ── Constants ─────────────────────────────────────────────────
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly TF_ENV_DIR="${REPO_ROOT}/terraform/environments/local"
readonly MAX_HEALTH_RETRIES=30
readonly HEALTH_SLEEP_SECONDS=5

SKIP_TERRAFORM=false

# ── Colours ───────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# ── Helpers ───────────────────────────────────────────────────
info()    { echo -e "${BLUE}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*" >&2; }
error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; }
step()    { echo -e "\n${BOLD}${CYAN}==> $*${RESET}"; }
banner()  {
  echo -e "${BOLD}${CYAN}"
  echo "  ___   _____ _   _ _____ ____  "
  echo " / _ \ | ____| | | | ____|  _ \ "
  echo "| | | ||  _| | |_| |  _| | |_) |"
  echo "| |_| || |___|  _  | |___|  _ < "
  echo " \___/ |_____|_| |_|_____|_| \_\\"
  echo ""
  echo "  Project Aether — Bootstrap"
  echo -e "${RESET}"
}

die() {
  error "$*"
  exit 1
}

# ── Argument parsing ──────────────────────────────────────────
for arg in "$@"; do
  case "$arg" in
    --skip-terraform) SKIP_TERRAFORM=true ;;
    -h|--help)
      echo "Usage: $0 [--skip-terraform]"
      echo "  --skip-terraform  Skip terraform init/apply (assumes infra already up)"
      exit 0
      ;;
    *) die "Unknown argument: $arg" ;;
  esac
done

# ── Pre-flight checks ─────────────────────────────────────────
check_dependencies() {
  step "Running pre-flight checks"

  # Check Docker daemon
  if ! docker info >/dev/null 2>&1; then
    die "Docker daemon is not running. Please start Docker and retry."
  fi
  success "Docker daemon is running ($(docker version --format '{{.Server.Version}}' 2>/dev/null || echo 'unknown version'))"

  # Check Docker Compose
  if ! docker compose version >/dev/null 2>&1; then
    die "Docker Compose plugin not found. Install Docker Desktop or the compose plugin."
  fi
  success "Docker Compose available ($(docker compose version --short 2>/dev/null || echo 'unknown'))"

  # Check Terraform (skip if --skip-terraform)
  if [[ "${SKIP_TERRAFORM}" == "false" ]]; then
    if ! command -v terraform >/dev/null 2>&1; then
      die "Terraform not found in PATH. Install from https://developer.hashicorp.com/terraform/downloads"
    fi
    local tf_version
    tf_version=$(terraform version -json | python3 -c "import sys,json; print(json.load(sys.stdin)['terraform_version'])" 2>/dev/null || terraform version | head -1)
    success "Terraform available (${tf_version})"
  fi

  # Check Make
  if ! command -v make >/dev/null 2>&1; then
    warn "make not found — Makefile targets unavailable, using scripts directly"
  else
    success "make available"
  fi
}

# ── Terraform provisioning ────────────────────────────────────
provision_infrastructure() {
  step "Provisioning infrastructure with Terraform"

  info "Working directory: ${TF_ENV_DIR}"

  info "Running: terraform init"
  terraform -chdir="${TF_ENV_DIR}" init \
    -upgrade \
    -input=false \
    2>&1 | sed 's/^/  /'

  info "Running: terraform apply -auto-approve"
  terraform -chdir="${TF_ENV_DIR}" apply \
    -auto-approve \
    -input=false \
    2>&1 | sed 's/^/  /'

  success "Terraform apply complete"
}

# ── Health polling ────────────────────────────────────────────
wait_for_container_healthy() {
  local container_name="$1"
  local attempt=0

  while [[ ${attempt} -lt ${MAX_HEALTH_RETRIES} ]]; do
    local status
    status=$(docker inspect --format '{{.State.Health.Status}}' "${container_name}" 2>/dev/null || echo "not_found")

    case "${status}" in
      healthy)
        success "Container ${BOLD}${container_name}${RESET}${GREEN} is healthy"
        return 0
        ;;
      not_found)
        warn "Container ${container_name} not found yet (attempt $((attempt + 1))/${MAX_HEALTH_RETRIES})"
        ;;
      starting)
        info "Container ${container_name} is starting... ($((attempt + 1))/${MAX_HEALTH_RETRIES})"
        ;;
      unhealthy)
        warn "Container ${container_name} is unhealthy — checking logs:"
        docker logs --tail 20 "${container_name}" 2>&1 | sed 's/^/  /' || true
        ;;
      *)
        info "Container ${container_name} status: ${status} ($((attempt + 1))/${MAX_HEALTH_RETRIES})"
        ;;
    esac

    attempt=$((attempt + 1))
    sleep "${HEALTH_SLEEP_SECONDS}"
  done

  error "Container ${container_name} did not become healthy after $((MAX_HEALTH_RETRIES * HEALTH_SLEEP_SECONDS))s"
  return 1
}

wait_for_all_healthy() {
  step "Waiting for all services to become healthy"

  local containers=(
    "aether-redis"
    "aether-kafka"
  )

  local failed=0
  for container in "${containers[@]}"; do
    if ! wait_for_container_healthy "${container}"; then
      failed=$((failed + 1))
    fi
  done

  if [[ ${failed} -gt 0 ]]; then
    die "${failed} service(s) failed health checks. Run './scripts/health-check.sh' for details."
  fi

  success "All infrastructure services are healthy"
}

# ── Print summary ─────────────────────────────────────────────
print_summary() {
  step "Bootstrap complete"

  # Source the generated .env if available
  local env_file="${REPO_ROOT}/.env"
  if [[ -f "${env_file}" ]]; then
    # shellcheck disable=SC1090
    source "${env_file}"
  fi

  echo ""
  echo -e "${BOLD}Service Endpoints:${RESET}"
  echo -e "  Redis              ${GREEN}redis://localhost:${REDIS_PORT:-6379}/0${RESET}"
  echo -e "  Kafka              ${GREEN}localhost:${KAFKA_PORT:-9092}${RESET}"
  echo -e "  Gateway            ${GREEN}http://localhost:8080${RESET}"
  echo -e "  Orchestrator       ${GREEN}http://localhost:8081${RESET}"
  echo -e "  Worker             ${GREEN}http://localhost:8082${RESET}"
  echo -e "  Telemetry          ${GREEN}http://localhost:9000${RESET}"
  echo ""
  echo -e "${BOLD}Next steps:${RESET}"
  echo -e "  Run application services:  ${CYAN}make up${RESET}"
  echo -e "  Check health:              ${CYAN}make health${RESET}"
  echo -e "  Enable monitoring:         ${CYAN}make monitoring-up${RESET}"
  echo -e "  Tear down everything:      ${CYAN}make teardown${RESET}"
  echo ""
}

# ── Main ──────────────────────────────────────────────────────
main() {
  banner
  check_dependencies

  if [[ "${SKIP_TERRAFORM}" == "false" ]]; then
    provision_infrastructure
  else
    warn "Skipping Terraform (--skip-terraform flag set)"
  fi

  wait_for_all_healthy
  print_summary
}

main "$@"
