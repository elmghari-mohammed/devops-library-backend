pipeline {
    agent any
    environment {
        DOCKER_TAG = "v${BUILD_NUMBER}"
        SONAR_PROJECT_KEY = 'library-backend'
    }
    options {
        timeout(time: 60, unit: 'MINUTES')
        ansiColor('xterm')
    }
    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }
        stage('SonarQube Analysis') {
            steps {
                withSonarQubeEnv('SonarQube') {
                    sh './mvnw sonar:sonar -Dsonar.projectKey=${SONAR_PROJECT_KEY}'
                }
            }
        }
        stage('Quality Gate') {
            steps {
                timeout(time: 10, unit: 'MINUTES') {
                    waitForQualityGate abortPipeline: true
                }
            }
        }
        stage('OWASP Dependency Check') {
            steps {
                sh './mvnw org.owasp:dependency-check-maven:check -DfailBuildOnCVSS=7'
            }
            post {
                always {
                    publishHTML([
                        allowMissing: true,
                        alwaysLinkToLastBuild: true,
                        keepAll: true,
                        reportDir: 'target/dependency-check-report',
                        reportFiles: 'index.html',
                        reportName: 'OWASP Dependency Check Report'
                    ])
                }
            }
        }
        stage('Build & Test') {
            steps {
                sh './mvnw clean package -DskipTests=false'
            }
            post {
                always {
                    junit 'target/surefire-reports/*.xml'
                }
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
    post {
        always {
            cleanWs()
        }
        failure {
            mail to: 'team@example.com',
                 subject: "CI Failed: ${env.JOB_NAME} #${env.BUILD_NUMBER}",
                 body: "Build failed. Check Jenkins: ${env.BUILD_URL}"
        }
    }
}