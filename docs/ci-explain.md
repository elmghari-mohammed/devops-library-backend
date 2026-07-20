# CI Pipeline — Explication & Lancement

## C'est quoi le CI ?

Le **CI (Continuous Integration)** construit le projet, vérifie la qualité, et publie l'image Docker sur Docker Hub.

### Pipeline (6 stages)

```
Checkout → SonarQube → Quality Gate → OWASP → Build & Test → Docker Push
```

| Stage | Rôle |
|-------|------|
| **Checkout** | Récupère le code depuis Git |
| **SonarQube** | Analyse qualité (bugs, vulnérabilités, dette technique) |
| **Quality Gate** | Bloque si le code ne passe pas les seuils SonarQube |
| **OWASP** | Vérifie les vulnérabilités des dépendances (fail si CVSS >= 7) |
| **Build & Test** | `mvn clean package` : compile + exécute les 20 tests JUnit |
| **Docker Push** | Build l'image et push `elmghari/library-backend:v{N}` + `latest` |

### Résultat

Push sur Docker Hub : `elmghari/library-backend:v42` + `elmghari/library-backend:latest`

---

## Méthodes pour lancer le CI

### 1. Automatique — Git push (Jenkins)

```bash
git add .
git commit -m "..."
git push
```
→ Jenkins détecte le push via webhook et exécute `ci.groovy` automatiquement.

**Prérequis :** Jenkins doit être configuré avec le webhook GitHub (ou polling SCM).

### 2. Manuel — Depuis Jenkins UI

1. Ouvrir `http://localhost:8081`
2. Aller dans le job **library-backend-ci**
3. Cliquer **"Build Now"**

### 3. Local — Avec Makefile

```bash
# Simule chaque étape de la pipeline CI en local

make ci-sonar       # SonarQube analysis (nécessite SonarQube running)
make ci-owasp       # OWASP dependency check
make ci-build       # mvn clean package
make ci-docker      # Docker build + push
make ci-local       # Tout : sonar → owasp → build → docker
```

### 4. Manuel — Commandes Maven directes

```bash
./mvnw sonar:sonar                                 # SonarQube
./mvnw org.owasp:dependency-check-maven:check      # OWASP
./mvnw clean package                                # Build + tests
docker build -t elmgharimohammed/library-backend:test .   # Docker build
docker push elmgharimohammed/library-backend:test         # Docker push
```

---

## Prérequis

- **Java 21** (`java -version`)
- **Docker** (`docker ps`)
- **SonarQube** sur `http://localhost:9000` (via `make start`)
- **DockerHub** credentials : `docker login` ou Jenkins credential `dockerhub-credentials`

## Fichiers

| Fichier | Rôle |
|---------|------|
| `jenkins/ci.groovy` | Pipeline Jenkins (automatique) |
| `Dockerfile` | Build multi-stage : JDK 21 → JRE 21 |
| `sonarqube/sonar-project.properties` | Configuration SonarQube |
| `Makefile` (section CI) | Commandes locales équivalentes |
| `.env` | Variables (DOCKERHUB_USERNAME, etc.) |
