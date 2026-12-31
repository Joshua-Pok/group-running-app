COMPOSE = docker compose -f infra/compose.yaml

.PHONY: help setup env deps up down wipe ps logs test test-server test-app lint format

help: ## List the commands
	@grep -E '^[a-z-]+:.*##' Makefile | sed -E 's/:.*## /\t/' | expand -t 14

setup: env ## Run once after cloning: settings file and pre-commit hook
	git config core.hooksPath .githooks

env: infra/.env ## Create infra/.env with a random database password

infra/.env:
	@sed "s/change-me/$$(openssl rand -hex 24)/" infra/.env.example > $@ && chmod 600 $@
	@echo "Created $@"

deps: env ## Start only Postgres and Redis, for running services from your editor
	$(COMPOSE) up -d --wait postgres redis

up: env ## Build and start everything at http://localhost:8080
	cd server && ./gradlew bootJar
	$(COMPOSE) up -d --build --wait

down: ## Stop everything, keep the data
	$(COMPOSE) down

wipe: ## Stop everything and DELETE all local data
	$(COMPOSE) down --volumes

ps: ## Show what is running
	$(COMPOSE) ps

logs: ## Follow the logs
	$(COMPOSE) logs -f

test: test-server test-app ## Run every test

test-server: ## Java tests (needs Docker running)
	cd server && ./gradlew test

test-app: ## Dart analysis and tests
	cd app && flutter analyze && flutter test

lint: ## Check formatting and lint, without tests
	cd server && ./gradlew spotlessCheck testClasses
	cd app && dart format --output=none --set-exit-if-changed . && flutter analyze

format: ## Format Java and Dart code
	cd server && ./gradlew spotlessApply
	cd app && dart format .
