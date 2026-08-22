podTemplate(yaml: '''
apiVersion: v1
kind: Pod
spec:
  containers:
  - name: nodejs
    image: node:20-alpine
    command: ['sleep']
    args: ['99d']
''') {
    node(POD_LABEL) {
        stage('Checkout') {
            checkout scm
        }

        stage('Branch Check') {
            script {
                if (env.BRANCH_NAME && env.BRANCH_NAME != 'main') {
                    currentBuild.result = 'SUCCESS'
                    error("Skipping pipeline: Not on the main branch.")
                }
            }
        }

        stage('Install & Quality Checks') {
            container('nodejs') {
                sh 'npm install'
                // Automatically fix fixable lint/format errors before checking
                sh 'npm run lint:fix || true'
                sh 'npm run format'
                // Then enforce final compliance
                sh 'npm run lint'
                sh 'npm run format:check'
            }
        }

        stage('Build Docker Image') {
            script {
                // Runs on the agent node where docker/minikube hooks are accessible
                sh '''
                    eval $(minikube docker-env)
                    docker build -t development-platform:latest .
                '''
            }
        }

        stage('Deploy to Sandbox') {
            container('nodejs') {
                sh 'kubectl apply -f k8s/deployment.yaml'
            }
        }
    }
}