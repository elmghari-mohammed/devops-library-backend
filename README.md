# DevOps Pipeline — library-backend

Pipeline CI/CD complet pour l'application Spring Boot **library-backend**.

## Outils

| Outil | Rôle |
|-------|------|
| **GitHub Actions** | CI/CD + vérifications sécurité |
| **Jenkins** | Pipeline CI/CD alternatif |
| **Docker** | Conteneurisation |
| **Kubernetes** | Orchestration (Minikube) |
| **SonarQube** | Qualité de code |
| **OWASP** | Scan dépendances |

## Sécurité

- ✅ OWASP Dependency Check (CVEs)
- ✅ Secret scanning (GitHub)
- ✅ CodeQL analysis (vulnérabilités code)
- ✅ Docker security scan
- ✅ Fichiers `.env` exclus du commit

## Démarrage rapide

```bash
# 1. Copier les variables d'environnement
cp .env.example .env

# 2. Éditer .env avec vos vraies valeurs
nano .env

# 3. Lancer Jenkins + SonarQube
docker compose up -d

# 4. Démarrer Minikube
minikube start --cpus=4 --memory=8192

# 5. Déployer sur K8s
kubectl apply -f k8s/
```

## Structure du projet

```
├── .github/workflows/    # GitHub Actions
├── k8s/                  # Manifests Kubernetes
├── Dockerfile            # Image Docker
├── Jenkinsfile           # Pipeline Jenkins
├── docker-compose.yml    # Outils DevOps locaux
└── sonar-project.properties
```

## GitHub Actions

Le pipeline automatique exécute :
1. **OWASP** — scan dépendances
2. **Secret Scanning** — détection secrets
3. **CodeQL** — analyse vulnérabilités
4. **Docker Scan** — scan image

Voir `.github/workflows/security.yml` pour les détails.
