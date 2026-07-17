# AGENTS.md — library-backend DevOps Pipeline

## Stack

- **Java 21** + **Spring Boot 4.1.0** (Spring Framework 7.x) + **Maven**
- **Target app repo:** `github.com/elmghari-mohammed/library-backend.git`
- **DockerHub image:** `elmghari/library-backend:*`
- **Pipeline:** Jenkins (Docker port 8081) → SonarQube (Docker port 9000) → DockerHub → Minikube (local K8s)

## Dev commands

```bash
./mvnw clean package          # build + tests (20 tests)
./mvnw test -Dtest=MapperTest  # single test class
./mvnw sonar:sonar             # SonarQube analysis
./mvnw org.owasp:dependency-check-maven:check  # OWASP vuln scan
docker compose -f docker/docker-compose.yml up -d  # start Jenkins + SonarQube
minikube start --cpus=4 --memory=8192
minikube tunnel                # expose LoadBalancer on localhost:8080
kustomize build kubernetes/overlays/dev | kubectl apply -f -  # deploy dev
kustomize build kubernetes/overlays/prod | kubectl apply -f - # deploy prod
```

## Architecture rules

- **Single Responsibility** — one file = one concern. Dockerfile builds. Jenkins pipelines. Kustomize deploys.
- **Open/Closed** — extend via overlays (new envs), not by modifying base. Add pipelines without changing existing.
- **Keep it simple** — no premature abstraction. Config files are YAML/groovy, not code.
- **Security First** — `.env` is gitignored, never commit secrets. Use `.env.example` as template. `imagePullSecrets` for DockerHub auth in K8s, not inline creds. Docker uses non-root user.
- **Versioning** — Docker tags follow `v<BUILD_NUMBER>` format from Jenkins. `latest` always updated.

## DevOps files (this repo)

```
library-backend/
├── AGENTS.md                          # this file
├── README.md                          # project docs
├── .env.example                       # template — never fill real secrets
├── .gitignore
├── Makefile                           # shortcut commands
├── docker/
│   ├── Dockerfile                     # multi-stage: build (JDK) → run (JRE, non-root)
│   ├── .dockerignore                  # exclude target/, .git/, .env from build context
│   └── docker-compose.yml             # local Jenkins + SonarQube containers
├── kubernetes/
│   ├── base/                          # base manifests (kustomize)
│   │   ├── kustomization.yaml
│   │   ├── deployment.yaml            # 3 replicas, health probes, resource limits
│   │   ├── service.yaml               # LoadBalancer on port 8080
│   │   └── hpa.yaml                   # auto-scale 2–5 pods at 70% CPU
│   └── overlays/                      # env-specific overlays (Open/Closed)
│       ├── dev/
│       │   └── kustomization.yaml     # 1 replica, dev profile, debug logs
│       ├── staging/
│       │   └── kustomization.yaml     # 3 replicas, staging profile, higher resources
│       └── prod/
│           └── kustomization.yaml     # 5 replicas, prod profile, higher resources
├── jenkins/
│   ├── ci.groovy                      # CI pipeline (push → scan → build → push DockerHub)
│   └── cd.groovy                      # CD pipeline (manual: choose version → kustomize deploy)
├── sonarqube/
│   └── sonar-project.properties       # SonarQube quality gate config
└── scripts/                           # helper scripts (Open/Closed - add without modifying)
    ├── deploy.sh
    ├── start-stack.sh
    └── stop-stack.sh
```

## Pipeline flow

**CI (automatic on git push):** Checkout → SonarQube → Quality Gate → OWASP → `mvn clean package` → Docker build → push `:v{N}` + `:latest` to DockerHub

**CD (manual trigger in Jenkins):** Choose env (dev/prod) + version → `kustomize build` → `kubectl apply` → `kubectl set image` → rollout verify → pod/service/health check

## Key constraints

- App profile `prod` on K8s (no GraphiQL, no SQL logs, `ddl-auto: validate`)
- Health endpoint at `/actuator/health` (Spring Boot Actuator added)
- OWASP fails build on CVSS >= 7
- SonarQube Quality Gate blocks pipeline on failure
- K8s pods: request 256Mi/250m, limit 512Mi/500m (prod: 512Mi/500m req, 1Gi/1000m lim)
- Never hardcode secrets. Use Jenkins credentials (`dockerhub-credentials`, `minikube-kubeconfig`)

## Startup order

```bash
minikube start                           # step 1
docker compose -f docker/docker-compose.yml up -d  # step 2: Jenkins + SonarQube
kustomize build kubernetes/overlays/dev | kubectl apply -f -  # step 3: deploy dev
minikube tunnel                          # step 4: expose LoadBalancer
```

## Extending (Open/Closed Principle)

| What | How |
|------|-----|
| New environment (staging) | Create `kubernetes/overlays/staging/kustomization.yaml` |
| New CI check | Add stage in `jenkins/ci.groovy` without removing existing |
| New CD step | Add stage in `jenkins/cd.groovy` |
| New helper script | Add to `scripts/` and update Makefile |