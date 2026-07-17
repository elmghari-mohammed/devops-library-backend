# Monitoring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add monitoring stack (Prometheus + Grafana) to Docker Compose for local DevOps tools, outside K8s.

**Architecture:** Monitoring runs as Docker Compose services alongside Jenkins and SonarQube. Prometheus scrapes Spring Boot Actuator `/actuator/prometheus` endpoint. Grafana visualizes metrics with pre-configured dashboards.

**Tech Stack:** Prometheus, Grafana, Spring Boot Actuator (micrometer-registry-prometheus)

## Global Constraints

- **Single Responsibility** — one file = one concern. Docker Compose for services. Config files for each tool.
- **Open/Closed** — extend via new files, not by modifying existing docker-compose.yml.
- **Keep it simple** — YAML configs, no premature abstraction.
- **Security First** — `.env` for secrets, never commit. Docker non-root user where possible.
- **Docker Compose** — monitoring is OUTSIDE K8s, runs locally with Jenkins + SonarQube.

---

### Task 1: Create monitoring Docker Compose file

**Files:**
- Create: `docker/docker-compose.monitoring.yml`

**Interfaces:**
- Consumes: Spring Boot app running on K8s (Minikube) with `/actuator/prometheus` endpoint
- Produces: Prometheus + Grafana containers accessible on localhost

- [ ] **Step 1: Create docker-compose.monitoring.yml**

```yaml
version: '3.8'

services:
  prometheus:
    image: prom/prometheus:latest
    container_name: prometheus
    ports:
      - "9090:9090"
    volumes:
      - ./prometheus/prometheus.yml:/etc/prometheus/prometheus.yml:ro
      - prometheus_data:/prometheus
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.path=/prometheus'
      - '--storage.tsdb.retention.time=15d'
    networks:
      - monitoring

  grafana:
    image: grafana/grafana:latest
    container_name: grafana
    ports:
      - "3000:3000"
    environment:
      - GF_SECURITY_ADMIN_USER=${GRAFANA_ADMIN_USER:-admin}
      - GF_SECURITY_ADMIN_PASSWORD=${GRAFANA_ADMIN_PASSWORD:-admin}
      - GF_USERS_ALLOW_SIGN_UP=false
    volumes:
      - grafana_data:/var/lib/grafana
      - ./grafana/provisioning:/etc/grafana/provisioning:ro
    depends_on:
      - prometheus
    networks:
      - monitoring

networks:
  monitoring:
    driver: bridge

volumes:
  prometheus_data:
  grafana_data:
```

- [ ] **Step 2: Verify file is valid YAML**

Run: `docker compose -f docker/docker-compose.monitoring.yml config`
Expected: No errors, valid config

---

### Task 2: Create Prometheus configuration

**Files:**
- Create: `docker/prometheus/prometheus.yml`

**Interfaces:**
- Consumes: Spring Boot app on Minikube IP
- Produces: Prometheus scrape config for `/actuator/prometheus`

- [ ] **Step 1: Create prometheus directory**

```bash
mkdir -p docker/prometheus
```

- [ ] **Step 2: Create prometheus.yml**

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: 'prometheus'
    static_configs:
      - targets: ['localhost:9090']

  - job_name: 'spring-boot'
    metrics_path: '/actuator/prometheus'
    scrape_interval: 30s
    static_configs:
      - targets: ['host.docker.internal:8080']
        labels:
          app: 'library-backend'
```

- [ ] **Step 3: Verify Prometheus config syntax**

Run: `docker run --rm -v "$(pwd)/docker/prometheus/prometheus.yml:/etc/prometheus/prometheus.yml" prom/prometheus:latest --config.file=/etc/prometheus/prometheus.yml --dry-run`
Expected: No errors

---

### Task 3: Create Grafana provisioning

**Files:**
- Create: `docker/grafana/provisioning/datasources/datasource.yml`
- Create: `docker/grafana/provisioning/dashboards/dashboard.yml`
- Create: `docker/grafana/provisioning/dashboards/spring-boot.json`

**Interfaces:**
- Consumes: Prometheus on port 9090
- Produces: Grafana dashboard for Spring Boot metrics

- [ ] **Step 1: Create grafana provisioning directories**

```bash
mkdir -p docker/grafana/provisioning/datasources
mkdir -p docker/grafana/provisioning/dashboards
```

- [ ] **Step 2: Create datasource.yml**

```yaml
apiVersion: 1

datasources:
  - name: Prometheus
    type: prometheus
    access: proxy
    url: http://prometheus:9090
    isDefault: true
    editable: false
```

- [ ] **Step 3: Create dashboard.yml**

```yaml
apiVersion: 1

providers:
  - name: 'Spring Boot'
    orgId: 1
    folder: ''
    type: file
    disableDeletion: false
    editable: true
    options:
      path: /etc/grafana/provisioning/dashboards
      foldersFromFilesStructure: false
