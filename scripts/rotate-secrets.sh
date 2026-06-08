#!/usr/bin/env bash
# ============================================================
# Project Aether — Secret Rotation Script
#
# Generates cryptographically secure random secrets for:
#   - Redis AUTH password
#   - Kafka SASL credentials
#
# Updates the .env file in the repo root and reminds the
# operator to restart services for new credentials to take
# effect.
#
# Usage: ./scripts/rotate-secrets.sh [--dry-run] [--force]
# ============================================================

set -euo pipefail

# ── Constants ─────────────────────────────────────────────────
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
readonly ENV_FILE="${REPO_ROOT}/.env"
readonly BACKUP_SUFFIX=".backup.$(date +%Y%m%d_%H%M%S)"

DRY_RUN=false
FORCE=false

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
    --dry-run) DRY_RUN=true ;;
    --force)   FORCE=true ;;
    -h|--help)
      echo "Usage: $0 [--dry-run] [--force]"
      echo ""
      echo "Options:"
      echo "  --dry-run  Print new secrets without writing to .env"
      echo "  --force    Skip confirmation prompt"
      exit 0
      ;;
    *) die "Unknown argument: $arg" ;;
  esac
done

# ── Dependency checks ─────────────────────────────────────────
check_dependencies() {
  if ! command -v openssl >/dev/null 2>&1; then
    die "openssl is required but not found. Install OpenSSL and retry."
  fi
}

# ── Confirmation ──────────────────────────────────────────────
confirm_rotation() {
  if [[ "${DRY_RUN}" == "true" ]] || [[ "${FORCE}" == "true" ]]; then
    return 0
  fi

  echo -e "${YELLOW}${BOLD}"
  echo "  ╔══════════════════════════════════════════════╗"
  echo "  ║           SECRET ROTATION                    ║"
  echo "  ╠══════════════════════════════════════════════╣"
  echo "  ║  This will generate new secrets for:         ║"
  echo "  ║    • Redis AUTH password                     ║"
  echo "  ║    • Kafka SASL username / password          ║"
  echo "  ║    • JWT signing secret                      ║"
  echo "  ║    • API Gateway shared secret               ║"
  echo "  ║                                              ║"
  echo "  ║  The .env file will be updated and services  ║"
  echo "  ║  MUST be restarted to pick up new secrets.   ║"
  echo "  ╚══════════════════════════════════════════════╝"
  echo -e "${RESET}"

  read -r -p "  Continue with secret rotation? [y/N]: " response
  case "${response}" in
    [yY]|[yY][eE][sS]) return 0 ;;
    *) info "Rotation cancelled."; exit 0 ;;
  esac
}

# ── Secret generation ─────────────────────────────────────────
generate_secret() {
  # 32 bytes → 64 hex characters — strong enough for symmetric secrets
  openssl rand -hex 32
}

generate_password() {
  # 24 bytes → 48 hex characters — suitable for passwords
  openssl rand -hex 24
}

generate_base64_secret() {
  # 32 bytes base64-encoded — suitable for JWT secrets
  openssl rand -base64 32 | tr -d '=' | tr '+/' '-_'
}

# ── .env manipulation ─────────────────────────────────────────
backup_env() {
  if [[ -f "${ENV_FILE}" ]]; then
    cp "${ENV_FILE}" "${ENV_FILE}${BACKUP_SUFFIX}"
    info "Backed up existing .env to: ${ENV_FILE}${BACKUP_SUFFIX}"
  fi
}

upsert_env_var() {
  local key="$1"
  local value="$2"

  if [[ "${DRY_RUN}" == "true" ]]; then
    echo -e "    ${CYAN}${key}${RESET}=${YELLOW}${value}${RESET}"
    return 0
  fi

  if [[ ! -f "${ENV_FILE}" ]]; then
    # Create a minimal .env if it doesn't exist
    touch "${ENV_FILE}"
    chmod 0600 "${ENV_FILE}"
  fi

  if grep -q "^${key}=" "${ENV_FILE}" 2>/dev/null; then
    # Replace existing entry (macOS-compatible sed)
    if [[ "$(uname)" == "Darwin" ]]; then
      sed -i '' "s|^${key}=.*|${key}=${value}|" "${ENV_FILE}"
    else
      sed -i "s|^${key}=.*|${key}=${value}|" "${ENV_FILE}"
    fi
  else
    # Append new entry
    echo "${key}=${value}" >> "${ENV_FILE}"
  fi
}

append_section_header() {
  local header="$1"
  if [[ "${DRY_RUN}" == "false" ]]; then
    if ! grep -q "# ${header}" "${ENV_FILE}" 2>/dev/null; then
      echo "" >> "${ENV_FILE}"
      echo "# ${header}" >> "${ENV_FILE}"
    fi
  fi
}

