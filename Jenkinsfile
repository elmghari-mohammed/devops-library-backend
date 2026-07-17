pipeline {
    agent any
    environment {
        DOCKER_TAG = "v${BUILD_NUMBER}"
    }
    stages {
        stage('Checkout') {
            steps { checkout scm }
        }
        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh './mvnw sonar:sonar'
                }
            }
        }
        stage('Quality Gate') {
            steps {
                timeout(5) { waitForQualityGate abortPipeline: true }
            }
        }
        stage('OWASP Dependency Check') {
            steps {
                sh './mvnw org.owasp:dependency-check-maven:check'
            }
        }
        stage('Build & Test') {
            steps {
                sh './mvnw clean package'
            }
        }
        stage('Docker Build & Push') {
            steps {
                script {
                    docker.withRegistry('https://index.docker.io/v1', 'dockerhub-credentials') {
                        def app = docker.build("elmghari/library-backend:${DOCKER_TAG}", ".")
                        app.push()
                        app.push("latest")
                    }
                }
            }
        }
    }
}
