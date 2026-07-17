#!/usr/bin/env bash
# Script de déploiement vers un environnement K8s
# Usage: ./scripts/deploy.sh <dev|staging|prod> [version]

set -euo pipefail

ENV="${1:-dev}"
VERSION="${2:-latest}"

VALID_ENVS=("dev" "staging" "prod")
if [[ ! " ${VALID_ENVS[@]} " =~ " ${ENV} " ]]; then
    echo "❌ Environnement invalide: $ENV"
    echo "   Valeurs acceptées: ${VALID_ENVS[*]}"
    exit 1
fi

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=========================================="
echo "  Déploiement $ENV - version $VERSION"
echo "=========================================="

# Mettre à jour l'image dans le kustomization
kustomize edit set image elmghari/library-backend=elmghari/library-backend:${VERSION} 2>/dev/null || true

# Appliquer
echo "🚀 Application manifests $ENV..."
kustomize build "kubernetes/overlays/${ENV}" | kubectl apply -f -

# Attendre rollout
echo "⏳ Attente rollout..."
kubectl rollout status deployment/library-backend -n "${ENV}" --timeout=300s

# Vérifier
echo "✅ Vérification..."
kubectl get pods -n "${ENV}" -l app=library-backend
kubectl get svc -n "${ENV}" -l app=library-backend

echo ""
echo "✅ Déploiement $ENV terminé avec succès !"