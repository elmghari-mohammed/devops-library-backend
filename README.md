# library-backend — DevOps Pipeline

CI/CD pour app Spring Boot (Java 21) avec Jenkins, SonarQube, Docker et Kubernetes Kustomize.

## Prérequis

- Java 21+, Docker, Minikube, Kustomize

## Démarrer

```bash
cp .env.example .env        # éditer avec vos tokens (DockerHub, NVD)
make start                  # Lancéé Jenkins (8081) + SonarQube (9000)
```

| Service | URL | Identifiants |
|---------|-----|--------------|
| **Jenkins** | http://localhost:8081 | admin / `docker logs docker-jenkins-1` |
| **SonarQube** | http://localhost:9000 | admin / admin |

## Pipeline CI

| Commande | Action |
|----------|--------|
| `make ci-sonar` | Analyse qualité de code via SonarQube |
| `make ci-owasp` | Scan vulnérabilités des dépendances |
| `make ci-build` | Compilation + 26 tests |
| `make ci-docker` | Build image + push sur DockerHub |
| `make ci-local` | Pipeline complet dans l'ordre ci-dessus |

## Déploiement Kubernetes

```bash
make minikube-start          # Cluster local
make deploy-dev              # Déploie sur dev (1 replica)
make deploy-prod             # Déploie sur prod (3 replicas)
make k8s-status              # Voir pods/services
make minikube-tunnel         # Expose LoadBalancer sur localhost:8080
```

## Structure du projet

```
├── Dockerfile
├── Makefile
├── sonarqube/           # Config SonarQube
├── kubernetes/base/     # Manifests K8s de base
├── kubernetes/overlays/ # Configs dev/prod
├── jenkins/
│   ├── ci.groovy        # Pipeline CI (automatique sur push)
│   └── cd.groovy        # Pipeline CD (déclenché manuellement)
├── docker/              # Docker Compose Jenkins + SonarQube
├── scripts/             # Scripts shell
└── docs/                # Documentation détaillée
```

## Commandes essentielles

```bash
make help              # Liste complète
make sonar             # Analyse SonarQube
make build             # Build + tests
make test              # Tests uniquement
make docker-build      # Build image
make docker-push       # Push sur DockerHub
make start/stop        # Démarrer/arrêter Jenkins + SonarQube
```



