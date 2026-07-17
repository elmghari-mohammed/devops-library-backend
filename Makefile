.DEFAULT_GOAL := help

# Load .env if exists (no hardcoding)
ifneq (,$(wildcard ./.env))
    include .env
    export
endif

# Defaults — override via .env or CLI: DOCKER_TAG=v2 make docker-build
DOCKER_IMAGE ?= $(or $(DOCKERHUB_USERNAME),elmghari)/library-backend
DOCKER_TAG   ?= latest
K8S_ENV      ?= dev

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
	./mvnw clean package

test: ## Run all tests
	./mvnw test

test-class: ## Run a specific test class (TEST=MapperTest)
	./mvnw test -Dtest=$(TEST)

sonar: ## Run SonarQube analysis
	./mvnw sonar:sonar

owasp: ## Run OWASP dependency check (fails on CVSS >= 7)
	./mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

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
	$(MAKE) k8s-apply K8S_ENV=dev

deploy-prod: ## Deploy to prod environment
	$(MAKE) k8s-apply K8S_ENV=prod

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
#  CI PIPELINE (mirrors jenkins/ci.groovy)
# ──────────────────────────────────────────────

.PHONY: ci-sonar ci-quality-gate ci-owasp ci-build ci-docker ci-local
ci-sonar: ## CI: SonarQube analysis
	./mvnw sonar:sonar -Dsonar.projectKey=library-backend

ci-quality-gate: ## CI: Wait for SonarQube quality gate
	@echo "Quality gate must be checked in SonarQube UI"

ci-owasp: ## CI: OWASP dependency check
	./mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

ci-build: ## CI: Build + test + publish reports
	./mvnw clean package -DskipTests=false

ci-docker: ## CI: Build + push Docker image
	docker build -t $(DOCKER_IMAGE):$(DOCKER_TAG) .
	docker push $(DOCKER_IMAGE):$(DOCKER_TAG)
	docker push $(DOCKER_IMAGE):latest

ci-local: ci-sonar ci-owasp ci-build ci-docker ## CI: Full local pipeline

# ──────────────────────────────────────────────
#  CD PIPELINE (mirrors jenkins/cd.groovy)
# ──────────────────────────────────────────────

.PHONY: cd-validate cd-diff cd-deploy cd-verify cd-health cd-rollback cd-full
cd-validate: ## CD: Validate Kustomize overlay exists
	@test -d kubernetes/overlays/$(K8S_ENV) || (echo "ERROR: Overlay $(K8S_ENV) not found" && exit 1)
	@kustomize build kubernetes/overlays/$(K8S_ENV) > /tmp/k8s-$(K8S_ENV).yaml
	@echo "=== Generated manifest ==="
	@cat /tmp/k8s-$(K8S_ENV).yaml

cd-diff: ## CD: Show diff (dry-run)
	kubectl diff -f /tmp/k8s-$(K8S_ENV).yaml || true

cd-deploy: ## CD: Apply manifests + set image
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl apply -f -
	kubectl set image deployment/library-backend \
		library-backend=$(DOCKER_IMAGE):$(DOCKER_TAG) \
		-n $(K8S_ENV) --record

cd-verify: ## CD: Verify rollout status
	kubectl rollout status deployment/library-backend -n $(K8S_ENV) --timeout=300s
	$(MAKE) k8s-status K8S_ENV=$(K8S_ENV)

cd-health: ## CD: Health check via actuator
	@sleep 10
	@POD=$$(kubectl get pods -n $(K8S_ENV) -l app=library-backend -o jsonpath='{.items[0].metadata.name}'); \
	kubectl exec -n $(K8S_ENV) $$POD -- curl -sf http://localhost:8080/actuator/health | grep UP

cd-rollback: ## CD: Rollback on failure
	kubectl rollout undo deployment/library-backend -n $(K8S_ENV) || true
	@echo "Rollback triggered"

cd-full: cd-validate cd-deploy cd-verify cd-health ## CD: Full deployment pipeline

# ──────────────────────────────────────────────
#  CLEANUP
# ──────────────────────────────────────────────

.PHONY: clean clean-all
clean: ## Clean build artifacts
	./mvnw clean
	docker system prune -f

clean-all: ## Full cleanup (removes Docker images too!)
	./mvnw clean
	docker system prune -a -f --volumes
