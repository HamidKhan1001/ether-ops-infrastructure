#!/usr/bin/env bash
# ============================================================
# Project Aether — Teardown Script
#
# Destroys the full local infrastructure stack:
#   1. Interactive confirmation prompt
#   2. docker compose down (application services)
#   3. terraform destroy (Redis, Kafka, networking)
#   4. Named volume pruning
#   5. Orphan network cleanup
#
# Usage: ./scripts/teardown.sh [--force] [--keep-volumes]
# ============================================================

set -euo pipefail

# ── Constants ─────────────────────────────────────────────────
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly TF_ENV_DIR="${REPO_ROOT}/terraform/environments/local"

FORCE=false
KEEP_VOLUMES=false

# ── Colours ───────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

info()    { echo -e "${BLUE}[INFO]${RESET}  $*"; }
success() { echo -e "${GREEN}[OK]${RESET}    $*"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET}  $*" >&2; }
error()   { echo -e "${RED}[ERROR]${RESET} $*" >&2; }
step()    { echo -e "\n${BOLD}${CYAN}==> $*${RESET}"; }

die() {
  error "$*"
  exit 1
}

# ── Argument parsing ──────────────────────────────────────────
for arg in "$@"; do
  case "$arg" in
    --force)        FORCE=true ;;
    --keep-volumes) KEEP_VOLUMES=true ;;
    -h|--help)
      echo "Usage: $0 [--force] [--keep-volumes]"
      echo "  --force         Skip confirmation prompt"
      echo "  --keep-volumes  Preserve Docker named volumes (data persists)"
      exit 0
      ;;
    *) die "Unknown argument: $arg" ;;
  esac
done

# ── Confirmation ──────────────────────────────────────────────
confirm_teardown() {
  if [[ "${FORCE}" == "true" ]]; then
    warn "--force flag set; skipping confirmation"
    return 0
  fi

  echo -e "${RED}${BOLD}"
  echo "  ╔══════════════════════════════════════════════╗"
  echo "  ║          WARNING: DESTRUCTIVE ACTION         ║"
  echo "  ╠══════════════════════════════════════════════╣"
  echo "  ║  This will DESTROY all Project Aether        ║"
  echo "  ║  infrastructure including:                   ║"
  echo "  ║    • Redis + Kafka containers                ║"
  echo "  ║    • Docker bridge network                   ║"
  if [[ "${KEEP_VOLUMES}" == "false" ]]; then
  echo "  ║    • ALL NAMED VOLUMES (data loss!)          ║"
  fi
  echo "  ╚══════════════════════════════════════════════╝"
  echo -e "${RESET}"

  read -r -p "  Type 'yes' to confirm teardown: " response
  if [[ "${response}" != "yes" ]]; then
    info "Teardown cancelled."
    exit 0
  fi
}

# ── Stop application services ─────────────────────────────────
stop_compose_services() {
  step "Stopping Docker Compose application services"

  local compose_file="${REPO_ROOT}/docker-compose/base.yml"
  local local_override="${REPO_ROOT}/docker-compose/override.local.yml"
  local monitoring_override="${REPO_ROOT}/docker-compose/override.monitoring.yml"

  if docker compose \
      -f "${compose_file}" \
      -f "${local_override}" \
      ps --quiet 2>/dev/null | grep -q .; then

    local compose_args=("-f" "${compose_file}" "-f" "${local_override}")

    # Include monitoring override if its containers are running
    if docker ps --filter "name=aether-prometheus" --quiet 2>/dev/null | grep -q .; then
      compose_args+=("-f" "${monitoring_override}")
    fi

    docker compose "${compose_args[@]}" down --remove-orphans 2>&1 | sed 's/^/  /' || true
    success "Compose services stopped"
  else
    info "No running Compose services found — skipping"
  fi
}

