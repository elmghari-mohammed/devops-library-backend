#!/usr/bin/env bash
# Script de démarrage complet de la stack DevOps locale
# Usage: ./scripts/start-stack.sh

set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "=========================================="
echo "  Démarrage Stack DevOps library-backend"
echo "=========================================="

# 1. Vérifier prérequis
check_prereqs() {
    echo "🔍 Vérification des prérequis..."
    for cmd in docker minikube kubectl kustomize java mvn; do
        if ! command -v "$cmd" &> /dev/null; then
            echo "❌ $cmd non trouvé - installez-le d'abord"
            exit 1
        fi
    done
    echo "✅ Tous les prérequis présents"
}

# 2. Copier .env si absent
setup_env() {
    if [[ ! -f .env ]]; then
        echo "📋 Création .env depuis .env.example..."
        cp .env.example .env
        echo "⚠️  ÉDITEZ .env avec vos vrais secrets avant de continuer !"
        read -p "Appuyez sur Entrée quand c'est fait..."
    fi
}

# 3. Démarrer Jenkins + SonarQube
start_devops_tools() {
    echo "🐳 Démarrage Jenkins + SonarQube..."
    docker compose -f docker/docker-compose.yml up -d

    echo "⏳ Attente Jenkins (port 8081)..."
    until curl -sf http://localhost:8081/login > /dev/null 2>&1; do sleep 5; done
    echo "✅ Jenkins prêt sur http://localhost:8081"

    echo "⏳ Attente SonarQube (port 9000)..."
    until curl -sf http://localhost:9000/api/system/status | grep -q '"status":"UP"'; do sleep 5; done
    echo "✅ SonarQube prêt sur http://localhost:9000"
}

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

# 4. Démarrer Minikube
start_minikube() {
    echo "☸️  Démarrage Minikube..."
    if ! minikube status &> /dev/null; then
        minikube start --cpus=4 --memory=8192
    else
        echo "Minikube déjà en cours"
    fi

    echo "🔧 Activation ingress..."
    minikube addons enable ingress

    echo "🌐 Tunnel LoadBalancer (arrière-plan)..."
    minikube tunnel > /tmp/minikube-tunnel.log 2>&1 &
    TUNNEL_PID=$!
    echo $TUNNEL_PID > /tmp/minikube-tunnel.pid
    sleep 5
    echo "✅ Tunnel actif (PID: $TUNNEL_PID)"
}

# 5. Déployer sur K8s
deploy_k8s() {
    echo "🚀 Déploiement sur Kubernetes (dev)..."
    make deploy-dev
    echo "✅ Déploiement terminé"
}

# 6. Afficher résumé
show_summary() {
    echo ""
    echo "=========================================="
    echo "  ✅ STACK DÉMARRÉE AVEC SUCCÈS"
    echo "=========================================="
    echo ""
    echo "🌐 Accès aux services :"
    echo "   Jenkins:    http://localhost:8081"
    echo "   SonarQube:  http://localhost:9000"
    echo "   Prometheus: http://localhost:9090"
    echo "   Grafana:    http://localhost:3000 (admin/admin)"
    echo "   App (K8s):  http://library-backend.local (via ingress)"
    echo "                ou via: minikube service library-backend -n dev --url"
    echo ""
    echo "📋 Commandes utiles :"
    echo "   make k8s-status      # Voir pods/services"
    echo "   make k8s-logs        # Voir logs"
    echo "   make deploy-prod     # Déployer en prod"
    echo "   ./scripts/stop-stack.sh  # Tout arrêter"
    echo ""
    echo "📁 Fichiers importants :"
    echo "   .env                 # Vos secrets (NE PAS COMMIT)"
    echo "   docker/docker-compose.yml"
    echo "   kubernetes/overlays/dev/kustomization.yaml"
}

# Exécution
check_prereqs
setup_env
start_devops_tools
start_monitoring
start_minikube
deploy_k8s
show_summary