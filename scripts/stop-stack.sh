#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

[[ -f .env ]] && source .env
K8S_ENV="${K8S_ENV:-dev}"

echo "=== Stopping Stack ==="

[[ -f /tmp/minikube-tunnel.pid ]] && kill $(cat /tmp/minikube-tunnel.pid) 2>/dev/null && rm -f /tmp/minikube-tunnel.pid

kustomize build "kubernetes/overlays/${K8S_ENV}" | kubectl delete -f - --ignore-not-found=true 2>/dev/null || true

docker compose -f docker/docker-compose.yml down
docker compose -f docker/docker-compose.monitoring.yml down

read -p "Stop Minikube? (y/N) " -n 1 -r
echo
[[ $REPLY =~ ^[Yy]$ ]] && minikube stop

echo "=== Stack Stopped ==="
