pipeline {
    agent any
    parameters {
        choice(name: 'ENVIRONMENT', choices: ['dev', 'prod'], description: '')
        string(name: 'DOCKER_TAG', defaultValue: 'latest', description: '')
    }
    environment {
        KUBECONFIG = credentials('minikube-kubeconfig')
        DOCKERHUB_USERNAME = 'elmgharimohammed'
    }
    options { timeout(time: 30, unit: 'MINUTES') }
    stages {
        stage('Checkout') { steps { checkout scm } }
        stage('Deploy') {
            steps {
                sh "kustomize build kubernetes/overlays/${params.ENVIRONMENT} | kubectl apply -f -"
                sh "kubectl set image deployment/library-backend library-backend=${DOCKERHUB_USERNAME}/library-backend:${params.DOCKER_TAG} -n ${params.ENVIRONMENT}"
            }
        }
        stage('Verify') {
            steps {
                sh "kubectl rollout status deployment/library-backend -n ${params.ENVIRONMENT} --timeout=300s"
                sh "kubectl wait --for=condition=Available deployment/library-backend -n ${params.ENVIRONMENT} --timeout=60s"
            }
        }
    }
    post {
        always { cleanWs() }
        failure { sh "kubectl rollout undo deployment/library-backend -n ${params.ENVIRONMENT} || true" }
    }
}
