# library-backend DevOps Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add complete DevOps pipeline to the library-backend project: Docker, SonarQube, OWASP, Jenkins CI/CD, Kubernetes/Minikube with load balancing.

**Architecture:** Single Spring Boot app built via Maven, containerized with multi-stage Docker, scanned by SonarQube + OWASP in CI pipeline (Jenkins), pushed to DockerHub with version tags, deployed to Minikube (3 pods, LoadBalancer, HPA auto-scaling).

**Tech Stack:** Java 21, Spring Boot 4.1.0, Docker, Jenkins, SonarQube, OWASP DC, Minikube, YAML

## Global Constraints

- Java 21, Spring Boot 4.1.0
- Maven wrapper (`./mvnw`) for builds
- Images pushed to `elmghari/library-backend:*` on DockerHub
- Docker tag format: `v<BUILD_NUMBER>` via Jenkins
- K8s deployment: 3 replicas, LoadBalancer, HPA 2-5 at 70% CPU
- All configs via `.env` (ignored by git), template in `.env.example`
- No cloud services — everything local (Docker Desktop + Minikube)
- SonarQube runs in Docker container on port 9000
- Jenkins runs in Docker container on port 8081

---

### Task 1: Add Dependencies (Actuator + OWASP) + Update prod Profile

**Files:**
- Modify: `pom.xml:32-100`
- Modify: `src/main/resources/application-prod.yaml`
- Modify: `src/main/resources/application.yaml`

**Interfaces:**
- Consumes: existing Spring Boot 4.1.0 pom.xml
- Produces: pom.xml with actuator + OWASP, application-prod.yaml with actuator endpoint config

- [ ] **Step 1: Add spring-boot-starter-actuator dependency to pom.xml**

Insert after the `spring-boot-starter-webmvc` dependency:

```xml
<dependency>
    <groupId>org.springframework.boot</groupId>
    <artifactId>spring-boot-starter-actuator</artifactId>
</dependency>
```

- [ ] **Step 2: Add owasp dependency-check-maven plugin to pom.xml**

Add inside `<build><plugins>` block after the spring-boot-maven-plugin:

```xml
<plugin>
    <groupId>org.owasp</groupId>
    <artifactId>dependency-check-maven</artifactId>
    <version>10.0.4</version>
    <configuration>
        <failBuildOnCVSS>7</failBuildOnCVSS>
        <formats>
            <format>HTML</format>
            <format>JSON</format>
        </formats>
    </configuration>
    <executions>
        <execution>
            <goals>
                <goal>check</goal>
            </goals>
        </execution>
    </executions>
</plugin>
```

- [ ] **Step 3: Add JaCoCo plugin to pom.xml** (for SonarQube coverage)

Add after the owasp plugin:

```xml
<plugin>
    <groupId>org.jacoco</groupId>
    <artifactId>jacoco-maven-plugin</artifactId>
    <version>0.8.12</version>
    <executions>
        <execution>
            <goals>
                <goal>prepare-agent</goal>
            </goals>
        </execution>
        <execution>
            <id>report</id>
            <phase>prepare-package</phase>
            <goals>
                <goal>report</goal>
            </goals>
        </execution>
    </executions>
</plugin>
```

- [ ] **Step 4: Update application-prod.yaml** — expose actuator health endpoint

```yaml
spring:
  jpa:
    show-sql: false
    hibernate:
      ddl-auto: validate
  graphql:
    graphiql:
      enabled: false

management:
  endpoints:
    web:
      exposure:
        include: health
  endpoint:
    health:
      show-details: never
```

- [ ] **Step 5: Update application.yaml** — add actuator port

Add at the end:

```yaml
management:
  server:
    port: 8080
  endpoints:
    web:
      base-path: /actuator
```

- [ ] **Step 6: Run tests to verify build still works**

```bash
cd /tmp/library-backend && ./mvnw clean test -q
```



### Task 2: Create Dockerfile + .dockerignore + .env.example

**Files:**
- Create: `Dockerfile`
- Create: `.dockerignore`
- Create: `.env.example`
- Modify: `pom.xml` (add finalName)

**Interfaces:**
- Produces: Docker image `elmghari/library-backend:*`

- [ ] **Step 1: Set Maven finalName in pom.xml** for reliable artifact name

Add inside `<build>` block:

```xml
<finalName>app</finalName>
```

- [ ] **Step 2: Create Dockerfile**