# ── Terraform destroy ─────────────────────────────────────────
destroy_terraform_resources() {
  step "Destroying Terraform-managed infrastructure"

  if [[ ! -f "${TF_ENV_DIR}/terraform.tfstate" ]] && \
     [[ ! -f "${TF_ENV_DIR}/.terraform/terraform.tfstate" ]]; then
    warn "No Terraform state found at ${TF_ENV_DIR} — skipping terraform destroy"
    return 0
  fi

  if ! command -v terraform >/dev/null 2>&1; then
    warn "Terraform not found — attempting manual Docker cleanup instead"
    manual_docker_cleanup
    return 0
  fi

  terraform -chdir="${TF_ENV_DIR}" destroy \
    -auto-approve \
    -input=false \
    2>&1 | sed 's/^/  /'

  success "Terraform destroy complete"
}

# ── Manual Docker cleanup (fallback) ─────────────────────────
manual_docker_cleanup() {
  info "Stopping and removing Aether containers manually"

  local containers=(
    "aether-redis"
    "aether-kafka"
    "aether-gateway"
    "aether-orchestrator"
    "aether-worker"
    "aether-telemetry"
    "aether-prometheus"
    "aether-grafana"
  )

  for container in "${containers[@]}"; do
    if docker ps -a --filter "name=^${container}$" --quiet 2>/dev/null | grep -q .; then
      docker stop "${container}" 2>/dev/null || true
      docker rm "${container}" 2>/dev/null || true
      success "Removed container: ${container}"
    fi
  done
}

# ── Volume cleanup ────────────────────────────────────────────
remove_volumes() {
  if [[ "${KEEP_VOLUMES}" == "true" ]]; then
    warn "Skipping volume removal (--keep-volumes flag set)"
    return 0
  fi

  step "Removing named Docker volumes"

  local volumes=(
    "aether-redis-data"
    "aether-kafka-data"
    "aether-prometheus-data"
    "aether-grafana-data"
    "aether-redis-data"
    "aether-kafka-data"
  )

  for volume in "${volumes[@]}"; do
    if docker volume inspect "${volume}" >/dev/null 2>&1; then
      docker volume rm "${volume}" 2>/dev/null && success "Removed volume: ${volume}" || \
        warn "Could not remove volume ${volume} (may still be in use)"
    fi
  done

  # Also clean up Terraform-named volumes
  docker volume ls --filter "label=managed_by=terraform" --quiet 2>/dev/null | \
    xargs -r docker volume rm 2>/dev/null || true
  success "Terraform-managed volumes cleaned up"
}

# ── Network cleanup ───────────────────────────────────────────
prune_networks() {
  step "Pruning orphaned Docker networks"

  # Remove the Aether bridge network if it still exists
  if docker network inspect "aether-local-net" >/dev/null 2>&1; then
    docker network rm "aether-local-net" 2>/dev/null && \
      success "Removed network: aether-local-net" || \
      warn "Could not remove aether-local-net (may still have active endpoints)"
  fi

  # Prune any remaining unused networks
  docker network prune --force 2>&1 | sed 's/^/  /' || true
  success "Network prune complete"
}

# ── Remove generated files ────────────────────────────────────
remove_generated_files() {
  step "Removing generated files"

  local env_file="${REPO_ROOT}/.env"
  if [[ -f "${env_file}" ]]; then
    rm -f "${env_file}"
    success "Removed: ${env_file}"
  fi
}

# ── Summary ───────────────────────────────────────────────────
print_summary() {
  echo ""
  echo -e "${GREEN}${BOLD}Teardown complete.${RESET}"
  echo ""
  echo "  All Project Aether infrastructure has been removed."
  if [[ "${KEEP_VOLUMES}" == "true" ]]; then
    echo -e "  ${YELLOW}Named volumes were preserved (--keep-volumes).${RESET}"
  fi
  echo ""
  echo -e "  To provision again: ${CYAN}make bootstrap${RESET}"
  echo ""
}

# ── Main ──────────────────────────────────────────────────────
main() {
  echo -e "${RED}${BOLD}Project Aether — Teardown${RESET}"
  echo ""

  confirm_teardown
  stop_compose_services
  destroy_terraform_resources
  remove_volumes
  prune_networks
  remove_generated_files
  print_summary
}

main "$@"
