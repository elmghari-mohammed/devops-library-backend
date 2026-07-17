pipeline {
    agent any
    parameters {
        choice(
            name: 'ENVIRONMENT',
            choices: ['dev', 'prod'],
            description: 'Environnement cible (dev ou prod)'
        )
        string(
            name: 'DOCKER_TAG',
            defaultValue: 'latest',
            description: 'Tag Docker à déployer (ex: v5, latest)'
        )
        booleanParam(
            name: 'DRY_RUN',
            defaultValue: false,
            description: 'Simuler sans appliquer (kubectl diff)'
        )
    }
    environment {
        KUBECONFIG = credentials('minikube-kubeconfig')
        OVERLAY_DIR = "kubernetes/overlays/${params.ENVIRONMENT}"
    }
    options {
        timeout(time: 30, unit: 'MINUTES')
        ansiColor('xterm')
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        stage('Validate Kustomize') {
            steps {
                script {
                    sh """
                        if [ ! -d "${OVERLAY_DIR}" ]; then
                            echo "ERREUR: Overlay ${params.ENVIRONMENT} non trouvé dans ${OVERLAY_DIR}"
                            exit 1
                        fi
                        kustomize build ${OVERLAY_DIR} > /tmp/k8s-${params.ENVIRONMENT}.yaml
                        echo "=== Manifeste généré ==="
                        cat /tmp/k8s-${params.ENVIRONMENT}.yaml
                    """
                }
            }
        }
        stage('Dry Run / Diff') {
            when {
                expression { params.DRY_RUN == true }
            }
            steps {
                script {
                    sh """
                        kubectl diff -f /tmp/k8s-${params.ENVIRONMENT}.yaml || true
                    """
                }
            }
        }
        stage('Deploy to ${params.ENVIRONMENT.toUpperCase()}') {
            when {
                expression { params.DRY_RUN == false }
            }
            steps {
                script {
                    sh """
                        kustomize build ${OVERLAY_DIR} | kubectl apply -f -
                        kubectl set image deployment/library-backend \
                            library-backend=elmghari/library-backend:${params.DOCKER_TAG} \
                            -n ${params.ENVIRONMENT} --record
                    """
                }
            }
        }
        stage('Verify Rollout') {
            when {
                expression { params.DRY_RUN == false }
            }
            steps {
                script {
                    sh """
                        kubectl rollout status deployment/library-backend -n ${params.ENVIRONMENT} --timeout=300s
                        kubectl get pods -n ${params.ENVIRONMENT} -l app=library-backend
                        kubectl get svc -n ${params.ENVIRONMENT} -l app=library-backend
                    """
                }
            }
        }
        stage('Health Check') {
            when {
                expression { params.DRY_RUN == false }
            }
            steps {
                script {
                    sh """
                        sleep 10
                        POD=$(kubectl get pods -n ${params.ENVIRONMENT} -l app=library-backend -o jsonpath='{.items[0].metadata.name}')
                        kubectl exec -n ${params.ENVIRONMENT} \$POD -- curl -sf http://localhost:8080/actuator/health | grep UP
                    """
                }
            }
        }
    }
    post {
        always {
            cleanWs()
        }
        failure {
            script {
                sh """
                    kubectl rollout undo deployment/library-backend -n ${params.ENVIRONMENT} || true
                    echo "Rollback déclenché suite à l'échec"
                """
            }
            mail to: 'team@example.com',
                 subject: "CD Failed: ${params.ENVIRONMENT} deployment of ${params.DOCKER_TAG}",
                 body: "Deployment failed. Check Jenkins: ${env.BUILD_URL}"
        }
    }
}