```dockerfile
FROM eclipse-temurin:21-jdk-alpine AS builder
WORKDIR /app
COPY pom.xml mvnw ./
COPY .mvn .mvn
RUN ./mvnw dependency:go-offline
COPY src src
RUN ./mvnw clean package -DskipTests

FROM eclipse-temurin:21-jre-alpine
RUN addgroup -S app && adduser -S app -G app
USER app
WORKDIR /app
COPY --from=builder /app/target/app.jar app.jar
EXPOSE 8080
ENTRYPOINT ["java", "-jar", "app.jar"]
```

- [ ] **Step 3: Create .dockerignore**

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

- [ ] **Step 4: Create .env.example**

```env
DOCKERHUB_USERNAME=elmghari
DOCKERHUB_PASSWORD=
SONAR_HOST_URL=http://sonarqube:9000
SONAR_TOKEN=
DOCKER_TAG=latest
```

- [ ] **Step 5: Verify Docker build works**

```bash
cd /tmp/library-backend && docker build -t library-backend:test .
```

Expected: Build succeeds, image created.

```bash
docker run --rm -p 8080:8080 -e SPRING_PROFILES_ACTIVE=dev library-backend:test
```

Expected: App starts on port 8080. Test with:
```bash
curl -s -X POST http://localhost:8080/biblio -H "Content-Type: application/json" -d '{"query":"{ allBooks { id title } }"}' | grep -q "data"
```
Then stop the container.



### Task 3: Create SonarQube Configuration

**Files:**
- Create: `sonar-project.properties`

**Interfaces:**
- Consumes: JaCoCo report from Task 1
- Produces: SonarQube analysis config

- [ ] **Step 1: Create sonar-project.properties**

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
sonar.junit.reportPaths=target/surefire-reports
```

- [ ] **Step 2: Verify SonarQube scan command**

```bash
cd /tmp/library-backend && ./mvnw clean package sonar:sonar -DskipTests
```

(Will fail if SonarQube not running — expected at this stage)



### Task 4: Create docker-compose.yml for DevOps Tools

**Files:**
- Create: `docker-compose.yml`

**Interfaces:**
- Produces: Local Jenkins (port 8081) + SonarQube (port 9000)

- [ ] **Step 1: Create docker-compose.yml**

```yaml
version: '3.8'
services:
  sonarqube:
    image: sonarqube:community
    container_name: sonarqube
    ports:
      - "9000:9000"
    volumes:
      - sonarqube_data:/opt/sonarqube/data
    environment:
      - SONAR_ES_BOOTSTRAP_CHECKS_DISABLE=true
    networks:
      - devops-net

  jenkins:
    image: jenkins/jenkins:lts
    container_name: jenkins
    ports:
      - "8081:8080"
      - "50000:50000"
    volumes:
      - /var/run/docker.sock:/var/run/docker.sock
      - jenkins_home:/var/jenkins_home
    depends_on:
      - sonarqube
    networks:
      - devops-net

networks:
  devops-net:
    driver: bridge

volumes:
  sonarqube_data:
  jenkins_home:
