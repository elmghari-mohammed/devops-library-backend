#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

[[ -f .env ]] && source .env

echo "=== Starting DevOps Stack ==="

for cmd in docker minikube kubectl kustomize java; do
    command -v "$cmd" &>/dev/null || { echo "Missing: $cmd"; exit 1; }
done

[[ -f .env ]] || { cp .env.example .env; echo "Edit .env with your secrets, then re-run"; exit 1; }

echo "Starting Docker services..."
docker compose -f docker/docker-compose.yml up -d

echo "Starting monitoring..."
docker compose -f docker/docker-compose.monitoring.yml up -d

echo "Waiting for services..."
for url in http://localhost:8081/login http://localhost:9000/api/system/status http://localhost:9090/-/healthy http://localhost:3000/api/health; do
    until curl -sf "$url" > /dev/null 2>&1; do sleep 5; done
done
echo "Services ready"

echo "Starting Minikube..."
minikube status &>/dev/null || minikube start --cpus=4 --memory=8192
minikube addons enable ingress
minikube tunnel > /tmp/minikube-tunnel.log 2>&1 &
echo $! > /tmp/minikube-tunnel.pid
sleep 5

echo "Deploying to dev..."
make deploy-dev

echo ""
echo "=== Stack Ready ==="
echo "Jenkins: http://localhost:8081"
echo "SonarQube: http://localhost:9000"
echo "Prometheus: http://localhost:9090"
echo "Grafana: http://localhost:3000"
echo "App: http://library-backend.local (ingress)"
echo ""
echo "Stop: ./scripts/stop-stack.sh"
