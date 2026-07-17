# DevOps Pipeline — library-backend

Pipeline CI/CD complet pour l'application Spring Boot **library-backend**.

## Architecture

| Principe | Implémentation |
|----------|----------------|
| **Single Responsibility** | Un fichier = une responsabilité (Dockerfile, Jenkins, Kustomize) |
| **Open/Closed** | Nouveaux environnements via overlays, nouveaux scripts sans toucher l'existant |
| **Security First** | `.env` gitignored, `imagePullSecrets`, utilisateur non-root Docker |
| **Kustomize** | Base + overlays (dev/staging/prod) pour DRY |

## Outils

| Outil | Rôle |
|-------|------|
| **Jenkins** | CI/CD (port 8081) |
| **SonarQube** | Qualité code (port 9000) |
| **Docker** | Conteneurisation multi-stage |
| **Kubernetes** | Orchestration (Minikube) |
| **Kustomize** | Gestion environnements |
| **OWASP** | Scan vulnérabilités dépendances |

## Démarrage rapide

```bash
# 1. Copier les variables d'environnement
cp .env.example .env

# 2. Éditer .env avec vos vraies valeurs
nano .env

# 3. Lancer Jenkins + SonarQube
docker compose -f docker/docker-compose.yml up -d

# 4. Démarrer Minikube
minikube start --cpus=4 --memory=8192

# 5. Déployer sur K8s (dev)
kustomize build kubernetes/overlays/dev | kubectl apply -f -

# 6. Exposer LoadBalancer
minikube tunnel
```

## Structure du projet

```
├── AGENTS.md                          # Documentation technique
├── README.md                          # Ce fichier
├── .env.example                       # Template variables d'env
├── .gitignore
├── Makefile                           # Commandes raccourcies
├── docker/
│   ├── Dockerfile                     # Image multi-stage (JDK → JRE)
│   ├── .dockerignore
│   └── docker-compose.yml             # Jenkins + SonarQube locaux
├── kubernetes/
│   ├── base/                          # Manifests de base (kustomize)
│   │   ├── kustomization.yaml
│   │   ├── namespace.yaml
│   │   ├── deployment.yaml
│   │   ├── service.yaml
│   │   └── hpa.yaml
│   └── overlays/                      # Environnements (Open/Closed)
│       ├── dev/kustomization.yaml     # 1 replica, dev, DEBUG
│       ├── staging/kustomization.yaml # 3 replicas, staging, INFO
│       └── prod/kustomization.yaml    # 5 replicas, prod, WARN
├── jenkins/
│   ├── ci.groovy                      # Pipeline CI (auto sur push)
│   └── cd.groovy                      # Pipeline CD (manuel, choix env/version)
├── sonarqube/
│   └── sonar-project.properties       # Config SonarQube
├── scripts/                           # Scripts helper
│   ├── start-stack.sh                 # Démarrage complet
│   ├── stop-stack.sh                  # Arrêt complet
│   └── deploy.sh                      # Déploiement K8s
└── docs/
```

## Pipelines

### CI (Jenkins - automatique sur push)
1. **Checkout** → 2. **SonarQube** → 3. **Quality Gate** → 4. **OWASP** (CVSS≥7 = fail)
5. **Build & Test** → 6. **Docker Build & Push** (tags `v{BUILD_NUMBER}` + `latest`)

### CD (Jenkins - manuel)
Paramètres : `ENVIRONMENT` (dev/prod) + `DOCKER_TAG` + `DRY_RUN`
1. **Checkout** → 2. **Validate Kustomize** → 3. **Dry-run/Diff** (optionnel)
4. **Deploy** (kustomize apply + set image) → 5. **Verify Rollout** → 6. **Health Check**

## Commandes utiles (Makefile)

```bash
make help              # Aide complète
make start             # Jenkins + SonarQube
make stop              # Arrêt outils
make build             # Maven clean package
make test              # Tests unitaires
make sonar             # SonarQube analyse
make owasp             # OWASP Dependency Check
make docker-build      # Build image Docker
make docker-push       # Push DockerHub
make deploy-dev        # Déployer dev (Kustomize)
make deploy-prod       # Déployer prod (Kustomize)
make k8s-status        # Statut pods/services
make k8s-logs          # Logs pods
make minikube-start    # Démarrer Minikube
make minikube-tunnel   # Tunnel LoadBalancer
make clean             # Nettoyage artefacts
```

## Scripts helper

```bash
./scripts/start-stack.sh      # Stack complète (Jenkins+SonarQube+Minikube+K8s)
./scripts/stop-stack.sh       # Arrêt complet
./scripts/deploy.sh dev v5    # Déployer version v5 sur dev
```

## Sécurité

- ✅ OWASP Dependency Check (échec sur CVSS ≥ 7)
- ✅ SonarQube Quality Gate (bloque pipeline)
- ✅ Docker non-root user
- ✅ `imagePullSecrets` pour DockerHub (pas de secrets en clair)
- ✅ `.env` exclu du git (utilisez `.env.example`)
- ✅ Jenkins credentials pour DockerHub & kubeconfig

## Profils K8s

| Env | Replicas | Profil Spring | Log Level | Resources (req/lim) |
|-----|----------|---------------|-----------|---------------------|
| dev | 1 | dev | DEBUG | 256Mi/250m → 512Mi/500m |
| staging | 3 | staging | INFO | 512Mi/500m → 1Gi/1000m |
| prod | 5 | prod | WARN | 512Mi/500m → 1Gi/1000m |

HPA : auto-scale 2-5 pods à 70% CPU (tous environnements)

## Health Checks

- **Liveness** : `/actuator/health/liveness`
- **Readiness** : `/actuator/health`
- **Startup** : initialDelay 30s, period 10s

## Extensibilité (Open/Closed)

| Besoin | Action |
|--------|--------|
| Nouvel environnement | Créer `kubernetes/overlays/<env>/kustomization.yaml` |
| Nouveau check CI | Ajouter stage dans `jenkins/ci.groovy` |
| Nouvelle étape CD | Ajouter stage dans `jenkins/cd.groovy` |
| Nouveau script | Ajouter dans `scripts/` + mettre à jour `Makefile` |