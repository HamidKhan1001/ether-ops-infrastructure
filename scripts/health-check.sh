#!/usr/bin/env bash
# ============================================================
# Project Aether — Health Check Script
#
# Checks the health of all Aether services:
#   - Redis: redis-cli ping
#   - Kafka: broker API versions probe
#   - Gateway, Orchestrator, Worker, Telemetry: HTTP /health
#
# Usage: ./scripts/health-check.sh [--json] [--quiet]
# Exit code: 0 if all pass, 1 if any fail
# ============================================================

set -euo pipefail

# ── Constants ─────────────────────────────────────────────────
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

REDIS_HOST="${REDIS_HOST:-localhost}"
REDIS_PORT="${REDIS_PORT:-6379}"
KAFKA_HOST="${KAFKA_HOST:-localhost}"
KAFKA_PORT="${KAFKA_PORT:-9092}"
GATEWAY_HOST="${GATEWAY_HOST:-localhost}"
GATEWAY_PORT="${GATEWAY_PORT:-8080}"
ORCHESTRATOR_HOST="${ORCHESTRATOR_HOST:-localhost}"
ORCHESTRATOR_PORT="${ORCHESTRATOR_PORT:-8081}"
WORKER_HOST="${WORKER_HOST:-localhost}"
WORKER_PORT="${WORKER_PORT:-8082}"
TELEMETRY_HOST="${TELEMETRY_HOST:-localhost}"
TELEMETRY_PORT="${TELEMETRY_PORT:-9000}"

HTTP_TIMEOUT=5
OUTPUT_JSON=false
QUIET=false

# ── Colours ───────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
RESET='\033[0m'

# ── Argument parsing ──────────────────────────────────────────
for arg in "$@"; do
  case "$arg" in
    --json)  OUTPUT_JSON=true ;;
    --quiet) QUIET=true ;;
    -h|--help)
      echo "Usage: $0 [--json] [--quiet]"
      echo "  --json   Output results as JSON"
      echo "  --quiet  Suppress per-service output; only print summary"
      exit 0
      ;;
    *) echo "Unknown argument: $arg" >&2; exit 1 ;;
  esac
done

# ── State ─────────────────────────────────────────────────────
declare -A SERVICE_STATUS=()
declare -A SERVICE_MESSAGE=()
declare -A SERVICE_LATENCY=()
TOTAL_PASS=0
TOTAL_FAIL=0

# ── Helpers ───────────────────────────────────────────────────
log() { [[ "${QUIET}" == "false" ]] && echo -e "$*" || true; }

record_pass() {
  local service="$1"
  local message="${2:-OK}"
  local latency="${3:-0}"
  SERVICE_STATUS["${service}"]="PASS"
  SERVICE_MESSAGE["${service}"]="${message}"
  SERVICE_LATENCY["${service}"]="${latency}"
  TOTAL_PASS=$((TOTAL_PASS + 1))
}

record_fail() {
  local service="$1"
  local message="${2:-FAILED}"
  SERVICE_STATUS["${service}"]="FAIL"
  SERVICE_MESSAGE["${service}"]="${message}"
  SERVICE_LATENCY["${service}"]="N/A"
  TOTAL_FAIL=$((TOTAL_FAIL + 1))
}

print_result() {
  local service="$1"
  local status="${SERVICE_STATUS[${service}]}"
  local message="${SERVICE_MESSAGE[${service}]}"
  local latency="${SERVICE_LATENCY[${service}]}"

  if [[ "${status}" == "PASS" ]]; then
    log "  ${GREEN}[PASS]${RESET} ${BOLD}${service}${RESET} — ${message} ${BLUE}(${latency}ms)${RESET}"
  else
    log "  ${RED}[FAIL]${RESET} ${BOLD}${service}${RESET} — ${message}"
  fi
}

# Time an operation and capture its exit code
time_check() {
  local start end elapsed
  start=$(date +%s%3N 2>/dev/null || python3 -c "import time; print(int(time.time()*1000))")
  "$@"
  local rc=$?
  end=$(date +%s%3N 2>/dev/null || python3 -c "import time; print(int(time.time()*1000))")
  elapsed=$((end - start))
  echo "${elapsed}"
  return ${rc}
}

