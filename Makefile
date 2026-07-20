.DEFAULT_GOAL := help

# Load .env if exists (no hardcoding)
ifneq (,$(wildcard ./.env))
    include .env
    export
endif

# Defaults — override via .env or CLI: DOCKER_TAG=v2 make docker-build
DOCKER_IMAGE    ?= $(or $(DOCKERHUB_USERNAME),elmghari)/library-backend
DOCKER_TAG      ?= latest
K8S_ENV         ?= dev
MVNW            = cd app && ./mvnw
SONAR_HOST_URL  ?= http://localhost:9000
SONAR_TOKEN     ?= squ_1201dd99fc2a0083265b0d3b2da4f87cda8e2089

# ──────────────────────────────────────────────
#  HELP
# ──────────────────────────────────────────────

.PHONY: help
help: ## Show this help message
	@grep -h -E '^[a-zA-Z_-]+:.*##' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "\033[36m  %-24s\033[0m %s\n", $$1, $$2}'

# ──────────────────────────────────────────────
#  LOCAL DEV (Docker Compose)
# ──────────────────────────────────────────────

.PHONY: start stop logs
start: ## Start Jenkins + SonarQube
	docker compose -f docker/docker-compose.yml up -d

stop: ## Stop Jenkins + SonarQube
	docker compose -f docker/docker-compose.yml down

logs: ## View Jenkins + SonarQube logs
	docker compose -f docker/docker-compose.yml logs -f

# ──────────────────────────────────────────────
#  BUILD & TEST (Maven)
# ──────────────────────────────────────────────

.PHONY: build test test-class sonar owasp
build: ## Build + run all tests
	$(MVNW) clean package

test: ## Run all tests
	$(MVNW) test

test-class: ## Run a specific test class (TEST=MapperTest)
	$(MVNW) test -Dtest=$(TEST)

sonar: ## Run SonarQube analysis
	$(MVNW) sonar:sonar -Dsonar.host.url=$(SONAR_HOST_URL) -Dsonar.token=$(SONAR_TOKEN)

owasp: ## Run OWASP dependency check (fails on CVSS >= 7)
	$(MVNW) org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

# ──────────────────────────────────────────────
#  DOCKER
# ──────────────────────────────────────────────

.PHONY: docker-build docker-run docker-push
docker-build: ## Build Docker image locally
	docker build -t $(DOCKER_IMAGE):$(DOCKER_TAG) .

docker-run: ## Run the Docker image locally
	docker run -p 8080:8080 --env-file .env $(DOCKER_IMAGE):$(DOCKER_TAG)

docker-push: ## Push image to DockerHub
	docker push $(DOCKER_IMAGE):$(DOCKER_TAG)
	docker push $(DOCKER_IMAGE):latest

# ──────────────────────────────────────────────
#  MONITORING (Prometheus + Grafana)
# ──────────────────────────────────────────────

.PHONY: monitoring-start monitoring-stop monitoring-logs
monitoring-start: ## Start Prometheus + Grafana
	docker compose -f docker/docker-compose.monitoring.yml up -d

monitoring-stop: ## Stop Prometheus + Grafana
	docker compose -f docker/docker-compose.monitoring.yml down

monitoring-logs: ## View monitoring logs
	docker compose -f docker/docker-compose.monitoring.yml logs -f

# ──────────────────────────────────────────────
#  KUBERNETES (Kustomize)
# ──────────────────────────────────────────────

.PHONY: k8s-diff k8s-apply k8s-status k8s-logs k8s-rollout k8s-rollback deploy-dev deploy-prod
k8s-diff: ## Show K8s diff (dry-run)
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl diff -f -

k8s-apply: ## Apply K8s manifests
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl apply -f -

k8s-status: ## Show K8s deployment status
	kubectl get pods -n $(K8S_ENV) -l app=library-backend
	kubectl get svc -n $(K8S_ENV) -l app=library-backend

k8s-logs: ## View K8s pod logs
	kubectl logs -n $(K8S_ENV) -l app=library-backend --tail=100 -f

k8s-rollout: ## Restart K8s deployment
	kubectl rollout restart deployment/library-backend -n $(K8S_ENV)

k8s-rollback: ## Rollback K8s deployment
	kubectl rollout undo deployment/library-backend -n $(K8S_ENV)

deploy-dev: ## Deploy to dev environment
	$(MAKE) cd-deploy K8S_ENV=dev

deploy-prod: ## Deploy to prod environment
	$(MAKE) cd-deploy K8S_ENV=prod

# ──────────────────────────────────────────────
#  MINIKUBE
# ──────────────────────────────────────────────

.PHONY: minikube-start minikube-tunnel minikube-stop minikube-delete
minikube-start: ## Start Minikube cluster
	minikube start --cpus=4 --memory=8192

minikube-tunnel: ## Expose LoadBalancer (run in separate terminal)
	minikube tunnel

minikube-stop: ## Stop Minikube
	minikube stop

minikube-delete: ## Delete Minikube cluster
	minikube delete

# ──────────────────────────────────────────────
#  CI PIPELINE (minimal — mirrors jenkins/ci.groovy)
# ──────────────────────────────────────────────

.PHONY: ci-sonar ci-owasp ci-build ci-docker ci-local
ci-sonar: ## CI: SonarQube analysis
	$(MVNW) sonar:sonar -Dsonar.host.url=$(SONAR_HOST_URL) -Dsonar.token=$(SONAR_TOKEN)

ci-owasp: ## CI: OWASP dependency check
	$(MVNW) org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

ci-build: ## CI: Build + run tests
	$(MVNW) clean package

ci-docker: ## CI: Build + push Docker image
	docker build -t $(DOCKER_IMAGE):$(DOCKER_TAG) .
	docker push $(DOCKER_IMAGE):$(DOCKER_TAG)
	docker push $(DOCKER_IMAGE):latest

ci-local: ci-sonar ci-owasp ci-build ci-docker ## CI: Full local pipeline

# ──────────────────────────────────────────────
#  CD PIPELINE (mirrors jenkins/cd.groovy)
# ──────────────────────────────────────────────

.PHONY: cd-deploy cd-verify cd-rollback cd-full
cd-deploy: ## CD: Deploy + set image
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl apply -f -
	kubectl set image deployment/library-backend library-backend=$(DOCKER_IMAGE):$(DOCKER_TAG) -n $(K8S_ENV)

cd-verify: ## CD: Verify rollout
	kubectl rollout status deployment/library-backend -n $(K8S_ENV) --timeout=300s

cd-rollback: ## CD: Rollback deployment
	kubectl rollout undo deployment/library-backend -n $(K8S_ENV) || true

cd-full: cd-deploy cd-verify ## CD: Full pipeline

# ──────────────────────────────────────────────
#  CLEANUP
# ──────────────────────────────────────────────

.PHONY: clean clean-all
clean: ## Clean build artifacts
	$(MVNW) clean
	docker system prune -f

clean-all: ## Full cleanup (removes Docker images too!)
	$(MVNW) clean
	docker system prune -a -f --volumes
