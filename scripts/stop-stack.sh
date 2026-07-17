#!/usr/bin/env bash
# Script d'arrêt complet de la stack DevOps locale
# Usage: ./scripts/stop-stack.sh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=========================================="
echo "  Arrêt Stack DevOps library-backend"
echo "=========================================="

# Arrêter tunnel Minikube
if [[ -f /tmp/minikube-tunnel.pid ]]; then
    TUNNEL_PID=$(cat /tmp/minikube-tunnel.pid)
    if kill -0 "$TUNNEL_PID" 2>/dev/null; then
        echo "🛑 Arrêt tunnel Minikube (PID: $TUNNEL_PID)..."
        kill "$TUNNEL_PID"
    fi
    rm -f /tmp/minikube-tunnel.pid
fi

# Supprimer ressources K8s
echo "☸️  Suppression ressources Kubernetes..."
kustomize build kubernetes/overlays/dev | kubectl delete -f - --ignore-not-found=true 2>/dev/null || true

# Arrêter Jenkins + SonarQube
echo "🐳 Arrêt Jenkins + SonarQube..."
docker compose -f infra/local/docker-compose.yml down

# Optionnel: arrêter Minikube
read -p "Arrêter aussi Minikube ? (y/N) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "☸️  Arrêt Minikube..."
    minikube stop
fi

echo ""
echo "✅ Stack arrêtée complètement"