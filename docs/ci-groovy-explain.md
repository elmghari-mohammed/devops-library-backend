# Explication ligne par ligne — `jenkins/ci.groovy`

## Structure générale

Un pipeline Jenkins Declarative a cette forme :

```
pipeline {        ← Déclare le pipeline
  agent ...       ← Où s'exécute-t-il ?
  options ...     ← Options globales
  environment ... ← Variables d'environnement
  stages {        ← Les étapes
    stage('X') { steps { ... } }
    stage('Y') { steps { ... } }
  }
  post { ... }    ← Actions après le pipeline
}
```

Les stages s'exécutent **dans l'ordre**. Si un stage échoue, les suivants sont sautés.

---

## Ligne 1 — `pipeline {`

Déclare le début d'un pipeline **Declarative**.

Il existe deux types de pipeline Jenkins :
- **Declarative** (`pipeline { ... }`) : structure imposée, plus lisible, validation intégrée
- **Scripted** (`node { ... }`) : tout est code Groovy, flexible mais complexe

Ici on utilise **Declarative**.

---

## Ligne 2 — `agent any`

**Définit où le pipeline s'exécute.**

`any` = n'importe quel agent Jenkins disponible (un agent = une machine avec Java + outils installés).

Autres valeurs possibles :
- `agent { label 'java' }` : agent avec le label "java"
- `agent { docker 'maven:3.9' }` : dans un conteneur Docker
- `agent none` : chaque stage définit son propre agent

**Comment ça passe ?** → Jenkins cherche un agent libre, l'alloue, et toutes les commandes suivantes s'exécutent sur cet agent.

---

## Ligne 3 — `options { timeout(time: 60, unit: 'MINUTES') }`

**Si le pipeline dépasse 60 minutes, Jenkins le tue automatiquement.**

C'est une sécurité. Sans ça, un build bloqué resterait indéfiniment.

---

## Lignes 4-7 — `environment { ... }`

Déclare des **variables d'environnement** accessibles dans tout le pipeline.

```groovy
DOCKER_TAG = "v${BUILD_NUMBER}"        // v42, v43... auto-incrémenté par Jenkins
DOCKERHUB_USERNAME = 'elmgharimohammed' // utilisateur DockerHub
```

**Comment ça passe ?** → Ces variables deviennent des variables d'environnement shell. Dans un `sh '...'`, on peut les utiliser directement :
- Dans les `sh` avec double quotes : `${DOCKER_TAG}` est remplacé par Groovy
- Dans les blocs `docker.build(...)` : `${DOCKER_TAG}` est évalué comme GString

---

## Lignes 8-39 — `stages { ... }`

Bloc contenant toutes les étapes. **Chaque stage s'exécute séquentiellement.** Si un stage échoue (exit code != 0), les suivants sont sautés.

---

## Ligne 9 — `stage('Checkout') { steps { checkout scm } }`

Récupère le code source depuis GitHub.

`scm` = la configuration Git du job Jenkins (URL, branche, credentials). C'est Jenkins qui injecte cette variable automatiquement.

**Comment ça passe ?** → Jenkins clone le dépôt dans le workspace, puis passe au stage suivant.

---

## Lignes 10-16 — `stage('SonarQube')`

```groovy
stage('SonarQube') {
    steps {
        withSonarQubeEnv('SonarQube') {
            sh './mvnw sonar:sonar'
        }
    }
}
```

**Analyse statique du code** avec SonarQube.

- `withSonarQubeEnv('SonarQube')` : injecte les variables d'environnement configurées dans Jenkins pour le serveur SonarQube nommé 'SonarQube' (URL, token, etc.)
- `sh './mvnw sonar:sonar'` : exécute le plugin Maven SonarQube

**Comment ça passe ?** 
1. `withSonarQubeEnv` définit des variables d'env (SONAR_HOST_URL, SONAR_TOKEN)
2. `sh` exécute la commande shell. Maven lit le `pom.xml` et `sonar-project.properties`
3. La commande `sonar:sonar` compile le code + envoie l'analyse à SonarQube
4. L'analyse est **asynchrone** : SonarQube la traite en arrière-plan
5. Si la commande échoue (exit != 0), le pipeline s'arrête

---

## Lignes 17-19 — `stage('Quality Gate')`

```groovy
stage('Quality Gate') {
    steps { timeout(time: 5, unit: 'MINUTES') {
        waitForQualityGate abortPipeline: true
    } }
}
```

**Attend le verdict de SonarQube.**

- `waitForQualityGate` : interroge SonarQube jusqu'à ce que l'analyse soit terminée
- `abortPipeline: true` : si le Quality Gate échoue (code sous les seuils), le pipeline est stoppé
- `timeout(5 minutes)` : si SonarQube ne répond pas dans 5 min, le pipeline échoue

**Comment ça passe ?**
1. Jenkins interroge SonarQube en boucle
2. Dès que le résultat est disponible :
   - Si **PASSED** → continue au stage suivant
   - Si **FAILED** → `abortPipeline: true` stoppe tout (le pipeline est marqué comme échec)
   - Si **ERROR** (timeout, SonarQube down) → le `timeout` de 5 min expire → fail

