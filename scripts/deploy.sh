#!/usr/bin/env bash
set -euo pipefail

ENV="${1:-dev}"
VERSION="${2:-latest}"

case "$ENV" in dev|prod) ;; *) echo "Usage: $0 <dev|prod> [version]"; exit 1;; esac

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

[[ -f .env ]] && source .env
DOCKERHUB_USERNAME="${DOCKERHUB_USERNAME:-elmgharimohammed}"

echo "=== Deploy $ENV - version $VERSION ==="

kustomize build "kubernetes/overlays/${ENV}" | kubectl apply -f -
kubectl set image deployment/library-backend "library-backend=${DOCKERHUB_USERNAME}/library-backend:${VERSION}" -n "${ENV}"
kubectl rollout status deployment/library-backend -n "${ENV}" --timeout=300s
kubectl get pods -n "${ENV}" -l app=library-backend
echo "=== Deploy $ENV OK ==="
