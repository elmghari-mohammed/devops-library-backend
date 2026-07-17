# Monitoring Design — library-backend

**Date:** 2026-07-16
**Project:** [library-backend](https://github.com/elmghari-mohammed/library-backend.git) — Suivi de consommation des ressources K8s

## 1. Architecture

```
                    Local PC
┌──────────────────────────────────────────────────────┐
│                                                      │
│  ┌─────────────────────┐      ┌──────────────────┐   │
│  │   Minikube Cluster  │      │  Docker           │   │
│  │                     │      │  (monitoring)      │   │
│  │  library-backend    │      │                    │   │
│  │   3 pods :8080      │◄─────┤  Prometheus :9090  │   │
│  │   metrics /actuator │      │  scrape pods+nodes │   │
│  │                     │      │                    │   │
│  │  Promtail (Daemon)  │─────►│  Loki :3100       │   │
│  │   collecte logs     │      │  stockage logs     │   │
│  │                     │      │                    │   │
│  │                     │      │  Grafana :3000     │   │
│  │                     │      │  dashboards        │   │
│  │                     │      │                    │   │
│  │                     │      │  AlertManager      │   │
│  │                     │      │  :9093             │   │
│  │                     │      │  notifications     │   │
│  └─────────────────────┘      └──────────────────┘   │
│                                                      │
└──────────────────────────────────────────────────────┘
```

### Prérequis App
- Ajouter `micrometer-registry-prometheus` dans le `pom.xml` pour exposer `/actuator/prometheus`

```xml
<dependency>
    <groupId>io.micrometer</groupId>
    <artifactId>micrometer-registry-prometheus</artifactId>
    <scope>runtime</scope>
</dependency>
```

### Principe
- Monitoring **hors de Minikube** dans des conteneurs Docker séparés
- Le pipeline CD reste inchangé
- Tous les outils sont open source (Prometheus Apache 2.0, Grafana AGPL, Loki AGPL, AlertManager Apache 2.0)
- `.env` pour tous les secrets

## 2. Fichiers du Projet

```
library-backend/
└── monitoring/
    ├── docker-compose.monitoring.yml   # Prometheus + Grafana + Loki + AlertManager
    ├── prometheus.yml                   # Config scrape Minikube
    ├── alertmanager.yml                 # Config notifications Slack/Email
    └── promtail-daemonset.yaml          # DaemonSet K8s pour collecte logs
```

## 3. docker-compose.monitoring.yml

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

## 4. Prometheus Config (prometheus.yml)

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

## 5. AlertManager Config (alertmanager.yml)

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

## 6. Promtail DaemonSet (promtail-daemonset.yaml)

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

## 7. .env.example (Monitoring ajouté)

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

## 8. Démarrage Monitoring

```bash
# 1. Démarrer le stack monitoring (dans un terminal)
cd library-backend
docker compose -f monitoring/docker-compose.monitoring.yml --env-file .env up -d

# 2. Déployer Promtail dans Minikube (collecte logs)
kubectl apply -f monitoring/promtail-daemonset.yaml

# 3. Accès :
#    Grafana : http://localhost:3000 (admin/admin)
#    Prometheus : http://localhost:9090
#    AlertManager : http://localhost:9093

# 4. Configurer Grafana :
#    - Ajouter Prometheus comme datasource : http://prometheus:9090
#    - Ajouter Loki comme datasource : http://loki:3100
#    - Importer dashboard Kubernetes (id: 6411) ou Node Exporter (id: 1860)
```

## 9. Alertes Pré-configurées

| Alerte | Condition | Action |
|--------|-----------|--------|
| CPU > 80% | Pendant 5 min | Notification Slack |
| RAM > 80% | Pendant 5 min | Notification Slack |
| Pod CrashLoopBackOff | Immédiat | Notification Slack |
| Pod non ready > 5 min | Après 5 min | Notification Slack |
| Disk > 85% | Pendant 5 min | Notification Slack |
