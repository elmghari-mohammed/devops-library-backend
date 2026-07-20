# CI Pipeline — `jenkins/ci.groovy`

## Explication ligne par ligne

```groovy
pipeline {
```
Déclare un pipeline Declarative Jenkins. Alternative : Scripted Pipeline (`node { ... }`), plus flexible mais moins lisible. Le Declarative impose une structure claire avec validation intégrée.

```groovy
    agent any
```
Exécute le pipeline sur **n'importe quel agent Jenkins disponible**. Alternative : `agent { label 'java' }` pour cibler un agent spécifique avec JDK/Maven préinstallé, ou `agent { docker 'maven:3.9-eclipse-temurin-21' }` pour tout exécuter dans un conteneur.

```groovy
    options { timeout(time: 60, unit: 'MINUTES') }
```
**Timeouts** : si le pipeline dépasse 60 minutes, Jenkins le tue automatiquement. Alternative : `timestamps()` pour horodater les logs, `buildDiscarder(logRotator(numToKeepStr: '10'))` pour ne garder que les 10 derniers builds, `disableConcurrentBuilds()` pour empêcher les exécutions parallèles sur le même commit.

```groovy
    environment { DOCKER_TAG = "v${BUILD_NUMBER}" }
```
**Variable d'environnement** utilisée dans tout le pipeline. `BUILD_NUMBER` est une variable Jenkins auto-incrémentée. Alternative : utiliser le SHA du commit (`GIT_COMMIT`), ou un timestamp (`BUILD_TIMESTAMP`). Le `v` + numéro est simple et lisible.

```groovy
    stages {
```
Bloc contenant toutes les étapes. Chaque `stage` est exécuté séquentiellement. Alternative : utiliser `parallel { ... }` pour exécuter des stages en parallèle.

---

### Stage 1 : Checkout

```groovy
        stage('Checkout') { steps { checkout scm } }
```
**Récupère le code source** depuis Git. `scm` est le paramètre du job Jenkins (branche, URL, credentials). Alternative : `git branch: 'main', url: 'https://...'` pour le faire manuellement.

---

### Stage 2 : SonarQube Analysis

```groovy
        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh './mvnw sonar:sonar -Dsonar.projectKey=library-backend'
                }
            }
        }
```
**Analyse statique du code** : SonarQube inspecte la qualité du code (bugs, vulnérabilités, dette technique).

- `withSonarQubeEnv('SonarQube')` : injecte les variables d'environnement configurées dans Jenkins (URL SonarQube, token).
- `./mvnw sonar:sonar` : plugin Maven SonarQube, compile + analyse.
- `-Dsonar.projectKey=library-backend` : clé du projet dans SonarQube.

Pourquoi ici ? Pour échouer tôt si la qualité est mauvaise, avant le build complet.

Alternative : ne pas lancer SonarQube dans le CI (analyse uniquement en local ou via webhook), ce qui accélère le pipeline de ~30s.

---

### Stage 3 : Quality Gate

```groovy
        stage('Quality Gate') {
            steps { timeout(time: 5, unit: 'MINUTES') { waitForQualityGate abortPipeline: true } }
        }
```
**Attend le résultat de l'analyse SonarQube** (asynchrone). Si le Quality Gate échoue (code sous les seuils), `abortPipeline: true` stoppe le pipeline.

Le `timeout` évite que le pipeline reste bloqué indéfiniment si SonarQube ne répond pas.

Alternative : `waitForQualityGate abortPipeline: false` pour ne pas bloquer mais marquer le build comme instable.

---

### Stage 4 : OWASP

```groovy
        stage('OWASP') {
            steps { sh './mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7' }
            post { always { publishHTML([...]) } }
        }
```
**Vérification des dépendances** pour les vulnérabilités connues.

- `-DfailBuildOnCVSS=7` : échoue le build si une vulnérabilité a un score CVSS >= 7 (critique/élevé).
- `publishHTML` : publie le rapport HTML dans Jenkins pour consultation.

Pourquoi ici ? Après SonarQube, avant le build complet, pour échouer tôt.

Alternative : supprimer le `failBuildOnCVSS` et juste générer le rapport (non bloquant). Ou utiliser `-DskipOWASP=true` pour les builds rapides où on veut skipper.

---

### Stage 5 : Build & Test

```groovy
        stage('Build & Test') {
            steps { sh './mvnw clean package' }
            post { always { junit 'target/surefire-reports/*.xml' } }
        }
```
**Compile + exécute les tests** Java/Spring Boot.

- `clean package` : nettoie + compile + teste + empaquette le JAR.
- `junit` : publie les rapports de test dans Jenkins (graphiques, historique).

Pourquoi `package` plutôt que `test` + `package` séparé ? Un seul appel Maven évite de compiler deux fois (plus rapide).

Alternative : `./mvnw verify` (inclut tests d'intégration), ou `./mvnw test` puis `./mvnw package -DskipTests` séparément.

---

### Stage 6 : Docker Build & Push

```groovy
        stage('Docker Build & Push') {
            steps {
                script {
                    docker.withRegistry('https://index.docker.io/v1', 'dockerhub-credentials') {
                        def img = docker.build("elmghari/library-backend:${DOCKER_TAG}", ".")
                        img.push()
                    }
                }
            }
        }
```
**Construit et publie l'image Docker** sur Docker Hub.

- `docker.withRegistry(...)`: s'authentifie via le credential Jenkins `dockerhub-credentials`.
- `docker.build(...)`: construit l'image avec le tag `v{N}`.
- `img.push()`: publie sur Docker Hub.

Le `script { ... }` est nécessaire car `docker.withRegistry` est une API Scripted Pipeline.

Alternative : exécuter `docker build` et `docker push` via `sh` directement (moins d'intégration Jenkins), ou utiliser Kaniko pour build sans Docker daemon (plus sécurisé).

---

### Post

```groovy
    post { always { cleanWs() } }
```
**Nettoie l'espace de travail** après chaque exécution, réussite ou échec. `cleanWs()` supprime les fichiers clonés et compilés, libère de l'espace disque.

Alternative : `failure { emailext(...) }` pour notifier l'équipe, `success { ... }` pour déclencher le CD.

---

## Résumé : Pourquoi cet ordre ?

```
Checkout → SonarQube → Quality Gate → OWASP → Build & Test → Docker
```

1. **Checkout** : récupère le code
2. **SonarQube** : analyse qualité (peut échouer vite)
3. **Quality Gate** : attend le verdict SonarQube
4. **OWASP** : vérifie les vulnérabilités des dépendances
5. **Build & Test** : compile + tests (le plus long)
6. **Docker** : publie seulement si tout passe

Cet ordre **fail-fast** : les vérifications légères (SonarQube, OWASP) échouent avant le build complet, économisant du temps et des ressources.

---

## Autres options (non retenues)

| Option | Pourquoi pas ? |
|--------|---------------|
| Parallel SonarQube + OWASP | Plus rapide mais plus complexe ; le CI n'a pas besoin d'être optimisé au ms près |
| Build séparé `test` + `package` | Compilation double, plus lent |
| `verify` au lieu de `package` | Tests d'intégration pas encore configurés dans le projet |
| Kaniko / Buildah | Overkill pour un projet simple ; Docker pipeline suffit |
| `latest` push | Redondant avec le tag versionné |
| Email notification | Alourdit le pipeline ; Jenkins peut notifier via plugin natif |
| SonarQube dans un conteneur | L'agent Jenkins a déjà SonarQube configuré via `withSonarQubeEnv` |
