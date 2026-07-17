# DevOps Pipeline Design — library-backend

**Date:** 2026-07-16
**Project:** [library-backend](https://github.com/elmghari-mohammed/library-backend.git) — Spring Boot 4.1.0 / Java 21 / GraphQL

## 1. Architecture Globale

```
                    ┌─────────────────────────────┐
                    │    GitHub (library-backend)  │
                    └─────────────┬───────────────┘
                                  │ push (automatic)
                                  ▼
                    ┌─────────────────────────────┐
                    │     Jenkins (Docker)         │
                    │                              │
                    │  ┌───────────────────────┐   │
                    │  │   Pipeline 1 : CI      │   │
                    │  │  ────────────────      │   │
                    │  │ 1. Checkout            │   │
                    │  │ 2. SonarQube Scan      │   │
                    │  │ 3. Quality Gate        │   │
                    │  │ 4. OWASP Dep Check     │   │
                    │  │ 5. Maven Build + Test  │   │
                    │  │ 6. Docker Build        │   │
                    │  │ 7. Push DockerHub      │   │
                    │  └──────────┬────────────┘   │
                    │             │ tag: v1..N      │
                    │             ▼                  │
                    │  ┌───────────────────────┐   │
                    │  │   Pipeline 2 : CD      │   │
                    │  │  (déclenchée manuel)   │   │
                    │  │ 1. Choisir version     │   │
                    │  │ 2. kubectl set image   │   │
                    │  │ 3. Rollout status      │   │
                    │  │ 4. Vérification pods   │   │
                    │  └───────────────────────┘   │
                    └─────────────────────────────┘
                                  │
                    ┌──────────────┴──────────────┐
                    │     Minikube (local)         │
                    │  ┌────────────────────────┐ │
                    │  │ 3x Pods (réplicas)      │ │
                    │  │ Service LoadBalancer    │ │
                    │  │ HPA (2-5 pods)          │ │
                    │  │ → http://localhost:8080 │ │
                    │  └────────────────────────┘ │
                    └─────────────────────────────┘
```

### Outils DevOps
| Outil | Rôle | Exécution |
|-------|------|-----------|
| GitHub | Source control | Remote |
| Jenkins | CI/CD orchestrator | Docker local (port 8081) |
| SonarQube | Code quality | Docker local (port 9000) |
| OWASP DC | Dependency vulnerabilities | Dans Jenkins (Maven plugin) |
| DockerHub | Image registry | Remote |
| Minikube | Kubernetes local | Binaire local |
| Docker | Conteneurisation | Docker Desktop |

## 2. Fichiers du Projet

```
library-backend/
├── Dockerfile                  # Build image multi-stage
├── .dockerignore               # Fichiers exclus du build
├── .env                        # Secrets locaux (ignoré par git)
├── .env.example                # Template des variables
├── sonar-project.properties    # Config SonarQube
├── Jenkinsfile                 # Pipeline CI (GitHub push → DockerHub)
├── docker-compose.yml          # Jenkins + SonarQube locaux
└── k8s/
    ├── deployment.yaml         # Déploiement K8s
    ├── service.yaml            # Service LoadBalancer
    ├── hpa.yaml                # Auto-scaling
    └── Jenkinsfile             # Pipeline CD (déploiement manuel)
```

## 3. Pipeline CI (Jenkinsfile — automatique sur push)

```groovy
pipeline {
    agent any
    environment {
        DOCKER_TAG = "v${BUILD_NUMBER}"
    }
    stages {
        stage('Checkout') {
            steps { checkout scm }
        }
        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh './mvnw sonar:sonar'
                }
            }
        }
        stage('Quality Gate') {
            steps {
                timeout(5) { waitForQualityGate abortPipeline: true }
            }
        }
        stage('OWASP Dependency Check') {
            steps {
                sh './mvnw org.owasp:dependency-check-maven:check'
            }
        }
        stage('Build & Test') {
            steps {
                sh './mvnw clean package'
            }
        }
        stage('Docker Build & Push') {
            steps {
                script {
                    docker.withRegistry('https://index.docker.io/v1', 'dockerhub-credentials') {
                        def app = docker.build("elmghari/library-backend:${DOCKER_TAG}", ".")
                        app.push()
                        app.push("latest")
                    }
                }
            }
        }
    }
}
```

## 4. Pipeline CD (Jenkinsfile K8s — manuelle)

```groovy
pipeline {
    agent any
    parameters {
        string(name: 'DOCKER_TAG', defaultValue: 'latest',
               description: 'Version à déployer (ex: v5)')
    }
    environment {
        KUBECONFIG = credentials('minikube-kubeconfig')
    }
    stages {
        stage('Checkout') {
            steps { checkout scm }
        }
        stage('Déploiement K8s') {
            steps {
                script {
                    sh """
                        kubectl set image deployment/library-backend \
                            library-backend=elmghari/library-backend:${DOCKER_TAG} \
                            --record
                    """
                }
            }
        }
        stage('Vérification') {
            steps {
                script {
                    sh 'kubectl rollout status deployment/library-backend'
                    sh 'kubectl get pods'
                    sh 'kubectl get svc'
                }
            }
        }
    }
}
```

## 5. Docker

### Dockerfile (multi-stage)
```dockerfile
# Stage 1 : Build
FROM eclipse-temurin:21-jdk-alpine AS builder
WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn .mvn
RUN ./mvnw dependency:go-offline
COPY src src
RUN ./mvnw clean package -DskipTests

# Stage 2 : Run (sécurisé)
FROM eclipse-temurin:21-jre-alpine
RUN addgroup -S app && adduser -S app -G app
USER app
WORKDIR /app
COPY --from=builder /app/target/*.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

### .dockerignore
```
target/
.git/
.gitignore
README.md
docs/
.env
.mvn/
mvnw
mvnw.cmd
```

### .env.example
```env
DOCKERHUB_USERNAME=elmghari
DOCKERHUB_PASSWORD=xxx
SONAR_HOST_URL=http://sonarqube:9000
SONAR_TOKEN=xxx
```

## 6. SonarQube

### sonar-project.properties
```properties
sonar.projectKey=library-backend
sonar.projectName=Library Backend
sonar.host.url=http://sonarqube:9000
sonar.java.binaries=target/classes
sonar.coverage.jacoco.xmlReportPaths=target/site/jacoco/jacoco.xml
sonar.java.source=21
sonar.language=java
sonar.sources=src/main/java
sonar.tests=src/test/java
```

## 7. Kubernetes (Minikube)

### k8s/deployment.yaml
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: library-backend
  labels:
    app: library-backend
spec:
  replicas: 3
  selector:
    matchLabels:
      app: library-backend
  template:
    metadata:
      labels:
        app: library-backend
    spec:
      imagePullSecrets:
      - name: regcred
      containers:
      - name: library-backend
        image: elmghari/library-backend:latest
        imagePullPolicy: Always
        ports:
        - containerPort: 8080
        env:
        - name: SPRING_PROFILES_ACTIVE
          value: "prod"
        - name: SERVER_PORT
          value: "8080"
        resources:
          requests:
            memory: "256Mi"
            cpu: "250m"
          limits:
            memory: "512Mi"
            cpu: "500m"
        readinessProbe:
          httpGet:
            path: /actuator/health
            port: 8080
          initialDelaySeconds: 30
          periodSeconds: 10
        livenessProbe:
          httpGet:
            path: /actuator/health
            port: 8080
          initialDelaySeconds: 60
          periodSeconds: 20
```

### k8s/service.yaml
```yaml
apiVersion: v1
kind: Service
metadata:
  name: library-backend-service
spec:
  type: LoadBalancer
  selector:
    app: library-backend
  ports:
  - protocol: TCP
    port: 8080
    targetPort: 8080
```

### k8s/hpa.yaml
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: library-backend-hpa
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: library-backend
  minReplicas: 2
  maxReplicas: 5
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        type: Utilization
        averageUtilization: 70
```

## 8. docker-compose.yml (Outils DevOps locaux)

```yaml
version: '3.8'
services:
  sonarqube:
    image: sonarqube:community
    ports:
      - "9000:9000"
    volumes:
      - sonarqube_data:/opt/sonarqube/data
    environment:
      - SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true

  jenkins:
    image: jenkins/jenkins:lts
    ports:
      - "8081:8080"
      - "50000:50000"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - jenkins_home:/var/jenkins_home
    depends_on:
      - sonarqube

volumes:
  sonarqube_data:
  jenkins_home:
```

## 9. Démarrage

```bash
# 1. Démarrer Minikube
minikube start --cpus=4 --memory=8192

# 2. Lancer Jenkins + SonarQube
docker compose up -d

# 3. Configurer kubectl pour Minikube
minikube update-context

# 4. Déployer l'application sur K8s
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/hpa.yaml

# 5. Exposer le LoadBalancer (terminal dédié)
minikube tunnel

# 6. Accès :
#    API : http://localhost:8080/biblio
#    Jenkins : http://localhost:8081
#    SonarQube : http://localhost:9000
```