```

- [ ] **Step 4: Create minimal Spring Boot dashboard**

Create `docker/grafana/provisioning/dashboards/spring-boot.json` with:
- CPU usage panel (jvm_cpu_usage)
- Memory usage panel (jvm_memory_used_bytes)
- HTTP requests panel (http_server_requests_seconds)
- Health check panel (up metric)

This should be a valid Grafana dashboard JSON with at least these 4 panels pointing to Prometheus metrics from Spring Boot Actuator.

---

### Task 4: Update .env.example with monitoring variables

**Files:**
- Modify: `.env.example`

**Interfaces:**
- Consumes: None
- Produces: Environment variables for Grafana admin credentials

- [ ] **Step 1: Add monitoring variables to .env.example**

Append to `.env.example`:
```bash
# Monitoring (Grafana)
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=admin
```

---

### Task 5: Update start-stack.sh to include monitoring

**Files:**
- Modify: `scripts/start-stack.sh`

**Interfaces:**
- Consumes: `docker/docker-compose.monitoring.yml`
- Produces: Monitoring stack started with Jenkins + SonarQube

- [ ] **Step 1: Add monitoring start function**

After `start_devops_tools()` function, add:

```bash
# 3b. Démarrer monitoring
start_monitoring() {
    echo "📊 Démarrage monitoring (Prometheus + Grafana)..."
    docker compose -f docker/docker-compose.monitoring.yml up -d

    echo "⏳ Attente Prometheus (port 9090)..."
    until curl -sf http://localhost:9090/-/healthy > /dev/null 2>&1; do sleep 3; done
    echo "✅ Prometheus prêt sur http://localhost:9090"

    echo "⏳ Attente Grafana (port 3000)..."
    until curl -sf http://localhost:3000/api/health > /dev/null 2>&1; do sleep 3; done
    echo "✅ Grafana prêt sur http://localhost:3000"
}
```

- [ ] **Step 2: Call start_monitoring after start_devops_tools**

In the execution section at the bottom, add `start_monitoring` call:

```bash
# Exécution
check_prereqs
setup_env
start_devops_tools
start_monitoring    # <-- add this line
start_minikube
deploy_k8s
show_summary
```

- [ ] **Step 3: Update show_summary to include monitoring**

In `show_summary()`, add monitoring URLs:

```bash
echo "📊 Monitoring :"
echo "   Prometheus: http://localhost:9090"
echo "   Grafana:    http://localhost:3000 (admin/admin)"
```

---

### Task 6: Update stop-stack.sh to stop monitoring

**Files:**
- Modify: `scripts/stop-stack.sh`

**Interfaces:**
- Consumes: `docker/docker-compose.monitoring.yml`
- Produces: Monitoring containers stopped

- [ ] **Step 1: Add monitoring stop function**

After Jenkins/SonarQube stop, add:

```bash
# Arrêter monitoring
echo "📊 Arrêt monitoring (Prometheus + Grafana)..."
docker compose -f docker/docker-compose.monitoring.yml down
```

---

### Task 7: Update Makefile with monitoring commands

**Files:**
- Modify: `Makefile`

**Interfaces:**
- Consumes: `docker/docker-compose.monitoring.yml`
- Produces: Make targets for monitoring

- [ ] **Step 1: Add monitoring section to Makefile**

After the DOCKER section, add:

```makefile
# ============================================
# MONITORING
# ============================================

monitoring-start: ## Démarrer Prometheus + Grafana
	docker compose -f docker/docker-compose.monitoring.yml up -d

monitoring-stop: ## Arrêter Prometheus + Grafana
	docker compose -f docker/docker-compose.monitoring.yml down

monitoring-logs: ## Voir logs monitoring
	docker compose -f docker/docker-compose.monitoring.yml logs -f
```

---

### Task 8: Verify monitoring stack works

**Files:**
- None (verification only)

**Interfaces:**
- Consumes: All previous tasks completed
- Produces: Working monitoring stack

- [ ] **Step 1: Start monitoring stack**

Run: `make monitoring-start`
Expected: Prometheus on :9090, Grafana on :3000

- [ ] **Step 2: Verify Prometheus is healthy**

Run: `curl http://localhost:9090/-/healthy`
Expected: "Prometheus Server is Healthy."

- [ ] **Step 3: Verify Grafana is healthy**

Run: `curl http://localhost:3000/api/health`
Expected: `{"database":"ok"}`

- [ ] **Step 4: Verify Prometheus datasource is configured**

Run: `curl http://localhost:3000/api/datasources`
Expected: Prometheus datasource exists with url `http://prometheus:9090`

- [ ] **Step 5: Stop monitoring stack**

Run: `make monitoring-stop`
Expected: All monitoring containers stopped
