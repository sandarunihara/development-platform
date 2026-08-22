pipeline {
    agent any

    stages {
        stage('Branch Check') {
            steps {
                script {
                    if (env.BRANCH_NAME && env.BRANCH_NAME != 'main') {
                        currentBuild.result = 'SUCCESS'
                        error("Skipping pipeline: Not on the main branch.")
                    }
                }
            }
        }

        stage('Install & Quality Checks') {
            steps {
                // If using a standard agent pod, make sure node is available or use sh
                sh 'npm install'
                sh 'npm run lint'
                sh 'npm run format:check'
            }
        }

        stage('Build Docker Image') {
            steps {
                script {
                    sh '''
                        eval $(minikube docker-env)
                        docker build -t development-platform:latest .
                    '''
                }
            }
        }

        stage('Deploy to Sandbox') {
            steps {
                sh 'kubectl apply -f k8s/deployment.yaml'
            }
        }
    }
}