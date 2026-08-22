# Developer-Driven RBAC-Sandboxed Workspaces + Jenkins CI/CD on Minikube

> **Full-Stack Group Project Development Platform**
>
> A full-stack, enterprise-grade local DevOps and containerization platform designed to simulate secure multi-tenant workflows, automated CI/CD pipelines, and Kubernetes RBAC isolation — with browser-based developer workspaces powered by Coder.

---

## 🏗️ Architecture Overview

The platform is built on **four pillars**, each running in its own Kubernetes namespace inside a local Minikube cluster:

| Pillar | Namespace | Purpose |
| ------ | --------- | ------- |
| **Development** (GitHub) | — | Source control, collaboration, webhook triggers |
| **Workspace & Isolation** (Coder) | `coder` | Browser-based VS Code workspaces, PostgreSQL state, NGINX Ingress |
| **Sandbox** (RBAC) | `demo-app-sandbox` | Isolated application runtime with scoped ServiceAccounts & Roles |
| **CI/CD Automation** (Jenkins) | `jenkins` | Automated build, test, and deploy pipelines via Helm |

### How It All Connects

1. **Source Control (GitHub):** Manages the group project repository and fires webhook events on pushes to the `main` branch.
2. **Workspace Control Plane (Coder):** Deployed in the `coder` namespace via Helm, backed by a Bitnami PostgreSQL database and exposed through NGINX Ingress at `localhost:8080`. Provisions sandboxed workspace pods (`dev-environment-pod-a`) containing **code-server** (VS Code in Browser) and a terminal pre-loaded with `kubectl` and `helm`.
3. **RBAC Sandbox Boundary:** The `demo-app-sandbox` namespace enforces strict RBAC isolation — a `ServiceAccount` (`workspace-sa`) runs under a scoped `Role` (`namespace-admin`) bound via `RoleBinding` (`bind-sa-to-role`), allowing workspace pods to manage only resources within their own namespace.
4. **Automated CI/CD (Jenkins):** Deployed in the `jenkins` namespace via Helm with persistent volume for pipeline history. Uses dynamic Kubernetes agent `podTemplates` with multi-container configurations (Node.js runtime + build toolchains). On code push: containerizes the app, deploys via Service & Probes, and runs `helm install` into the sandbox.
5. **Local Deployment:** Integrates Minikube's local Docker daemon to build images directly and manage multi-replica workloads (`replicas: 2`) via Kubernetes Services.

### System Architecture Diagram

![Developer-Driven RBAC-Sandboxed Workspaces + Jenkins CI/CD on Minikube — Architecture Diagram](docs/architecture-diagram.png)

---

## 🛠️ Tech Stack

| Category                        | Technologies                                                      |
| ------------------------------- | ----------------------------------------------------------------- |
| **Orchestration & Infra**       | Kubernetes, Minikube (v1.30+)                                     |
| **Developer Workspaces**        | Coder (Helm), code-server (VS Code in Browser)                    |
| **Database**                    | PostgreSQL (Bitnami Helm chart)                                   |
| **Ingress**                     | NGINX Ingress Controller                                          |
| **CI/CD Server**                | Jenkins (Helm deployment with dynamic Pod Agents)                 |
| **Containerization**            | Docker & Docker daemon integration                                |
| **Package Management**          | Helm (chart creation, `helm upgrade --install`)                   |
| **Runtime & Quality Tools**     | Node.js 20, Express 5, ESLint 10, Prettier                       |
| **Security & Access**           | Kubernetes RBAC (ServiceAccount, Role, RoleBinding)               |
| **Source Control**              | GitHub (Webhooks)                                                 |

---

## 📁 Project Structure

```
development-platform/
├── src/
│   ├── app.js              # Express app — routes & middleware
│   ├── server.js            # HTTP server bootstrap (port 8082)
│   └── index.js             # Application entry point
├── tests/
│   └── app.test.js          # Node.js built-in test runner suite
├── k8s/
│   ├── sandbox-rbac.yaml    # Namespace, ServiceAccount, Role & RoleBinding
│   └── deployment.yaml      # Deployment (2 replicas) + NodePort Service
├── docs/
│   └── architecture-diagram.png
├── Dockerfile               # Node 20 Alpine production image
├── Jenkinsfile              # Declarative pipeline with podTemplate agents
├── compose.yaml             # Docker Compose for local development
├── eslint.config.js         # ESLint flat config with Prettier integration
├── package.json             # Scripts: start, dev, lint, lint:fix, format
├── .dockerignore
└── .gitignore
```

---

## 🚀 Step-by-Step Implementation Guide

This project is built **layer by layer** — from bare infrastructure up to automated deployments. Follow each step in order.