# ── Service checks ────────────────────────────────────────────
check_redis() {
  local service="aether-redis"
  log ""
  log "  Checking ${CYAN}Redis${RESET} (${REDIS_HOST}:${REDIS_PORT})..."

  # Try redis-cli inside the container first, fall back to host redis-cli
  local latency=0
  if docker ps --filter "name=aether-redis" --quiet 2>/dev/null | grep -q .; then
    local output
    if output=$(docker exec aether-redis redis-cli ping 2>&1) && [[ "${output}" == "PONG" ]]; then
      # Measure a SET/GET round-trip for meaningful latency
      local start end
      start=$(date +%s%3N 2>/dev/null || echo 0)
      docker exec aether-redis redis-cli set _healthcheck "1" EX 10 >/dev/null 2>&1 || true
      docker exec aether-redis redis-cli get _healthcheck >/dev/null 2>&1 || true
      end=$(date +%s%3N 2>/dev/null || echo 0)
      latency=$((end - start))
      record_pass "${service}" "redis-cli PING → PONG" "${latency}"
    else
      record_fail "${service}" "redis-cli ping failed: ${output}"
    fi
  elif command -v redis-cli >/dev/null 2>&1; then
    local start end
    start=$(date +%s%3N 2>/dev/null || echo 0)
    if redis-cli -h "${REDIS_HOST}" -p "${REDIS_PORT}" ping 2>/dev/null | grep -q "PONG"; then
      end=$(date +%s%3N 2>/dev/null || echo 0)
      latency=$((end - start))
      record_pass "${service}" "redis-cli PING → PONG" "${latency}"
    else
      record_fail "${service}" "redis-cli ping failed (host: ${REDIS_HOST}:${REDIS_PORT})"
    fi
  else
    # Pure TCP check as last resort
    if nc -z -w2 "${REDIS_HOST}" "${REDIS_PORT}" 2>/dev/null; then
      record_pass "${service}" "TCP port ${REDIS_PORT} open (redis-cli not available for full check)" "N/A"
    else
      record_fail "${service}" "TCP port ${REDIS_PORT} unreachable"
    fi
  fi

  print_result "${service}"
}

check_kafka() {
  local service="aether-kafka"
  log ""
  log "  Checking ${CYAN}Kafka${RESET} (${KAFKA_HOST}:${KAFKA_PORT})..."

  if docker ps --filter "name=aether-kafka" --quiet 2>/dev/null | grep -q .; then
    local start end latency
    start=$(date +%s%3N 2>/dev/null || echo 0)
    if docker exec aether-kafka kafka-broker-api-versions.sh \
        --bootstrap-server "localhost:9092" >/dev/null 2>&1; then
      end=$(date +%s%3N 2>/dev/null || echo 0)
      latency=$((end - start))
      record_pass "${service}" "broker API versions probe succeeded" "${latency}"
    else
      record_fail "${service}" "kafka-broker-api-versions.sh probe failed"
    fi
  elif nc -z -w2 "${KAFKA_HOST}" "${KAFKA_PORT}" 2>/dev/null; then
    record_pass "${service}" "TCP port ${KAFKA_PORT} open (container not found for deep check)" "N/A"
  else
    record_fail "${service}" "TCP port ${KAFKA_PORT} unreachable and container not found"
  fi

  print_result "${service}"
}

check_http_service() {
  local service="$1"
  local host="$2"
  local port="$3"
  local path="${4:-/health}"

  log ""
  log "  Checking ${CYAN}${service}${RESET} (http://${host}:${port}${path})..."

  local url="http://${host}:${port}${path}"
  local start end latency
  start=$(date +%s%3N 2>/dev/null || echo 0)

  local http_code
  if http_code=$(curl \
      --silent \
      --output /dev/null \
      --write-out "%{http_code}" \
      --max-time "${HTTP_TIMEOUT}" \
      --connect-timeout 3 \
      "${url}" 2>/dev/null); then
    end=$(date +%s%3N 2>/dev/null || echo 0)
    latency=$((end - start))

    if [[ "${http_code}" =~ ^2[0-9]{2}$ ]]; then
      record_pass "${service}" "HTTP ${http_code} from ${url}" "${latency}"
    else
      record_fail "${service}" "HTTP ${http_code} from ${url} (expected 2xx)"
    fi
  else
    record_fail "${service}" "Connection refused or timeout to ${url}"
  fi

  print_result "${service}"
}

