# library-backend Monitoring Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Add monitoring stack (Prometheus + Grafana + Loki + AlertManager) to track K8s resource consumption, all open source, running outside Minikube.

**Architecture:** All monitoring tools run as Docker containers on the local machine, isolated from Minikube. Prometheus scrapes Minikube pods/nodes via kubeconfig. Promtail runs as DaemonSet inside Minikube to ship logs to Loki.

**Tech Stack:** Prometheus, Grafana, Loki, AlertManager, Promtail, Docker Compose, Minikube, Helm

## Global Constraints

- Monitoring runs OUTSIDE Minikube (Docker containers on host)
- All tools open source (Prometheus Apache 2.0, Grafana AGPL, Loki AGPL, AlertManager Apache 2.0)
- `.env` for all secrets, never hardcoded
- CD pipeline unchanged
- Prometheus retention: 30 days
- Notifications via Slack (AlertManager)
- Promtail collects pod logs via DaemonSet inside Minikube

---

### Task 1: Add Prometheus Micrometer Dependency to pom.xml

**Files:**
- Modify: `pom.xml`

- [ ] **Step 1: Add micrometer-registry-prometheus dependency**

Insert after the existing `micrometer-registry-graphite` dependency:

```xml
<dependency>
    <groupId>io.micrometer</groupId>
    <artifactId>micrometer-registry-prometheus</artifactId>
    <scope>runtime</scope>
</dependency>
```

- [ ] **Step 2: Run tests to verify**

```bash
cd /tmp/library-backend && ./mvnw clean test -q
```

Expected: BUILD SUCCESS

- [ ] **Step 3: Commit**

```bash
git add pom.xml
git commit -m "feat: add Prometheus Micrometer registry for /actuator/prometheus"
```



### Task 2: Create monitoring/ Directory + docker-compose.monitoring.yml

**Files:**
- Create: `monitoring/docker-compose.monitoring.yml`

- [ ] **Step 1: Create monitoring directory**

```bash
mkdir -p /tmp/library-backend/monitoring
```

- [ ] **Step 2: Create docker-compose.monitoring.yml**

```yaml
version: '3.8'
services:
  prometheus:
    image: prom/prometheus
    container_name: prometheus
    ports:
      - "${PROMETHEUS_PORT}:9090"
    volumes:
      - ./monitoring/prometheus.yml:/etc/prometheus/prometheus.yml
      - prometheus_data:/prometheus
      - ${MINIKUBE_KUBECONFIG}:/root/.kube/config:ro
    command:
      - '--config.file=/etc/prometheus/prometheus.yml'
      - '--storage.tsdb.retention.time=${PROMETHEUS_RETENTION}'

  grafana:
    image: grafana/grafana
    container_name: grafana
    ports:
      - "${GRAFANA_PORT}:3000"
    volumes:
      - grafana_data:/var/lib/grafana
    environment:
      - GF_SECURITY_ADMIN_PASSWORD=${GRAFANA_ADMIN_PASSWORD}

  loki:
    image: grafana/loki
    container_name: loki
    ports:
      - "${LOKI_PORT}:3100"
    volumes:
      - loki_data:/loki

  alertmanager:
    image: prom/alertmanager
    container_name: alertmanager
    ports:
      - "${ALERTMANAGER_PORT}:9093"
    volumes:
      - ./monitoring/alertmanager.yml:/etc/alertmanager/alertmanager.yml

volumes:
  prometheus_data:
  grafana_data:
  loki_data:
```

- [ ] **Step 3: Commit**

```bash
git add monitoring/
git commit -m "feat: add monitoring docker-compose with Prometheus, Grafana, Loki, AlertManager"
```



### Task 3: Create Prometheus Config

**Files:**
- Create: `monitoring/prometheus.yml`

- [ ] **Step 1: Create prometheus.yml**

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s

scrape_configs:
  - job_name: 'kubernetes-pods'
    kubernetes_sd_configs:
      - kubeconfig_file: /root/.kube/config
    relabel_configs:
      - source_labels: [__meta_kubernetes_pod_label_app]
        action: keep
        regex: library-backend
      - source_labels: [__address__]
        action: replace
        regex: ([^:]+)(:\d+)?
        replacement: ${1}:8080
        target_label: __address__

  - job_name: 'kubernetes-nodes'
    kubernetes_sd_configs:
      - kubeconfig_file: /root/.kube/config
        role: node

  - job_name: 'actuator-metrics'
    metrics_path: /actuator/prometheus
    kubernetes_sd_configs:
      - kubeconfig_file: /root/.kube/config
    relabel_configs:
      - source_labels: [__meta_kubernetes_pod_label_app]
        action: keep
        regex: library-backend
```

- [ ] **Step 2: Verify config syntax** (requires Docker running)

```bash
docker run --rm -v $(pwd)/monitoring/prometheus.yml:/etc/prometheus/prometheus.yml prom/prometheus --config.file=/etc/prometheus/prometheus.yml --dry-run
```

Expected: "server is ready to receive web requests" or no config errors.

- [ ] **Step 3: Commit**

```bash
git add monitoring/prometheus.yml
git commit -m "feat: add Prometheus config for scraping Minikube pods and nodes"
```



### Task 4: Create AlertManager Config

**Files:**
- Create: `monitoring/alertmanager.yml`

- [ ] **Step 1: Create alertmanager.yml**

```yaml
global:
  resolve_timeout: 5m
route:
  group_by: ['alertname', 'severity']
  group_wait: 30s
  group_interval: 5m
  repeat_interval: 4h
  receiver: 'slack-notify'
receivers:
- name: 'slack-notify'
  slack_configs:
  - api_url: '${SLACK_WEBHOOK_URL}'
    channel: '${SLACK_CHANNEL}'
    title: '🔥 {{ .GroupLabels.alertname }}'
    text: '{{ .CommonAnnotations.description }}'
