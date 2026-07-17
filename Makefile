.PHONY: help start stop deploy-dev deploy-prod build test sonar owasp docker-build docker-push k8s-diff k8s-apply k8s-status logs clean

# Configuration
DOCKER_IMAGE = elmghari/library-backend
DOCKER_TAG ?= latest
K8S_ENV ?= dev

help: ## Afficher cette aide
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-20s\033[0m %s\n", $$1, $$2}'

# ============================================
# DÉVELOPPEMENT LOCAL
# ============================================

start: ## Démarrer Jenkins + SonarQube (Docker Compose)
	docker compose -f infra/local/docker-compose.yml up -d

stop: ## Arrêter Jenkins + SonarQube
	docker compose -f infra/local/docker-compose.yml down

logs: ## Voir les logs Jenkins + SonarQube
	docker compose -f infra/local/docker-compose.yml logs -f

# ============================================
# BUILD & TEST (Maven)
# ============================================

build: ## Build + tests (Maven)
	./mvnw clean package

test: ## Lancer tous les tests
	./mvnw test

test-class: ## Lancer une classe de test spécifique (ex: make test-class TEST=MapperTest)
	./mvnw test -Dtest=$(TEST)

sonar: ## Analyser avec SonarQube
	./mvnw sonar:sonar

owasp: ## Scan OWASP Dependency Check
	./mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7

# ============================================
# DOCKER
# ============================================

docker-build: ## Build image Docker localement
	docker build -t $(DOCKER_IMAGE):$(DOCKER_TAG) .

docker-run: ## Lancer l'image Docker localement
	docker run -p 8080:8080 --env-file .env $(DOCKER_IMAGE):$(DOCKER_TAG)

docker-push: ## Push image vers DockerHub
	docker push $(DOCKER_IMAGE):$(DOCKER_TAG)
	docker push $(DOCKER_IMAGE):latest

# ============================================
# KUBERNETES (Kustomize)
# ============================================

k8s-diff: ## Diff K8s sans appliquer (dry-run)
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl diff -f -

k8s-apply: ## Appliquer manifests K8s (Kustomize)
	kustomize build kubernetes/overlays/$(K8S_ENV) | kubectl apply -f -

k8s-status: ## Statut déploiement K8s
	kubectl get pods -n $(K8S_ENV) -l app=library-backend
	kubectl get svc -n $(K8S_ENV) -l app=library-backend

k8s-logs: ## Logs pods K8s
	kubectl logs -n $(K8S_ENV) -l app=library-backend --tail=100 -f

k8s-rollout: ## Redémarrer le déploiement
	kubectl rollout restart deployment/library-backend -n $(K8S_ENV)

k8s-rollback: ## Rollback déploiement
	kubectl rollout undo deployment/library-backend -n $(K8S_ENV)

deploy-dev: ## Déployer sur dev (K8S_ENV=dev)
	$(MAKE) k8s-apply K8S_ENV=dev

deploy-prod: ## Déployer sur prod (K8S_ENV=prod)
	$(MAKE) k8s-apply K8S_ENV=prod

# ============================================
# MINIKUBE
# ============================================

minikube-start: ## Démarrer Minikube
	minikube start --cpus=4 --memory=8192

minikube-tunnel: ## Exposer LoadBalancer (lancer dans un terminal à part)
	minikube tunnel

minikube-stop: ## Arrêter Minikube
	minikube stop

minikube-delete: ## Supprimer Minikube
	minikube delete

# ============================================
# CI/CD LOCAL (simulation)
# ============================================

ci-local: build sonar owasp docker-build ## Pipeline CI complet local

# ============================================
# NETTOYAGE
# ============================================

clean: ## Nettoyer artefacts build
	./mvnw clean
	docker system prune -f

clean-all: ## Nettoyage complet (attention: supprime images Docker)
	./mvnw clean
	docker system prune -a -f --volumes