# ── JSON output ───────────────────────────────────────────────
output_json() {
  local overall="pass"
  [[ ${TOTAL_FAIL} -gt 0 ]] && overall="fail"

  echo "{"
  echo "  \"overall\": \"${overall}\","
  echo "  \"timestamp\": \"$(date -u +%Y-%m-%dT%H:%M:%SZ)\","
  echo "  \"summary\": {"
  echo "    \"pass\": ${TOTAL_PASS},"
  echo "    \"fail\": ${TOTAL_FAIL},"
  echo "    \"total\": $((TOTAL_PASS + TOTAL_FAIL))"
  echo "  },"
  echo "  \"services\": {"

  local first=true
  for service in "${!SERVICE_STATUS[@]}"; do
    [[ "${first}" == "false" ]] && echo ","
    echo -n "    \"${service}\": {"
    echo -n "\"status\": \"${SERVICE_STATUS[${service}]}\","
    echo -n " \"message\": \"${SERVICE_MESSAGE[${service}]}\","
    echo -n " \"latency_ms\": \"${SERVICE_LATENCY[${service}]}\""
    echo -n "}"
    first=false
  done

  echo ""
  echo "  }"
  echo "}"
}

# ── Summary ───────────────────────────────────────────────────
print_summary() {
  echo ""
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo -e "${BOLD}  Health Check Summary${RESET}"
  echo -e "${BOLD}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${RESET}"
  echo -e "  Total:   $((TOTAL_PASS + TOTAL_FAIL))"
  echo -e "  ${GREEN}Passing: ${TOTAL_PASS}${RESET}"
  if [[ ${TOTAL_FAIL} -gt 0 ]]; then
    echo -e "  ${RED}Failing: ${TOTAL_FAIL}${RESET}"
  else
    echo -e "  Failing: 0"
  fi
  echo ""

  if [[ ${TOTAL_FAIL} -eq 0 ]]; then
    echo -e "  ${GREEN}${BOLD}All services healthy${RESET}"
  else
    echo -e "  ${RED}${BOLD}${TOTAL_FAIL} service(s) unhealthy — check logs above${RESET}"
  fi
  echo ""
}

# ── Main ──────────────────────────────────────────────────────
main() {
  # Source .env for port overrides if available
  local env_file="${REPO_ROOT}/.env"
  if [[ -f "${env_file}" ]]; then
    # shellcheck disable=SC1090
    set -a; source "${env_file}"; set +a
  fi

  if [[ "${QUIET}" == "false" ]]; then
    echo -e "${BOLD}${CYAN}Project Aether — Health Check${RESET}"
    echo -e "${BLUE}$(date -u '+%Y-%m-%d %H:%M:%S UTC')${RESET}"
  fi

  check_redis
  check_kafka
  check_http_service "aether-gateway"     "${GATEWAY_HOST}"     "${GATEWAY_PORT}"     "/health"
  check_http_service "aether-orchestrator" "${ORCHESTRATOR_HOST}" "${ORCHESTRATOR_PORT}" "/health"
  check_http_service "aether-worker"      "${WORKER_HOST}"      "${WORKER_PORT}"      "/health"
  check_http_service "aether-telemetry"   "${TELEMETRY_HOST}"   "${TELEMETRY_PORT}"   "/health"

  if [[ "${OUTPUT_JSON}" == "true" ]]; then
    output_json
  else
    print_summary
  fi

  # Exit 1 if any service is unhealthy
  if [[ ${TOTAL_FAIL} -gt 0 ]]; then
    exit 1
  fi
}

main "$@"
