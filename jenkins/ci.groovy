pipeline {
    agent any
    options { timeout(time: 60, unit: 'MINUTES') }
    environment {
        DOCKER_TAG = "v${BUILD_NUMBER}"
        DOCKERHUB_USERNAME = 'elmgharimohammed'
    }
    stages {
        stage('Checkout') { steps { checkout scm } }
        stage('SonarQube') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh './mvnw sonar:sonar'
                }
            }
        }
        stage('Quality Gate') {
            steps { timeout(time: 5, unit: 'MINUTES') { waitForQualityGate abortPipeline: true } }
        }
        stage('OWASP') {
            steps { sh './mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7' }
            post { always { publishHTML([allowMissing: true, alwaysLinkToLastBuild: true, keepAll: true, reportDir: 'target/dependency-check-report', reportFiles: 'index.html', reportName: 'OWASP']) } }
        }
        stage('Build & Test') {
            steps { sh './mvnw clean package' }
            post { always { junit 'target/surefire-reports/*.xml' } }
        }
        stage('Docker Build & Push') {
            steps {
                script {
                    docker.withRegistry('https://index.docker.io/v1', 'dockerhub-credentials') {
                        def img = docker.build("${DOCKERHUB_USERNAME}/library-backend:${DOCKER_TAG}", ".")
                        img.push()
                        img.push("latest")
                    }
                }
            }
        }
    }
    post { always { cleanWs() } }
}
