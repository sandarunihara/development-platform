pipeline {
    agent any

    stages {
        stage('Branch Check') {
            steps {
                script {
                    // Ensure this only proceeds if it's the main branch (when using multibranch pipelines)
                    if (env.BRANCH_NAME && env.BRANCH_NAME != 'main') {
                        currentBuild.result = 'SUCCESS'
                        error("Skipping pipeline: Not on the main branch.")
                    }
                }
            }
        }

        stage('Install Dependencies') {
            steps {
                sh 'npm install'
            }
        }

        stage('Lint & Format Check') {
            steps {
                // Run your custom package.json scripts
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