### Prerequisites

Make sure you have the following installed on your local machine (e.g., Windows MINGW64 environment):

- [Docker Desktop](https://www.docker.com/products/docker-desktop/) — installed and running
- [Minikube](https://minikube.sigs.k8s.io/docs/start/) (v1.30+)
- [kubectl](https://kubernetes.io/docs/tasks/tools/) — Kubernetes CLI
- [Helm](https://helm.sh/docs/intro/install/) — Kubernetes package manager
- [ngrok](https://ngrok.com/) — for exposing Jenkins webhooks externally

---

### Step 1: Set Up the Local Environment

Before deploying any tools, get the local Kubernetes cluster up and running with sufficient resources.

#### Start the Minikube Cluster

```bash
minikube start --cpus=4 --memory=8192
```

#### Enable Required Addons

```bash
minikube addons enable ingress
minikube addons enable ingress-dns
```

#### Point Docker to Minikube's Daemon

```bash
eval $(minikube docker-env)
```

> [!IMPORTANT]
> You must run `eval $(minikube docker-env)` in **every new terminal session** before building images. Without it, `docker build` pushes to your host daemon and the cluster won't find the image.

---

### Step 2: Deploy Coder (Developer Workspaces)

Set up the workspace control plane so developers can access VS Code via their browser.

#### 2.1 — Create the Coder Namespace

```bash
kubectl create namespace coder
```

#### 2.2 — Deploy PostgreSQL (Bitnami)

Coder requires a PostgreSQL database to store user states, workspace configurations, and template metadata.

```bash
helm repo add bitnami https://charts.bitnami.com/bitnami
helm repo update

helm install coder-db bitnami/postgresql \
  --namespace coder \
  --set auth.username=coder \
  --set auth.password=coder \
  --set auth.database=coder \
  --set primary.persistence.size=10Gi
```

#### 2.3 — Create the Database Connection Secret

```bash
kubectl create secret generic coder-db-url \
  --namespace coder \
  --from-literal=url="postgres://coder:coder@coder-db-postgresql.coder.svc.cluster.local:5432/coder?sslmode=disable"
```

#### 2.4 — Install Coder via Helm

```bash
helm repo add coder-v2 https://helm.coder.com/v2
helm repo update

helm install coder coder-v2/coder \
  --namespace coder \
  --set coder.env[0].name=CODER_PG_CONNECTION_URL \
  --set coder.env[0].valueFrom.secretKeyRef.name=coder-db-url \
  --set coder.env[0].valueFrom.secretKeyRef.key=url \
  --set coder.env[1].name=CODER_ACCESS_URL \
  --set coder.env[1].value="http://localhost:8080" \
  --set coder.ingress.enable=true \
  --set coder.ingress.host=localhost
```

#### 2.5 — Access the Coder Dashboard

Port-forward or access via NGINX Ingress:

```bash
kubectl port-forward svc/coder -n coder 8080:80
```

Open `http://localhost:8080` in your browser to access the Coder UI.

#### 2.6 — Workspace Pod Configuration

Coder provisions **Workspace Pods** (e.g., `dev-environment-pod-a`) inside the `demo-app-sandbox` namespace. Each workspace pod contains:

| Container | Purpose |
| --------- | ------- |
| **code-server** | VS Code in the browser — full IDE experience |
| **Terminal** | Pre-loaded with `kubectl` and `helm` for cluster operations |

> [!NOTE]
> Workspace pods are driven by Coder templates. The Coder control plane in the `coder` namespace provisions these pods into the `demo-app-sandbox` namespace, where they operate under the RBAC boundary defined in Step 3.

---

### Step 3: Configure the Security Sandbox (RBAC)

Protect the cluster by setting up restricted permissions so workspace pods can only manage resources in their own namespace.

#### 3.1 — Create the Application Namespace

```bash
kubectl create namespace demo-app-sandbox
```

#### 3.2 — Apply RBAC Manifests

The [`k8s/sandbox-rbac.yaml`](k8s/sandbox-rbac.yaml) file defines the full RBAC boundary:

```bash
kubectl apply -f k8s/sandbox-rbac.yaml
```

This creates:

| Resource | Name | Purpose |
| -------- | ---- | ------- |
| **ServiceAccount** | `workspace-sa` | Identity for workspace pods to authenticate against the API server |
| **Role** | `sandbox-developer` | Scoped permissions — manage pods, services, deployments, configmaps |
| **RoleBinding** | `bind-workspace-as` | Links the ServiceAccount to the Role within `demo-app-sandbox` |

#### RBAC Security Model

```
┌─────────────────────────────────────────────────────────────────────┐
│                    Namespace: demo-app-sandbox                      │
│                                                                     │
│  ┌───────────────────┐       ┌──────────────────────────────────┐   │
│  │  ServiceAccount    │       │  Role: sandbox-developer         │   │
│  │  workspace-sa      │◄─────▶│                                  │   │
│  └───────────────────┘       │  API Groups: "", "apps"           │   │
│         ▲                    │                                    │   │
│         │                    │  Resources:                        │   │
│    RoleBinding:              │   • pods      • services           │   │
│    bind-workspace-as         │   • deployments • configmaps       │   │
│                              │                                    │   │
│                              │  Verbs:                            │   │
│                              │   get, list, watch,                │   │
│                              │   create, update, delete           │   │
│                              └──────────────────────────────────┘   │
└─────────────────────────────────────────────────────────────────────┘
```

> [!NOTE]
> The `sandbox-developer` role grants permissions **only** within the `demo-app-sandbox` namespace. This prevents lateral movement across the cluster, enforcing tenant isolation.

---

### Step 4: Set Up Jenkins (CI/CD Automation)

Automate the build and deployment pipeline with Jenkins running inside the cluster.

#### 4.1 — Create the Jenkins Namespace

```bash
kubectl create namespace jenkins
```

#### 4.2 — Install Jenkins via Helm

```bash
helm repo add jenkins https://charts.jenkins.io
helm repo update

helm install jenkins jenkins/jenkins \
  --namespace jenkins \
  --set controller.serviceType=NodePort \
  --set persistence.enabled=true \
  --set persistence.size=10Gi
```

#### 4.3 — Retrieve the Admin Password

```bash
kubectl exec --namespace jenkins -it svc/jenkins -c jenkins -- \
  /bin/cat /run/secrets/additional/chart-admin-password && echo
```

#### 4.4 — Access the Jenkins Dashboard

```bash
kubectl port-forward svc/jenkins -n jenkins 8081:8080
```

Open `http://localhost:8081` in your browser and log in with:
- **Username:** `admin`
- **Password:** *(from the command above)*

#### 4.5 — Configure the Jenkins Pipeline Job

1. Create a new **Multibranch Pipeline** job in Jenkins
2. Add your GitHub repository as the source
3. Jenkins will automatically discover the [`Jenkinsfile`](Jenkinsfile) in the repo root

---

### Step 5: Write the Sample App & Jenkinsfile

Bring everything together with code and automation.

#### 5.1 — The Sample Application

The platform includes a Node.js/Express API with health checking:

```javascript
// src/app.js — Core application
app.get("/", (req, res) => {
  res.status(200).send("Hello from Development Platform Service");
});

app.get("/health", (req, res) => {
  res.status(200).json({
    status: "healthy",
    timestamp: new Date().toISOString(),
    uptime: process.uptime(),
  });
});
```

#### 5.2 — Dockerfile

The production image uses a minimal **Node 20 Alpine** base:

```dockerfile
FROM node:20-alpine AS base
WORKDIR /app
COPY package.json package-lock.json* ./
RUN npm install --omit=dev
COPY . .
USER node
EXPOSE 8082
ENV NODE_ENV=production
CMD ["npm", "start"]
```

#### 5.3 — Jenkinsfile Pipeline

The [`Jenkinsfile`](Jenkinsfile) defines a declarative pipeline using Kubernetes `podTemplate` agents:

```
┌─────────────────┐    ┌────────────────┐    ┌───────────────────────────┐    ┌─────────────────────┐    ┌──────────────────────┐
│   ① Checkout    │───▶│ ② Branch Check │───▶│ ③ Install & Quality Check │───▶│ ④ Build Docker Image│───▶│ ⑤ Deploy to Sandbox  │
│   (checkout scm)│    │  (main only)   │    │  npm install + lint + fmt │    │  (minikube daemon)  │    │  (kubectl apply)     │
└─────────────────┘    └────────────────┘    └───────────────────────────┘    └─────────────────────┘    └──────────────────────┘
```

| Stage                         | Container   | What It Does                                                                                    |
| ----------------------------- | ----------- | ----------------------------------------------------------------------------------------------- |
| **Checkout**                  | JNLP        | Pulls the latest commit via `checkout scm`                                                      |
| **Branch Check**              | JNLP        | Verifies the branch is `main`; skips pipeline otherwise                                         |
| **Install & Quality Checks**  | `nodejs`    | Runs `npm install`, `npm run lint:fix`, `npm run format`, `npm run lint`, `npm run format:check` |
| **Build Docker Image**        | JNLP        | Evaluates `minikube docker-env` and builds `development-platform:latest`                        |
| **Deploy to Sandbox**         | `nodejs`    | Applies `k8s/deployment.yaml` to roll out changes into the sandbox namespace                    |

#### 5.4 — Deploy the Application

```bash
# Point to Minikube's Docker daemon
eval $(minikube docker-env)

# Build the container image
docker build -t development-platform-app:latest .

# Apply Kubernetes manifests
kubectl apply -f k8s/deployment.yaml

# Rolling restart to pick up the new image
kubectl rollout restart deployment development-platform-app -n demo-app-sandbox
```

---

### Step 6: Configure GitHub Webhooks

Connect GitHub to Jenkins so pushes trigger the pipeline automatically.

#### 6.1 — Expose Jenkins via ngrok

```bash
ngrok http 8081
```

#### 6.2 — Add the Webhook in GitHub

1. Go to your GitHub repository → **Settings** → **Webhooks** → **Add webhook**
2. Set the **Payload URL** to:
   ```
   https://<your-ngrok-subdomain>.ngrok-free.dev/github-webhook/
   ```
3. Set **Content type** to `application/json`
4. Select **"Just the push event"**
5. Click **Add webhook**

Now every push to `main` will automatically trigger the full Jenkins pipeline.

---

## 🧪 Verifying Deployment

### Check Active Pods

```bash
kubectl get pods -n demo-app-sandbox
```

**Expected output:**

```
NAME                                         READY   STATUS    RESTARTS   AGE
development-platform-app-xxxxxxxxx-xxxxx     1/1     Running   0          16s
development-platform-app-xxxxxxxxx-xxxxx     1/1     Running   0          14s
```

### Check All Namespaces

```bash
kubectl get pods --all-namespaces
```

You should see pods running across `coder`, `jenkins`, and `demo-app-sandbox` namespaces.

### Access the Application Service

```bash
minikube service development-platform-app-service -n demo-app-sandbox
```

This opens the service URL in your default browser. The app responds on **port 8082**.

### API Endpoints

| Method | Path       | Response                                        |
| ------ | ---------- | ----------------------------------------------- |
| `GET`  | `/`        | `Hello from Development Platform Service`       |
| `GET`  | `/health`  | JSON health check with status, timestamp, uptime |

### Verify Health

```bash
curl http://<MINIKUBE_IP>:<NODE_PORT>/health
```

**Example response:**

```json
{
  "status": "healthy",
  "timestamp": "2026-08-22T11:00:00.000Z",
  "uptime": 42.567
}
```

---

## 🧑‍💻 Local Development

For rapid local development without Kubernetes:

```bash
# Install dependencies
npm install

# Start dev server with file watching
npm run dev

# Lint & format
npm run lint          # Strict lint check
npm run lint:fix      # Auto-fix lint issues
npm run format        # Format with Prettier
npm run format:check  # Verify formatting

# Run tests
node --test tests/
```

Or use Docker Compose:

```bash
docker compose up
```

This starts the Node.js server on `http://localhost:8082` with hot-reloading via volume mounts.

---

## 🐳 Deployment Spec Highlights

| Property | Value | Why |
| -------- | ----- | --- |
| **Replicas** | `2` | Ensures high availability within the sandbox |
| **Image Pull Policy** | `Never` | Forces Kubernetes to use the locally built image (no registry) |
| **Service Type** | `NodePort` | Exposes the app externally via Minikube |
| **Port** | `8082` | Application listen port |

---

## 💡 Lessons Learned & Highlights

- **Tool Isolation:** Managing multi-container Kubernetes `podTemplates` in Jenkins prevents tool conflicts and ensures clean, reproducible build steps.
- **Image Pull Policies:** Setting `imagePullPolicy: Never` is crucial when working with local Minikube registries to avoid `ImagePullBackOff` loops.
- **Security First:** Enforcing RBAC role boundaries early protects multi-tenant workspace environments from unauthorized cluster access.
- **Coder Workspaces:** Running code-server inside Kubernetes pods gives each developer an isolated, browser-based IDE with full terminal access to `kubectl` and `helm` — no local toolchain required.
- **Quality Gates:** Integrating ESLint + Prettier into the pipeline catches code quality issues before deployment, maintaining consistent standards.
- **Local Docker Daemon:** Using `eval $(minikube docker-env)` bridges the gap between host Docker builds and in-cluster image availability — no external registry needed.
- **Helm for Everything:** Using Helm charts for Coder, PostgreSQL, and Jenkins ensures reproducible, version-controlled infrastructure deployments.

---

## 📄 License

ISC

---

<p align="center">
  <b>Built with ❤️ for learning enterprise-grade DevOps workflows</b>
</p>
