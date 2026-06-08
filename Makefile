# ============================================================
# Project Aether — Makefile
#
# Provides a unified interface for all infrastructure and
# development operations.
#
# Usage: make <target>
# ============================================================

SHELL := /usr/bin/env bash

# ── Configuration ─────────────────────────────────────────────
PROJECT_NAME  ?= aether
TF_ENV        ?= local
TF_DIR        := terraform/environments/$(TF_ENV)
COMPOSE_BASE  := docker-compose/base.yml
COMPOSE_LOCAL := docker-compose/override.local.yml
COMPOSE_MON   := docker-compose/override.monitoring.yml
COMPOSE_CMD   := docker compose -f $(COMPOSE_BASE) -f $(COMPOSE_LOCAL)
COMPOSE_MON_CMD := docker compose -f $(COMPOSE_BASE) -f $(COMPOSE_LOCAL) -f $(COMPOSE_MON)

# Colours
BOLD   := \033[1m
CYAN   := \033[0;36m
GREEN  := \033[0;32m
YELLOW := \033[1;33m
RED    := \033[0;31m
RESET  := \033[0m

# ── Default target ────────────────────────────────────────────
.DEFAULT_GOAL := help

.PHONY: help
help: ## Show this help message
	@echo ""
	@printf "$(BOLD)$(CYAN)Project Aether — Infrastructure Makefile$(RESET)\n"
	@echo ""
	@printf "$(BOLD)Usage:$(RESET) make $(CYAN)<target>$(RESET) [TF_ENV=local|production]\n"
	@echo ""
	@printf "$(BOLD)Terraform:$(RESET)\n"
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*?##/ { \
		if ($$2 ~ /^\[tf\]/) printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, substr($$2, 5) \
	}' $(MAKEFILE_LIST)
	@echo ""
	@printf "$(BOLD)Docker Compose:$(RESET)\n"
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*?##/ { \
		if ($$2 ~ /^\[dc\]/) printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, substr($$2, 5) \
	}' $(MAKEFILE_LIST)
	@echo ""
	@printf "$(BOLD)Workflow:$(RESET)\n"
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z_-]+:.*?##/ { \
		if ($$2 !~ /^\[(tf|dc)\]/) printf "  $(CYAN)%-20s$(RESET) %s\n", $$1, $$2 \
	}' $(MAKEFILE_LIST)
	@echo ""

# ── Terraform targets ─────────────────────────────────────────
.PHONY: init
init: ## [tf] Initialize Terraform working directory (TF_ENV=local)
	@printf "$(BOLD)$(CYAN)Initializing Terraform [$(TF_ENV)]...$(RESET)\n"
	terraform -chdir=$(TF_DIR) init -upgrade -input=false

.PHONY: plan
plan: init ## [tf] Generate and display an execution plan
	@printf "$(BOLD)$(CYAN)Planning Terraform [$(TF_ENV)]...$(RESET)\n"
	terraform -chdir=$(TF_DIR) plan -input=false -var-file=terraform.tfvars

.PHONY: apply
apply: init ## [tf] Apply the Terraform plan (auto-approve for local)
	@printf "$(BOLD)$(CYAN)Applying Terraform [$(TF_ENV)]...$(RESET)\n"
	@if [ "$(TF_ENV)" = "production" ]; then \
		printf "$(YELLOW)Production apply requires explicit confirmation$(RESET)\n"; \
		terraform -chdir=$(TF_DIR) apply -input=false; \
	else \
		terraform -chdir=$(TF_DIR) apply -auto-approve -input=false -var-file=terraform.tfvars; \
	fi

.PHONY: destroy
destroy: ## [tf] Destroy all Terraform-managed resources
	@printf "$(RED)$(BOLD)Destroying Terraform resources [$(TF_ENV)]...$(RESET)\n"
	@if [ "$(TF_ENV)" = "local" ]; then \
		terraform -chdir=$(TF_DIR) destroy -auto-approve -input=false -var-file=terraform.tfvars; \
	else \
		terraform -chdir=$(TF_DIR) destroy -input=false; \
	fi

.PHONY: fmt
fmt: ## [tf] Format all Terraform files in-place
	@printf "$(CYAN)Formatting Terraform files...$(RESET)\n"
	terraform fmt -recursive terraform/
	@printf "$(GREEN)Format complete$(RESET)\n"

.PHONY: validate
validate: init ## [tf] Validate Terraform configuration syntax
	@printf "$(CYAN)Validating Terraform configuration...$(RESET)\n"
	terraform -chdir=$(TF_DIR) validate
	@printf "$(GREEN)Validation passed$(RESET)\n"

.PHONY: output
output: ## [tf] Show Terraform outputs for current environment
	terraform -chdir=$(TF_DIR) output

.PHONY: state-list
state-list: ## [tf] List all resources in the Terraform state
	terraform -chdir=$(TF_DIR) state list

# ── Docker Compose targets ────────────────────────────────────
.PHONY: up
up: ## [dc] Start all application services (with local override)
	@printf "$(BOLD)$(CYAN)Starting Project Aether services...$(RESET)\n"
	$(COMPOSE_CMD) up -d --remove-orphans
	@printf "$(GREEN)Services started. Run 'make health' to verify.$(RESET)\n"

.PHONY: down
down: ## [dc] Stop all application services
	@printf "$(CYAN)Stopping Project Aether services...$(RESET)\n"
	$(COMPOSE_CMD) down --remove-orphans

.PHONY: restart
restart: down up ## [dc] Restart all application services

.PHONY: logs
logs: ## [dc] Follow logs from all services (Ctrl+C to stop)
	$(COMPOSE_CMD) logs -f --tail=100

.PHONY: ps
ps: ## [dc] Show status of all services
	$(COMPOSE_CMD) ps

.PHONY: monitoring-up
monitoring-up: ## [dc] Start monitoring stack (Prometheus + Grafana)
	@printf "$(BOLD)$(CYAN)Starting monitoring stack...$(RESET)\n"
	$(COMPOSE_MON_CMD) up -d prometheus grafana
	@printf "$(GREEN)Prometheus: http://localhost:9090$(RESET)\n"
	@printf "$(GREEN)Grafana:    http://localhost:3000  (admin / aether-dev-secret)$(RESET)\n"

.PHONY: monitoring-down
monitoring-down: ## [dc] Stop monitoring stack
	@printf "$(CYAN)Stopping monitoring stack...$(RESET)\n"
	$(COMPOSE_MON_CMD) stop prometheus grafana

# ── Workflow targets ──────────────────────────────────────────
.PHONY: bootstrap
bootstrap: ## Full bootstrap: terraform apply + wait for healthy services
	@./scripts/bootstrap.sh

.PHONY: teardown
teardown: ## Full teardown: stop services + terraform destroy + volume prune
	@./scripts/teardown.sh

.PHONY: health
health: ## Run health checks against all services
	@./scripts/health-check.sh

.PHONY: rotate-secrets
rotate-secrets: ## Rotate Redis/Kafka/app secrets and update .env
	@./scripts/rotate-secrets.sh

.PHONY: clean
clean: ## Remove .terraform dirs, plan files, crash logs, and generated .env
	@printf "$(CYAN)Cleaning generated files...$(RESET)\n"
	find terraform/ -type d -name '.terraform' -exec rm -rf {} + 2>/dev/null || true
	find terraform/ -name '*.tfstate' -o -name '*.tfstate.backup' \
	     -o -name 'tfplan' -o -name 'crash.log' | xargs rm -f 2>/dev/null || true
	rm -f .env
	@printf "$(GREEN)Clean complete$(RESET)\n"

.PHONY: ci-check
ci-check: ## Run the same checks as CI (fmt + validate + plan)
	@printf "$(BOLD)$(CYAN)Running CI checks locally...$(RESET)\n"
	@$(MAKE) --no-print-directory fmt
	@$(MAKE) --no-print-directory validate
	@$(MAKE) --no-print-directory plan
	@printf "$(GREEN)$(BOLD)All CI checks passed$(RESET)\n"

# ── Utility ───────────────────────────────────────────────────
.PHONY: env-show
env-show: ## Display current .env contents (masked secrets)
	@if [ -f .env ]; then \
		grep -v "PASSWORD\|SECRET\|TOKEN\|KEY" .env || true; \
		echo ""; \
		printf "$(YELLOW)(Secret values masked)$(RESET)\n"; \
	else \
		printf "$(YELLOW).env not found. Run 'make bootstrap' first.$(RESET)\n"; \
	fi

.PHONY: version
version: ## Show tool versions
	@printf "$(BOLD)Tool Versions:$(RESET)\n"
	@printf "  Terraform:      "; terraform version -json 2>/dev/null | python3 -c "import sys,json; print(json.load(sys.stdin).get('terraform_version','unknown'))" 2>/dev/null || terraform version 2>/dev/null | head -1 || echo "not found"
	@printf "  Docker:         "; docker version --format '{{.Server.Version}}' 2>/dev/null || echo "not found"
	@printf "  Docker Compose: "; docker compose version --short 2>/dev/null || echo "not found"
	@printf "  Make:           "; make --version 2>/dev/null | head -1 || echo "not found"