```

- [ ] **Step 2: Test docker-compose**

```bash
cd /tmp/library-backend && docker compose up -d
docker compose ps
```

Expected: Both containers running.

```bash
curl -s -o /dev/null -w "%{http_code}" http://localhost:9000
curl -s -o /dev/null -w "%{http_code}" http://localhost:8081
```

Expected: 200 for both (SonarQube may need 30s to start first time).



### Task 5: Create Kubernetes Manifests

**Files:**
- Create: `k8s/deployment.yaml`
- Create: `k8s/service.yaml`
- Create: `k8s/hpa.yaml`

**Interfaces:**
- Consumes: Docker image `elmghari/library-backend:*`
- Produces: K8s Deployment, Service (LoadBalancer), HPA (2-5 pods)

- [ ] **Step 1: Create k8s/deployment.yaml**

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

- [ ] **Step 2: Create k8s/service.yaml**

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

- [ ] **Step 3: Create k8s/hpa.yaml**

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

- [ ] **Step 4: Verify YAML syntax**

```bash
cd /tmp/library-backend && kubectl apply --dry-run=client -f k8s/deployment.yaml
kubectl apply --dry-run=client -f k8s/service.yaml
kubectl apply --dry-run=client -f k8s/hpa.yaml
```

Expected: All return "created (dry run)".



### Task 6: Create Jenkins Pipeline CI

**Files:**
- Create: `Jenkinsfile` (root — CI pipeline)

**Interfaces:**
- Consumes: GitHub push event
- Produces: Docker image pushed to DockerHub with tag `v$BUILD_NUMBER`

- [ ] **Step 1: Create Jenkinsfile (CI)**

```groovy
pipeline {
    agent any
    environment {
        DOCKER_TAG = "v${BUILD_NUMBER}"
        DOCKER_IMAGE = "elmghari/library-backend"
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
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
                timeout(5) {
                    waitForQualityGate abortPipeline: true
                }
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
                        def app = docker.build("${DOCKER_IMAGE}:${DOCKER_TAG}", ".")
                        app.push()
                        app.push("latest")
                    }
                }
            }
        }
    }
    post {
        failure {
            echo "CI Pipeline failed for build ${BUILD_NUMBER}"
        }
        success {
            echo "CI Pipeline succeeded. Image: ${DOCKER_IMAGE}:${DOCKER_TAG}"
        }
    }
}
```

- [ ] **Step 2: Validate Jenkinsfile syntax**

```bash
cd /tmp/library-backend && java -jar jenkins-cli.jar declarative-lint < Jenkinsfile
```

(Requires Jenkins running — skip if unavailable, syntax is standard Declarative Pipeline)



### Task 7: Create Jenkins Pipeline CD (K8s Deployment)

**Files:**
- Create: `k8s/Jenkinsfile` (CD pipeline)

**Interfaces:**
- Consumes: Docker image tag from user input
- Produces: Updated K8s deployment on Minikube

- [ ] **Step 1: Create k8s/Jenkinsfile**

```groovy
pipeline {
    agent any
    parameters {
        string(
            name: 'DOCKER_TAG',
            defaultValue: 'latest',
            description: 'Version DockerHub à déployer (ex: v5). Laisse "latest" pour la dernière.'
        )
        string(
            name: 'REPLICAS',
            defaultValue: '3',
            description: 'Nombre de pods (défaut: 3)'
        )
    }
    environment {
        DOCKER_IMAGE = "elmghari/library-backend"
        DOCKER_REGISTRY = "https://index.docker.io/v1"
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        stage('Update Deployment Image') {
            steps {
                script {
                    sh """
                        kubectl set image deployment/library-backend \
                            library-backend=${DOCKER_IMAGE}:${DOCKER_TAG} \
                            --record
                    """
                }
            }
        }
        stage('Scale Replicas') {
            steps {
                script {
                    sh "kubectl scale deployment/library-backend --replicas=${REPLICAS}"
                }
            }
        }
        stage('Verify Rollout') {
            steps {
                script {
                    sh 'kubectl rollout status deployment/library-backend'
                }
            }
        }
        stage('Check Pods & Service') {
            steps {
                script {
                    sh 'kubectl get pods -o wide'
                    sh 'kubectl get svc'
                    sh 'kubectl get hpa'
                }
            }
        }
    }
    post {
        success {
            echo "Déploiement réussi ! ${DOCKER_IMAGE}:${DOCKER_TAG} avec ${REPLICAS} réplicas"
            echo "API disponible sur: http://localhost:8080/biblio"
        }
    }
}
```

- [ ] **Step 2: Validate syntax** (same as Task 6 step 2)



### Task 8: Update .gitignore

**Files:**
- Modify: `.gitignore`

- [ ] **Step 1: Update .gitignore**

```
HELP.md
target/
.mvn/wrapper/maven-wrapper.jar
!**/src/main/**/target/
!**/src/test/**/target/

### STS ###
.apt_generated
.classpath
.factorypath
.project
.settings
.springBeans
.sts4-cache

### IntelliJ IDEA ###
.idea
*.iws
*.iml
*.ipr

### NetBeans ###
/nbproject/private/
/nbbuild/
/dist/
/nbdist/
/.nb-gradle/
build/
!**/src/main/**/build/
!**/src/test/**/build/

### VS Code ###
.vscode/

### docs ###
docs/

### env ###
.env

### Docker ###
sonarqube/
```

- [ ] **Step 2: Verify git status**

```bash
cd /tmp/library-backend && git status
```



### Task 9: Final Integration Test

**Files:**
- All files from Tasks 1-8

- [ ] **Step 1: Full Maven build + test**

```bash
cd /tmp/library-backend && ./mvnw clean package
```

Expected: BUILD SUCCESS, all tests pass.

- [ ] **Step 2: Docker build test**

```bash
docker build -t elmghari/library-backend:test-final .
```

Expected: Build succeeds.

- [ ] **Step 3: Verify all new files exist**

```bash
ls -la Dockerfile .dockerignore .env.example docker-compose.yml sonar-project.properties Jenkinsfile k8s/
```

Expected: All files present.