---

## Lignes 20-23 — `stage('OWASP')`

```groovy
stage('OWASP') {
    steps { sh './mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7' }
    post { always { publishHTML([...]) } }
}
```

**Vérifie les dépendances pour les vulnérabilités connues.**

- `-DfailBuildOnCVSS=7` : si une dépendance a une vulnérabilité de score >= 7 (critique), Maven échoue
- `publishHTML` : publie le rapport HTML dans Jenkins (accessible depuis l'interface Jenkins)

**Comment ça passe ?**
1. Le plugin OWASP télécharge la base NVD (National Vulnerability Database)
2. Compare toutes les dépendances Maven avec cette base
3. Si une CVE a un score >= 7 → **le build échoue**, le pipeline s'arrête
4. `post { always }` : même en cas d'échec, le rapport HTML est publié

---

## Lignes 24-27 — `stage('Build & Test')`

```groovy
stage('Build & Test') {
    steps { sh './mvnw clean package' }
    post { always { junit 'target/surefire-reports/*.xml' } }
}
```

**Compile + exécute les tests.**

- `clean package` : nettoie (`clean`), compile, exécute les tests (`test`), et empaquette le JAR (`package`)
- `junit` : publie les résultats des tests dans Jenkins (graphiques, historique, tendances)

**Comment ça passe ?**
1. `mvn clean package` compile tout
2. Les tests JUnit s'exécutent automatiquement
3. Si **un test échoue** → Maven échoue (exit != 0) → le pipeline s'arrête
4. `junit` lit les fichiers XML de `target/surefire-reports/` et les intègre à Jenkins
5. `post { always }` : même en cas d'échec des tests, les rapports sont publiés

---

## Lignes 28-38 — `stage('Docker Build & Push')`

```groovy
stage('Docker Build & Push') {
    steps {
        script {
            docker.withRegistry('https://index.docker.io/v1', 'dockerhub-credentials') {
                def img = docker.build("${DOCKERHUB_USERNAME}/library-backend:${DOCKER_TAG}", ".")
                img.push()
                img.push("latest")
            }
        }
    }
}
```

**Construit et publie l'image Docker.**

- `script { ... }` : nécessaire car `docker.withRegistry` est une API Scripted Pipeline, pas Declarative
- `docker.withRegistry(URL, credentialsId)` : s'authentifie sur Docker Hub avec les credentials Jenkins 'dockerhub-credentials'
- `docker.build(tag, context)` : construit l'image Docker à partir du Dockerfile (contexte = `.` = répertoire racine)
- `img.push()` : push `v{N}`
- `img.push("latest")` : push `latest`

**Comment ça passe ?**
1. Jenkins récupère le credential 'dockerhub-credentials' (username + password/token)
2. `docker.build` exécute `docker build -t elmgharimohammed/library-backend:v42 .`
3. `img.push()` exécute `docker push elmgharimohammed/library-backend:v42`
4. `img.push("latest")` exécute `docker push elmgharimohammed/library-backend:latest`
5. Si Docker échoue (mauvais credentials, réseau, etc.) → le pipeline s'arrête

---

## Ligne 40 — `post { always { cleanWs() } }`

**Exécuté après tous les stages, succès ou échec.**

- `cleanWs()` : nettoie tout le workspace (supprime les fichiers clonés, les JARs, les rapports)
- `always` : s'exécute toujours

**Comment ça passe ?**
1. Les stages sont terminés (succès ou échec)
2. Jenkins exécute `cleanWs()` → libère de l'espace disque
3. Le pipeline est terminé

---

## Résumé du flux

```
1. Checkout    → git clone
     ↓
2. SonarQube  → qualité du code
     ↓
3. Quality Gate → verdict SonarQube
     ↓
4. OWASP      → vulnérabilités dépendances
     ↓
5. Build & Test → compilation + 20 tests
     ↓
6. Docker Push → image v42 + latest sur Docker Hub
     ↓
7. cleanWs()  → nettoyage
```

**Règle :** si une étape échoue (exit code != 0), les suivantes ne s'exécutent pas (sauf `post`).

---

## Comment une commande passe-t-elle ?

```
Jenkins Declarative Pipeline
         │
         ├── environment { DOCKER_TAG = "v${BUILD_NUMBER}" }
         │         → Variable d'env Jenkins/Groovy
         │
         ├── sh './mvnw clean package'
         │         → Groovy exécute la string dans un shell Bash
         │         → Le shell exécute ./mvnw (wrapper Maven)
         │         → Maven lit pom.xml et sonar-project.properties
         │         → Si exit == 0 : continue ; sinon : fail
         │
         ├── docker.withRegistry(...) { docker.build(...) }
         │         → API Jenkins Docker Pipeline
         │         → Jenkins appelle docker build avec les credentials injectés
         │
         └── waitForQualityGate abortPipeline: true
                   → API Jenkins SonarQube
                   → Interroge SonarQube en boucle jusqu'au verdict
```

Chaque instruction est une **API Jenkins Pipeline** qui se traduit en commandes système ou en appels API, et transmet son résultat (succès/échec) au stage suivant.