```

- [ ] **Step 2: Commit**

```bash
git add monitoring/alertmanager.yml
git commit -m "feat: add AlertManager config with Slack notifications"
```



### Task 5: Create Promtail DaemonSet (Log Collection)

**Files:**
- Create: `monitoring/promtail-daemonset.yaml`

- [ ] **Step 1: Create promtail-daemonset.yaml**

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: promtail
  namespace: default
spec:
  selector:
    matchLabels:
      app: promtail
  template:
    metadata:
      labels:
        app: promtail
    spec:
      containers:
      - name: promtail
        image: grafana/promtail
        args:
        - -config.file=/etc/promtail/promtail.yml
        env:
        - name: LOKI_URL
          value: "http://host.minikube.internal:3100/loki/api/v1/push"
        volumeMounts:
        - name: varlog
          mountPath: /var/log
        - name: dockerlogs
          mountPath: /var/lib/docker/containers
          readOnly: true
      volumes:
      - name: varlog
        hostPath:
          path: /var/log
      - name: dockerlogs
        hostPath:
          path: /var/lib/docker/containers
```

- [ ] **Step 2: Validate YAML**

```bash
kubectl apply --dry-run=client -f monitoring/promtail-daemonset.yaml
```

Expected: "daemonset.apps/promtail created (dry run)"

- [ ] **Step 3: Commit**

```bash
git add monitoring/promtail-daemonset.yaml
git commit -m "feat: add Promtail DaemonSet for log collection to Loki"
```



### Task 6: Update .env.example with Monitoring Variables

**Files:**
- Modify: `.env.example`

- [ ] **Step 1: Add monitoring section to .env.example**

```env
# === Monitoring ===
GRAFANA_ADMIN_PASSWORD=admin
GRAFANA_PORT=3000
PROMETHEUS_PORT=9090
LOKI_PORT=3100
ALERTMANAGER_PORT=9093
PROMETHEUS_RETENTION=30d

# === Notifications ===
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/xxx
SLACK_CHANNEL=#devops-alerts
ALERT_EMAIL=admin@example.com

# === Minikube ===
MINIKUBE_KUBECONFIG=~/.kube/config
MINIKUBE_IP=192.168.49.2

# === DockerHub / Jenkins (existants) ===
DOCKERHUB_USERNAME=elmghari
DOCKERHUB_PASSWORD=
SONAR_HOST_URL=http://sonarqube:9000
SONAR_TOKEN=
```

- [ ] **Step 2: Commit**

```bash
git add .env.example
git commit -m "docs: add monitoring and notification vars to .env.example"
```



### Task 7: Update AGENTS.md with Monitoring Commands

**Files:**
- Modify: `AGENTS.md`

- [ ] **Step 1: Add monitoring section to AGENTS.md**

Add after the "Startup order" section:

```markdown
## Monitoring (hors Minikube)

```bash
docker compose -f monitoring/docker-compose.monitoring.yml --env-file .env up -d
kubectl apply -f monitoring/promtail-daemonset.yaml

# Accès :
#   Grafana : http://localhost:3000 (admin/admin)
#   Prometheus : http://localhost:9090
#   Loki : http://localhost:3100
#   AlertManager : http://localhost:9093
```

### Dashboards Grafana recommandés
- **Kubernetes Cluster** (id: 6411) — vue cluster
- **Node Exporter Full** (id: 1860) — CPU/RAM/disk
- **Loki Logs** — logs en temps réel (datasource Loki)

### Alertes
- CPU > 80% pendant 5 min → Slack
- RAM > 80% pendant 5 min → Slack
- Pod CrashLoopBackOff → Slack immédiat
```

- [ ] **Step 2: Verify AGENTS.md renders correctly**

```bash
head -5 AGENTS.md
```

- [ ] **Step 3: Commit**

```bash
git add AGENTS.md
git commit -m "docs: add monitoring section to AGENTS.md"
```



### Task 8: Integration Test — Full Monitoring Stack

**Files:**
- All files from Tasks 1-7

**Prerequisites:** Minikube running, `~/.kube/config` pointing to Minikube, Docker running

- [ ] **Step 1: Start monitoring stack**

```bash
cd /tmp/library-backend
cp .env.example .env
# Edit .env with real Slack webhook if needed
docker compose -f monitoring/docker-compose.monitoring.yml --env-file .env up -d
```

Expected: All 4 containers running

```bash
docker compose -f monitoring/docker-compose.monitoring.yml ps
```

- [ ] **Step 2: Verify endpoints**

```bash
curl -s -o /dev/null -w "%{http_code}" http://localhost:9090     # Prometheus
curl -s -o /dev/null -w "%{http_code}" http://localhost:3000     # Grafana
curl -s -o /dev/null -w "%{http_code}" http://localhost:3100     # Loki
curl -s -o /dev/null -w "%{http_code}" http://localhost:9093     # AlertManager
```

Expected: All return 200

- [ ] **Step 3: Deploy Promtail to Minikube**

```bash
kubectl apply -f monitoring/promtail-daemonset.yaml
kubectl get pods -l app=promtail
```

Expected: One Promtail pod per Minikube node

- [ ] **Step 4: Verify Prometheus scrape targets**

Open: `http://localhost:9090/targets`

Expected: `kubernetes-pods`, `kubernetes-nodes`, `actuator-metrics` all UP

- [ ] **Step 5: Verify Grafana datasources**

Open: `http://localhost:3000` (admin/admin)
Go to: Configuration → Data Sources

Expected: Prometheus and Loki configured and reachable

- [ ] **Step 6: Stop monitoring stack**

```bash
docker compose -f monitoring/docker-compose.monitoring.yml down
```