# ── Rotation ──────────────────────────────────────────────────
rotate_redis_secrets() {
  step "Rotating Redis secrets"

  local redis_password
  redis_password=$(generate_password)

  if [[ "${DRY_RUN}" == "true" ]]; then
    info "[DRY RUN] Would set:"
  fi

  append_section_header "Redis Authentication (rotated $(date -u +%Y-%m-%dT%H:%M:%SZ))"
  upsert_env_var "REDIS_PASSWORD"          "${redis_password}"
  upsert_env_var "REDIS_URL"               "redis://:${redis_password}@aether-redis:6379/0"
  upsert_env_var "REDIS_AUTH_TOKEN"        "${redis_password}"
  upsert_env_var "REDIS_SECRET_ROTATED_AT" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if [[ "${DRY_RUN}" == "false" ]]; then
    success "Redis AUTH password rotated"
  fi
}

rotate_kafka_secrets() {
  step "Rotating Kafka SASL secrets"

  local kafka_password kafka_inter_broker_secret
  kafka_password=$(generate_password)
  kafka_inter_broker_secret=$(generate_secret)

  if [[ "${DRY_RUN}" == "true" ]]; then
    info "[DRY RUN] Would set:"
  fi

  append_section_header "Kafka SASL Authentication (rotated $(date -u +%Y-%m-%dT%H:%M:%SZ))"
  upsert_env_var "KAFKA_SASL_USERNAME"          "aether-service"
  upsert_env_var "KAFKA_SASL_PASSWORD"          "${kafka_password}"
  upsert_env_var "KAFKA_INTER_BROKER_SECRET"    "${kafka_inter_broker_secret}"
  upsert_env_var "KAFKA_SECRET_ROTATED_AT"      "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if [[ "${DRY_RUN}" == "false" ]]; then
    success "Kafka SASL credentials rotated"
  fi
}

rotate_application_secrets() {
  step "Rotating application secrets"

  local jwt_secret api_gateway_secret session_encryption_key
  jwt_secret=$(generate_base64_secret)
  api_gateway_secret=$(generate_secret)
  session_encryption_key=$(generate_secret)

  if [[ "${DRY_RUN}" == "true" ]]; then
    info "[DRY RUN] Would set:"
  fi

  append_section_header "Application Secrets (rotated $(date -u +%Y-%m-%dT%H:%M:%SZ))"
  upsert_env_var "JWT_SECRET"                  "${jwt_secret}"
  upsert_env_var "API_GATEWAY_SHARED_SECRET"   "${api_gateway_secret}"
  upsert_env_var "SESSION_ENCRYPTION_KEY"      "${session_encryption_key}"
  upsert_env_var "APP_SECRETS_ROTATED_AT"      "$(date -u +%Y-%m-%dT%H:%M:%SZ)"

  if [[ "${DRY_RUN}" == "false" ]]; then
    success "Application secrets rotated"
  fi
}

# ── Post-rotation instructions ────────────────────────────────
print_post_rotation_instructions() {
  echo ""
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo -e "${BOLD}  Secret Rotation Complete${RESET}"
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo ""

  if [[ "${DRY_RUN}" == "true" ]]; then
    echo -e "  ${YELLOW}DRY RUN — no files were modified${RESET}"
    echo ""
    return 0
  fi

  echo -e "  ${GREEN}New secrets written to:${RESET} ${ENV_FILE}"
  echo ""
  echo -e "  ${YELLOW}${BOLD}ACTION REQUIRED: Services must be restarted${RESET}"
  echo -e "  to pick up the new credentials."
  echo ""
  echo -e "  ${BOLD}Restart commands:${RESET}"
  echo ""
  echo -e "  If using Docker Compose:"
  echo -e "    ${CYAN}make down && make up${RESET}"
  echo ""
  echo -e "  If using Terraform-managed containers:"
  echo -e "    ${CYAN}make apply${RESET}"
  echo ""
  echo -e "  If running services directly:"
  echo -e "    Reload the .env file and restart each service process."
  echo ""
  echo -e "  ${YELLOW}Note:${RESET} If Redis AUTH was changed, existing connections"
  echo -e "  will be rejected until services restart with new password."
  echo ""
  echo -e "  ${YELLOW}Note:${RESET} Kafka SASL changes require broker restart"
  echo -e "  before clients can authenticate with new credentials."
  echo ""
}

# ── Main ──────────────────────────────────────────────────────
main() {
  echo -e "${BOLD}${CYAN}Project Aether — Secret Rotation${RESET}"
  echo ""

  check_dependencies
  confirm_rotation

  if [[ "${DRY_RUN}" == "false" ]]; then
    backup_env
  fi

  rotate_redis_secrets
  rotate_kafka_secrets
  rotate_application_secrets
  print_post_rotation_instructions
}

main "$@"
