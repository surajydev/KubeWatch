# KubeWatch – Complete Project Explanation (Viva Preparation)

> **Course:** INT334 – Enterprise Application Automation
> **How to use this file:** Read Part A first (the story of the project). Then go unit by unit (Part B). Each topic has: **Concept** (what it is) → **In my project** (exactly what we did, with real values) → **Show it** (what to open/run) → **Likely questions**. Part C has the demo numbers, problems we solved, and a large Q&A list.

---

## PART A – THE BIG PICTURE

### A1. The project in 30 seconds (say this first)

> "KubeWatch is a Kubernetes monitoring and alerting platform. I built a Spring Boot application, packaged it as a Docker image, and deployed it on a Kubernetes cluster created with Minikube. Prometheus collects metrics from the application and from the cluster, Grafana and my own web dashboard show them, and Alertmanager sends alerts when something goes wrong. Kubernetes keeps the app healthy on its own – it restarts failed containers, replaces deleted pods, scales out under load and updates the app with zero downtime. The whole monitoring stack is installed automatically with Helm."

### A2. The problem it solves
- An application running on Kubernetes has many moving parts (pods, nodes, containers). Without monitoring, you only find out about a problem when users complain.
- **Monitoring** answers: Is it up? How fast is it? How many errors? How much CPU/memory?
- **Alerting** tells a human automatically when a threshold is crossed.
- **Kubernetes automation** fixes many problems without a human (self-healing, autoscaling).

### A3. Architecture (draw this on the board if asked)

```
                         ┌──────────────── Minikube cluster (1 node) ─────────────────┐
                         │                                                             │
 Browser ──port-forward──┼─► Service "kubewatch-app" (ClusterIP :8080)                  │
 (localhost:8080)        │        │  load-balances                                     │
                         │        ├──► Pod 1  (Spring Boot app)  ──┐                   │
                         │        └──► Pod 2  (Spring Boot app)  ──┤ /actuator/prometheus
                         │              ▲  namespace: kubewatch    │                   │
                         │              │                          ▼                   │
                         │   HPA ◄── metrics-server        ServiceMonitor (tells       │
                         │   (2–5 pods)                     Prometheus what to scrape) │
                         │                                         │                   │
                         │   ┌──────────── namespace: monitoring ──▼────────────────┐  │
                         │   │ Prometheus ◄── node-exporter (node metrics)          │  │
                         │   │     │      ◄── kube-state-metrics (K8s objects)      │  │
                         │   │     │      ◄── kubelet/cAdvisor (pod CPU/memory)     │  │
                         │   │     ├──► Grafana (dashboards)                        │  │
                         │   │     └──► Alertmanager ──webhook──► back to the app   │  │
                         │   │  (all installed by ONE Helm chart + Prometheus Operator)│
                         │   └──────────────────────────────────────────────────────┘  │
                         └─────────────────────────────────────────────────────────────┘
```

**The 4 data flows (memorise these):**

| Flow | Path |
|------|------|
| App metrics | Spring Boot + Micrometer → `/actuator/prometheus` → ServiceMonitor → Prometheus → Grafana / KubeWatch dashboard |
| Cluster metrics | node-exporter (node) + kube-state-metrics (objects) + cAdvisor (containers) → Prometheus |
| Alerting | PrometheusRule (10 rules) → Prometheus evaluates every 15 s → Alertmanager → webhook `/api/alerts/webhook` in the app |
| Autoscaling | metrics-server → HPA → changes Deployment replicas (2 to 5) |

### A4. Technology stack and versions

| Component | Version / value | Role |
|-----------|-----------------|------|
| Java | 21 (Eclipse Temurin) | Language/runtime |
| Spring Boot | 3.2.5 | Application framework |
| Micrometer | (with Spring Boot) | Produces metrics in Prometheus format |
| Docker | Docker Desktop 29.x | Builds and runs containers |
| Minikube | Docker driver, Kubernetes v1.35.1 | Local single-node Kubernetes cluster |
| kubectl | – | Command-line tool to talk to the cluster |
| Helm | v4 | Package manager for Kubernetes |
| kube-prometheus-stack | chart 93.11.0 (operator v0.95.2) | Prometheus + Alertmanager + Grafana + exporters |
| Prometheus | v3.15.1 | Metrics database + alert rule engine |
| Alertmanager | v0.34.1 | Groups and sends alerts |
| Grafana | 13.3.2 | Dashboards |

### A5. What is in the repository (where to point when asked "show me the code")

| Path | What it is |
|------|------------|
| `app/src/main/java/com/kubewatch/controller/HomeController.java` | Main REST API + custom metrics (counters, timer) |
| `app/.../controller/DashboardController.java` + `service/DashboardService.java` | `/api/dashboard` – queries Prometheus with PromQL for the web dashboard |
| `app/.../controller/AlertWebhookController.java` | Receives alerts from Alertmanager |
| `app/.../controller/TrafficController.java` | Generates load-balanced traffic through the Service |
| `app/.../controller/ChaosController.java` | Demo fault injection: CPU load, break liveness, break readiness |
| `app/src/main/resources/application.yaml` | Actuator, metrics histogram, settings |
| `app/src/main/resources/static/index.html` | The KubeWatch web dashboard |
| `app/Dockerfile` | Multi-stage Docker build |
| `k8s/` | Kubernetes YAML: namespace, configmap, deployment, service, hpa |
| `helm/kubewatch-app/` | The same app as a Helm chart |
| `monitoring/values.yaml` | Configuration for the monitoring Helm chart |
| `monitoring/servicemonitor.yaml` | Tells Prometheus to scrape the app |
| `monitoring/prometheus-rules.yaml` | The 10 alert rules |
| `monitoring/grafana-dashboards/kubewatch-dashboard.json` | Grafana dashboard |
| `scripts/*.bat` | setup, port-forward, verify, demo, generate-traffic, cleanup, preload-images |

### A6. The application itself (what the app does)

| Endpoint | What it does |
|----------|-------------|
| `GET /` | The KubeWatch web dashboard |
| `GET /api/info`, `/api/health` | App name, version, pod name (hostname), uptime, JVM memory |
| `GET /api/metrics-demo` | Simulates 10–100 ms of work; counts in `kubewatch_requests_total` |
| `GET /api/error-demo` | Always returns HTTP 500; counts in `kubewatch_errors_total` |
| `GET /actuator/health/liveness`, `/readiness` | Used by Kubernetes probes |
| `GET /actuator/prometheus` | All metrics in Prometheus text format |
| `POST /api/alerts/webhook` | Alertmanager sends alerts here |
| `POST /api/traffic`, `/api/load`, `/api/chaos/*` | Demo tools (traffic, CPU load, failures) |

**Why the app is simple:** the subject is *automation and monitoring*, not business logic. The app exists to produce realistic signals (traffic, latency, errors, CPU) that we can monitor, alert on and scale.

---

## PART B – SYLLABUS, UNIT BY UNIT

Legend: ✅ = used in the project, 🟡 = partly used, 📘 = not used (know the concept; mention as future scope)

---

### UNIT I – Introduction to Kubernetes and Containerization

#### ✅ I.1 Containerization concepts
**Concept:** A container packages an application with everything it needs (runtime, libraries, config) so it runs the same everywhere. Unlike a virtual machine, containers share the host's OS kernel, so they are light (MBs, start in seconds). Isolation uses Linux **namespaces** (what a process can see) and **cgroups** (how much CPU/memory it can use).

| | Virtual Machine | Container |
|---|---|---|
| Includes | Full guest OS | Only app + libraries |
| Size | GBs | MBs |
| Start time | Minutes | Seconds |
| Isolation | Hypervisor | Kernel namespaces + cgroups |

**In my project:** The Spring Boot app runs as a container built from `app/Dockerfile`.

#### ✅ I.2 Tools for containerization (Docker, Podman)
**Concept:**
- **Docker:** most popular; uses a background daemon (`dockerd`). Image = template, container = running instance, registry = image store (Docker Hub, quay.io).
- **Podman:** Docker-compatible commands but **daemonless** and can run **rootless**. Same image format (OCI).
- Both build **OCI images**, which Kubernetes can run.

**In my project – the Dockerfile (multi-stage build):**
1. **Stage 1 (builder):** `eclipse-temurin:21-jdk-alpine` + Maven wrapper compiles the code into a JAR.
2. **Stage 2 (runtime):** `eclipse-temurin:21-jre-alpine` (only a JRE, smaller) copies just the JAR.
- Runs as a **non-root user** (`appuser`) – security best practice.
- `JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=60.0"` → Java heap = 60 % of the container's memory limit (container-aware JVM).
- `ARG/ENV APP_VERSION` → version baked into the image (1.0.0, 1.0.1 for the rollout demo).
- `HEALTHCHECK` for plain Docker; Kubernetes uses its own probes.
- The image is built **inside Minikube's Docker daemon** (`minikube docker-env`), so Kubernetes can use it without a registry. That's why the Deployment has `imagePullPolicy: Never`.

**Likely questions:**
- *Why multi-stage?* Final image has no JDK/Maven → smaller, faster to pull, fewer security vulnerabilities.
- *Image vs container?* Image is the read-only template; container is a running instance of it.
- *Docker vs Podman?* Podman has no daemon and runs rootless; commands are almost the same.

#### ✅ I.3 Overview of Kubernetes
**Concept:** Kubernetes (K8s) is a **container orchestrator**. You tell it the **desired state** in YAML ("I want 2 copies of this app"), and its **controllers** keep watching and fixing the **actual state** to match. This is called the **reconciliation loop** – the key idea behind self-healing.

What it gives: scheduling, self-healing, scaling, service discovery and load balancing, rolling updates and rollbacks, config and secret management.

#### ✅ I.4 Kubernetes architecture (Control Plane & Node components)

**Control plane (the "brain"):**
| Component | Job |
|-----------|-----|
| **kube-apiserver** | Front door of the cluster. Every `kubectl` command and every component talks to it (REST API). |
| **etcd** | Key-value database storing the whole cluster state (desired + current). |
| **kube-scheduler** | Picks which node a new pod should run on (based on resources, rules). |
| **kube-controller-manager** | Runs controllers (Deployment, ReplicaSet, Node, …) that keep actual state = desired state. |
| cloud-controller-manager | Talks to the cloud (load balancers, disks) – used in EKS, not in Minikube. |

**Node components (the "workers"):**
| Component | Job |
|-----------|-----|
| **kubelet** | Agent on each node: starts containers, runs **probes**, reports status. Also exposes **cAdvisor** container metrics. |
| **kube-proxy** | Implements **Services**: programs networking rules (iptables) so a Service IP load-balances to pods. |
| **Container runtime** | Actually runs containers (containerd, CRI-O, or Docker via cri-dockerd). |

**In my project:** Minikube runs a **single node that is both control plane and worker** (`kubectl get nodes` shows role `control-plane`). All these components run as pods in `kube-system`.

**How each demo uses the architecture (great answer!):**
- Deleting a pod → **ReplicaSet controller** (controller-manager) sees 1 instead of 2 → creates a pod → **scheduler** places it → **kubelet** starts it.
- Liveness failure → **kubelet** sees the probe fail → restarts the container.
- Service load balancing → **kube-proxy** rules.
- HPA → controller in **controller-manager** reads **metrics-server** and updates the Deployment through the **apiserver**.

#### ✅ I.5 Kubernetes objects – Pods, ReplicaSets, Deployments, Namespaces
| Object | What it is | In my project |
|--------|-----------|---------------|
| **Pod** | Smallest deployable unit; 1+ containers sharing network (IP) and storage. Pods are temporary. | Each `kubewatch-app-xxxxx` pod runs 1 container. |
| **ReplicaSet** | Keeps N identical pods running. | Created automatically by the Deployment; one per version (that's how rollback works). |
| **Deployment** | Manages ReplicaSets; adds rolling updates and rollback. | `k8s/deployment.yaml`, 2 replicas. |
| **Namespace** | Virtual cluster for grouping/isolating resources. | `kubewatch` (app) and `monitoring` (Prometheus stack). |
| Service, ConfigMap, HPA | (Units II–III) | `service.yaml`, `configmap.yaml`, `hpa.yaml` |

**Show it:** `kubectl get deploy,rs,pods,svc,hpa -n kubewatch` (screenshot 01).

#### ✅ I.6 kubeadm and Minikube – 📘 EKS (concept)
| | **Minikube** (used) | **kubeadm** | **Amazon EKS** |
|---|---|---|---|
| What | Local cluster on your laptop | Tool to build a real cluster on your own machines/VMs | Managed Kubernetes on AWS |
| Nodes | Usually 1 (runs in Docker/VM) | Many (1+ master, N workers) | Many (AWS manages control plane) |
| Control plane | Inside Minikube | You install & maintain | AWS runs it (high availability) |
| Setup | `minikube start` | `kubeadm init` + `kubeadm join` + network plugin | `eksctl create cluster` / AWS Console |
| Cost | Free | Your servers | Pay per hour + EC2 nodes |
| Use | Learning, development, demos | On-premise / self-managed production | Cloud production |

**Why Minikube for my project?** Free, runs on a laptop, full Kubernetes API – everything I built (manifests, Helm charts, monitoring) works the same on kubeadm or EKS clusters.

**Setting up Kubernetes using Minikube (what I did):**
```powershell
minikube start --driver=docker --cpus=4 --memory=6144
minikube addons enable metrics-server     # needed for HPA and kubectl top
kubectl config use-context minikube
```

#### ✅ I.7 Use of Kubernetes in industry
Microservices platforms, CI/CD with zero-downtime deploys, autoscaling for traffic spikes (e-commerce sales), multi-cloud portability, ML workloads. Companies like Spotify, Airbnb and Netflix run large Kubernetes estates. My project shows the same pattern at small scale: deploy → monitor → alert → self-heal → scale.

---

### UNIT II – Deployment and Configuration of Kubernetes

#### 📘 II.1 Installing Kubernetes with kubeadm (Master and Worker setup) – concept only
I used Minikube, but know these steps:
1. On all nodes: disable swap, install a container runtime (containerd), install `kubeadm`, `kubelet`, `kubectl`.
2. On the **master**: `kubeadm init --pod-network-cidr=10.244.0.0/16`
3. Copy the admin config: `mkdir ~/.kube && cp /etc/kubernetes/admin.conf ~/.kube/config`
4. Install a **CNI network plugin** (Calico or Flannel) so pods can talk across nodes.
5. On each **worker**: run the `kubeadm join <master-ip>:6443 --token … --discovery-token-ca-cert-hash …` command printed by `init`.
6. Check: `kubectl get nodes` → all `Ready`.

*If asked "why not kubeadm?"* → "kubeadm needs at least 2 machines/VMs. Minikube gives the same Kubernetes API on one laptop. My YAML, Helm charts and monitoring would work unchanged on a kubeadm cluster."

#### ✅ II.2 Configuring kubectl and context management
**Concept:** kubectl reads `~/.kube/config`, which holds **clusters**, **users** and **contexts** (cluster + user + namespace). Switching context switches which cluster you control.

**In my project:** My machine has two contexts: `minikube` and `docker-desktop`. `setup.bat` runs `kubectl config use-context minikube` so commands always go to the right cluster.
```powershell
kubectl config get-contexts
kubectl config current-context        # → minikube
kubectl config use-context minikube
```

#### ✅ II.3 Deploying applications using YAML manifests
**Every manifest has 4 parts:** `apiVersion`, `kind`, `metadata` (name, namespace, labels), `spec` (desired state).

**Walk through `k8s/deployment.yaml` (likely to be asked!):**
```yaml
spec:
  replicas: 2                       # desired number of pods
  selector: {matchLabels: {app: kubewatch-app}}   # which pods this Deployment owns
  strategy:
    rollingUpdate: {maxSurge: 1, maxUnavailable: 0}   # zero-downtime updates
  template:                          # the pod blueprint
    metadata: {labels: {app: kubewatch-app}}
    spec:
      containers:
        - image: kubewatch-app:1.0.0
          imagePullPolicy: Never     # image built inside Minikube
          envFrom: [configMapRef: kubewatch-config]     # config from ConfigMap
          env: POD_NAMESPACE from fieldRef (Downward API)
          resources: requests 250m CPU / 384Mi, limits 500m / 512Mi
          startupProbe / readinessProbe / livenessProbe
          lifecycle.preStop: sleep 5  # drain traffic before shutdown
```
Apply: `kubectl apply -f k8s/` (declarative – Kubernetes works out what changed).

**The three probes (very common question):**
| Probe | Endpoint | Settings | If it fails |
|-------|----------|----------|-------------|
| **Startup** | `/actuator/health/liveness` | wait 15 s, every 5 s, 20 failures allowed (~115 s) | Other probes wait until the app has started |
| **Readiness** | `/actuator/health/readiness` | every 5 s, 2 failures | Pod removed from the Service (no traffic), **not restarted** |
| **Liveness** | `/actuator/health/liveness` | every 10 s, 3 failures (~30 s) | kubelet **restarts the container** |

#### ✅ II.4 Labels, selectors and annotations
- **Labels:** key/value tags used to **select** objects. Ours: `app: kubewatch-app`.
- **Selectors:** find objects by label. The **Deployment** selects its pods, the **Service** sends traffic to pods with `app: kubewatch-app`, the **ServiceMonitor** selects the Service with the same label. *One label connects Deployment → Service → Prometheus.*
- **Annotations:** extra information, not used for selection. Ours: `kubernetes.io/change-cause: "Rolling update to kubewatch-app:1.0.1"` – shown in `kubectl rollout history`.

#### 📘 II.5 EKS cluster setup (Console and CLI) – concept only
- **CLI:** `eksctl create cluster --name kubewatch --region ap-south-1 --nodes 2 --node-type t3.medium` then `aws eks update-kubeconfig --name kubewatch --region ap-south-1` (adds a new kubectl context).
- **Console:** EKS → Create cluster (IAM role, VPC/subnets) → Add node group (EC2 instances).
- AWS runs the control plane; you pay for the cluster + EC2 nodes.
- *My project on EKS:* the same `kubectl apply -f k8s/` and `helm install` commands; the image would go to **Amazon ECR** instead of `imagePullPolicy: Never`; the Service could be `type: LoadBalancer` for a public URL.

#### ✅ II.6 Managing Kubernetes clusters
What I used: `kubectl get / describe / logs / events / exec / top / scale / rollout`, `minikube start/stop/status`, `helm list/upgrade/uninstall`, plus my scripts (`setup.bat`, `verify.bat`, `cleanup.bat`).

#### 📘 II.7 Role-Based Access Control (RBAC) – concept (used internally by the stack)
- **Role / ClusterRole:** a set of permissions (verbs like get, list, watch on resources like pods).
- **RoleBinding / ClusterRoleBinding:** gives a Role to a user or **ServiceAccount**.
- Role = namespace-scoped; ClusterRole = whole cluster.
- **In my project:** I didn't write my own RBAC, but the Helm chart **created RBAC for Prometheus, kube-state-metrics and the Operator** – Prometheus needs a ClusterRole to *list/watch pods and endpoints* for service discovery. Show: `kubectl get clusterrole | findstr monitoring`.

#### 🟡 II.8 Secrets and ConfigMaps management
| | ConfigMap ✅ | Secret 📘 |
|---|---|---|
| For | Non-sensitive config | Passwords, tokens, keys |
| Storage | Plain text | base64-encoded (encrypted at rest if enabled) |
| Use | env vars or mounted files | env vars or mounted files |

**In my project:** `kubewatch-config` ConfigMap holds `PROMETHEUS_URL`, `SERVICE_URL`, `CHAOS_ENABLED`, `MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE`, injected with `envFrom`. Spring Boot maps them to its settings. A second ConfigMap holds the Grafana dashboard JSON.
**Honest point:** the Grafana admin password is in `values.yaml` (fine for a demo); in production it should be a **Secret** (future scope).

---

### UNIT III – Kubernetes Networking and Scaling

#### ✅ III.1 Services (ClusterIP, NodePort, LoadBalancer)
**Why Services:** pod IPs change every time a pod is recreated. A Service gives a **stable name and IP** and **load-balances** across all ready pods matching its selector.

| Type | Reachable from | Use |
|------|---------------|-----|
| **ClusterIP** ✅ (default) | Inside the cluster only | Internal communication – **we use this** |
| NodePort 📘 | `<NodeIP>:30000-32767` | Simple external access |
| LoadBalancer 📘 | Cloud load balancer public IP | Production external access (e.g. AWS ELB/NLB on EKS) |

**In my project:** `kubewatch-app` Service, ClusterIP, port 8080 → container port `http`. DNS name: `kubewatch-app.kubewatch.svc.cluster.local`. For the laptop browser I use `kubectl port-forward`.
**Proof of load balancing:** "Send traffic" sends 100 requests through the Service from inside the cluster → split **47 / 53** across the two pods (screenshot 10).
*Why not just port-forward?* `kubectl port-forward svc/...` connects to **one pod** only, so it doesn't show load balancing. That's why the traffic generator calls the Service's DNS name from inside the cluster.

#### 📘 III.2 Ingress controllers and Ingress rules – concept
- **Ingress:** HTTP/HTTPS routing rules (by host name or path) from outside into Services, e.g. `kubewatch.example.com/` → app, `/grafana` → Grafana. Also does **TLS termination**.
- **Ingress controller:** the actual proxy that implements the rules (NGINX Ingress, Traefik, AWS Load Balancer Controller on EKS).
- Minikube: `minikube addons enable ingress`.
- *Future scope in my project:* replace port-forward with one Ingress + TLS for the app, Grafana and Prometheus.

#### 🟡 III.3 Storage – PV, PVC, StorageClass
- **PersistentVolume (PV):** a piece of storage in the cluster.
- **PersistentVolumeClaim (PVC):** a pod's request for storage ("I need 10Gi").
- **StorageClass:** creates PVs automatically on demand (dynamic provisioning; e.g. AWS EBS on EKS, `standard` hostPath in Minikube).
- **In my project:** my app is **stateless** (no storage needed – best practice). Prometheus uses `emptyDir` (`storageSpec: {}`), so metrics are lost if its pod is recreated. Acceptable for a demo; in production I'd add a PVC through `storageSpec.volumeClaimTemplate` (future scope).

#### ✅ III.4 Horizontal Pod Autoscaling – 📘 Vertical (concept)
**HPA (used):** adds/removes **pods** based on metrics.
- Formula: `desiredReplicas = ceil(currentReplicas × currentUtilization / targetUtilization)`
- **My config (`k8s/hpa.yaml`):** min 2, max 5, target **70 % of the CPU request**; scale-up needs **60 s** of sustained load; scale-down waits **60 s**.
- **Result:** CPU load on one pod → 101 % / 70 % → **2 → 3 replicas** in ~2 minutes (screenshot 11).
- **Why CPU only, not memory?** Java keeps its heap after load ends, so memory never drops and a memory-based HPA would scale out and never scale back in. (The old config did this – the app sat at 5 pods while idle.)
- **Why a 60 s scale-up window?** A JVM uses lots of CPU in its first minute (class loading, JIT). Without the window, the HPA scaled to 5 pods right after every start-up.
- Needs **metrics-server** (`minikube addons enable metrics-server`).

**VPA (concept):** changes the **requests/limits** of pods (makes pods bigger) instead of adding pods. Don't combine VPA and HPA on the same CPU metric.

#### ✅ III.5 Resource requests and limits
- **Request:** guaranteed amount; the **scheduler** uses it to place pods. The HPA percentage is relative to the request.
- **Limit:** maximum. Over the CPU limit → throttled. Over the memory limit → container **OOMKilled**.
- **Mine:** requests `250m` CPU (0.25 core) / `384Mi`; limits `500m` / `512Mi`.
- **QoS class:** requests < limits → **Burstable**. (Guaranteed = requests equal limits; BestEffort = none set.)
- JVM heap = 60 % of the 512Mi limit (≈ 307 MB), leaving room for non-heap memory.

#### 📘 III.6 Load balancing in EKS – concept
Service `type: LoadBalancer` → AWS creates a **Classic/Network Load Balancer**. With the **AWS Load Balancer Controller**, an Ingress creates an **Application Load Balancer (ALB)**. Inside the cluster, kube-proxy still balances between pods (as in my project).

#### ✅ III.7 Helm overview and chart management
**Concept:** Helm = package manager for Kubernetes.
- **Chart:** package of templated YAML (`Chart.yaml`, `values.yaml`, `templates/`).
- **values.yaml:** settings that fill the templates.
- **Release:** an installed instance of a chart, with **revisions** → `helm upgrade` and `helm rollback`.
- **Repository:** where charts are published.

**In my project – two uses:**
1. **Monitoring stack:** `helm upgrade --install monitoring kube-prometheus-stack --version 93.11.0 -n monitoring -f monitoring/values.yaml` installs about 30 Kubernetes objects (Prometheus, Alertmanager, Grafana, exporters, CRDs, RBAC, default rules and dashboards) in one command. Release is at revision 2 (I upgraded it to fix alert routing).
2. **My own chart** `helm/kubewatch-app/`: templates for Deployment, Service, HPA, ConfigMap, ServiceMonitor, Namespace. Includes a `checksum/config` annotation so pods restart automatically when the ConfigMap changes.
```powershell
helm list -n monitoring
helm upgrade monitoring <chart> -n monitoring -f monitoring/values.yaml
helm rollback monitoring 1 -n monitoring
helm template / helm lint helm/kubewatch-app
```

#### ✅ III.8 Best practices for production-ready deployments (what I applied)
| Best practice | Applied? |
|---------------|----------|
| Resource requests and limits | ✅ |
| Startup, readiness and liveness probes | ✅ |
| Multiple replicas + autoscaling | ✅ 2–5 pods |
| Zero-downtime rolling updates (`maxUnavailable: 0`) | ✅ |
| Graceful shutdown (`preStop` + Spring graceful shutdown) | ✅ |
| Non-root container, small runtime image | ✅ |
| Config outside the image (ConfigMap) | ✅ |
| Namespaces for separation | ✅ |
| Pinned versions (chart 93.11.0, image tags) | ✅ |
| Monitoring and alerting | ✅ |
| Secrets for credentials, RBAC, NetworkPolicies, PodDisruptionBudget, Ingress+TLS, persistent storage | 📘 future scope |

---

### UNIT IV – Introduction to Prometheus and Grafana

#### ✅ IV.1 Monitoring in Kubernetes environments
- **Three pillars of observability:** **metrics** (numbers over time – this project), **logs** (text events – `kubectl logs`), **traces** (a request's path across services – future: OpenTelemetry).
- **Why it's harder in K8s:** pods are temporary, IPs change, many layers (node → pod → container → app). So we need **automatic service discovery**, not fixed IP lists.
- **Golden signals:** latency, traffic, errors, saturation – my dashboard shows all four (p95 latency, req/s, 5xx %, CPU/memory).

#### ✅ IV.2 Prometheus – architecture, features, installation
**Architecture:**
- **Pull model:** Prometheus **scrapes** (HTTP GET) `/metrics` endpoints every N seconds.
- **TSDB:** built-in time-series database (metric name + labels + timestamp + value).
- **Service discovery:** finds targets automatically (Kubernetes API).
- **Rule engine:** recording rules + **alerting rules**.
- **Alertmanager:** separate component that sends notifications.
- **Exporters:** convert other systems' stats into Prometheus format (node-exporter, kube-state-metrics).
- **PromQL** query language; HTTP API used by Grafana and by my dashboard.

**Features:** multi-dimensional data with labels, no external database needed, powerful queries, pull-based, huge ecosystem.

**Installation (mine):** via Helm chart kube-prometheus-stack (see III.7). Settings in `monitoring/values.yaml`: `scrapeInterval: 15s`, `evaluationInterval: 15s`, `retention: 2d`, CPU/memory limits, and discovery of ServiceMonitors/rules in **all namespaces**.

#### ✅ IV.3 Configuring Prometheus in Kubernetes – the Operator and CRDs
- **Operator pattern:** a controller that manages a complex app using **Custom Resources (CRDs)**. The **Prometheus Operator** watches CRDs and generates Prometheus configuration automatically.
- CRDs used:
  - `Prometheus`, `Alertmanager` – created by the chart.
  - **`ServiceMonitor`** (mine: `monitoring/servicemonitor.yaml`) – "scrape the Service with label `app: kubewatch-app`, port `http`, path `/actuator/prometheus`, every 15 s".
  - **`PrometheusRule`** (mine: `monitoring/prometheus-rules.yaml`) – the 10 alert rules.
- **Benefit:** I never edited `prometheus.yml` by hand. Apply a ServiceMonitor → the Operator updates Prometheus → the target appears.
- **Important setting:** `serviceMonitorSelectorNilUsesHelmValues: false` – otherwise Prometheus only picks up ServiceMonitors labelled `release: monitoring`.

#### ✅ IV.4 Metrics collection and service discovery
**Service discovery chain:** ServiceMonitor → selects Service by label → Prometheus reads the Service's **Endpoints** from the Kubernetes API → scrapes **each pod IP**. It automatically adds labels `namespace`, `pod`, `service`, `container`, `job`. When pods are added (HPA) or replaced, Prometheus follows automatically.

**Metric types (know all four):**
| Type | Meaning | Example in my project |
|------|---------|----------------------|
| **Counter** | Only goes up (resets on restart). Use with `rate()`. | `kubewatch_requests_total`, `kubewatch_errors_total`, `kubewatch_alert_notifications_total` |
| **Gauge** | Goes up and down | `jvm_memory_used_bytes`, `process_cpu_usage` |
| **Histogram** | Counts values in buckets → percentiles calculated in Prometheus | `http_server_requests_seconds_bucket` (latency) |
| Summary | Percentiles calculated in the app (can't be combined across pods) | – |

**Where metrics come from:**
| Source | Metrics |
|--------|---------|
| App (Micrometer, `/actuator/prometheus`) | HTTP requests, latency histogram, JVM memory/GC/threads, custom counters |
| node-exporter (DaemonSet) | Node CPU, memory, disk, network |
| kube-state-metrics | Pod status, restarts, readiness, replica counts, HPA state, resource requests/limits |
| kubelet / cAdvisor | Pod/container CPU and memory usage |

**Show it:** Prometheus → Status → Target health → `serviceMonitor/kubewatch/kubewatch-app-monitor/0` **2/2 UP** (screenshot 03).

#### ✅ IV.5 Grafana – installation, features, configuration
- **Grafana** = visualisation tool; connects to data sources (Prometheus, Loki, CloudWatch…) and shows dashboards with panels.
- **Installed** as part of kube-prometheus-stack. Login `admin / kubewatch-admin`.
- **Data source:** Prometheus, added automatically (uid `prometheus`) – that's "connecting Grafana with Prometheus".
- **Dashboard provisioning:** the Grafana **sidecar** container watches for ConfigMaps labelled `grafana_dashboard=1` and loads them. `setup.bat` creates that ConfigMap from `kubewatch-dashboard.json`. Grafana opens on this dashboard as its home page.

#### ✅ IV.6 Building dashboards for cluster and application monitoring
**My Grafana dashboard (`kubewatch-dashboard.json`), 4 rows:**
1. **Application Health:** app status (UP/DOWN per pod), running pods, pod restarts (1 h), error rate %.
2. **HTTP Metrics:** request rate per URI, p95 latency, 4xx/5xx responses, custom counters.
3. **JVM Metrics:** heap and non-heap memory per pod.
4. **Kubernetes Resources:** pod CPU and memory usage.

Plus the chart's **built-in dashboards** (e.g. *Node Exporter / Nodes*, screenshot 09) and my **own web dashboard** at `localhost:8080`, which uses the Prometheus HTTP API directly.

---

### UNIT V – Advanced Monitoring and Visualization

#### ✅ V.1 PromQL (Prometheus Query Language)
**Building blocks:**
| Syntax | Meaning |
|--------|---------|
| `metric{label="x"}` | Selector (filter by labels). `=~` regex match, `!~` regex not-match |
| `[5m]` | Range vector (last 5 minutes of samples) |
| `rate(counter[5m])` | Per-second increase of a counter |
| `increase(counter[1h])` | Total increase over the window |
| `sum by (pod)(...)` | Aggregate, keep the `pod` label |
| `histogram_quantile(0.95, ...)` | 95th percentile from histogram buckets |
| `or vector(0)` | Return 0 when nothing exists |

**My real queries (explain one or two):**
```promql
# Request rate per pod (business traffic only – excludes probes/scrapes)
sum by (pod) (rate(http_server_requests_seconds_count{application="kubewatch-app", uri!~"/actuator.*"}[1m]))

# Error ratio (used by the HighErrorRate alert, > 0.1 = 10 %)
sum(rate(http_server_requests_seconds_count{status=~"5..", uri!~"/actuator.*"}[5m]))
  / sum(rate(http_server_requests_seconds_count{uri!~"/actuator.*"}[5m]))

# p95 latency
histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket{uri!~"/actuator.*"}[5m])))

# App down – works even when there are 0 pods
(sum(up{job="kubewatch-app"}) or vector(0)) == 0

# Pod CPU (pod-level cAdvisor series, container="")
sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="kubewatch", pod=~"kubewatch-app-.*", container=""}[2m]))
```
**Why exclude `/actuator.*`?** Health probes and Prometheus scrapes are also HTTP requests; counting them would hide real errors (they're always 200).

#### ✅ V.2 Alertmanager setup and alerting rules
**Alert rule anatomy (`PrometheusRule`):**
```yaml
- alert: KubeWatchAppHighErrorRate
  expr: <error ratio> > 0.1        # condition
  for: 2m                          # must stay true 2 min (avoids flapping)
  labels: {severity: warning}
  annotations: {summary: ..., description: ...}
```
**Alert states:** `inactive` → `pending` (condition true, waiting for `for`) → `firing` (sent to Alertmanager) → resolved.

**My 10 rules:**
| Alert | Fires when | Severity |
|-------|-----------|----------|
| KubeWatchAppDown | no instance scrapeable for 1 min (also at 0 pods) | critical |
| KubeWatchAppHighErrorRate | > 10 % 5xx for 2 min | warning |
| KubeWatchHighLatency | p95 > 500 ms for 5 min | warning |
| KubeWatchHighCPU | > 80 % of CPU limits for 5 min | warning |
| KubeWatchHighMemory | > 85 % of memory limits for 5 min | warning |
| KubeWatchJVMHeapHigh | heap > 90 % for 5 min | warning |
| KubeWatchPodRestarted | any container restart in 10 min | warning |
| KubeWatchPodCrashLooping | ≥ 3 restarts in 30 min | critical |
| KubeWatchPodNotReady | running but not ready for 2 min | warning |
| KubeWatchReplicasMismatch | available ≠ desired replicas for 3 min | warning |

**Alertmanager (configured in `monitoring/values.yaml`):**
- **Grouping:** `group_by: [alertname, namespace]`, `group_wait 10s`, `group_interval 1m`, `repeat_interval 1h`.
- **Routing:** default receiver = app webhook `http://kubewatch-app.kubewatch.svc.cluster.local:8080/api/alerts/webhook`; critical alerts sent faster (`group_wait 5s`); `Watchdog` (always-firing heartbeat) → `null`.
- **Inhibition:** a critical alert suppresses the matching warning; while `KubeWatchAppDown` fires, the app's other alerts are suppressed.
- **AppDown → `null` receiver:** a down app can't receive its own outage alert (it would only cause "failed to send" errors). In production this route would go to email, Slack or a pager.
- **Receivers available in Alertmanager:** email, Slack, PagerDuty, webhook, Microsoft Teams, etc.

**Show it:** inject errors → Prometheus Alerts: *pending* → *firing* (screenshot 06) → Alertmanager (screenshot 07) → app log `ALERT FIRING` (screenshot 15).

#### ✅ V.3 Monitoring node, pod and container metrics
| Level | Exporter | Example |
|-------|----------|---------|
| Node | node-exporter | `node_cpu_seconds_total`, `node_memory_MemAvailable_bytes` |
| Pod / K8s objects | kube-state-metrics | `kube_pod_status_ready`, `kube_pod_container_status_restarts_total`, `kube_horizontalpodautoscaler_status_current_replicas` |
| Container usage | kubelet cAdvisor | `container_cpu_usage_seconds_total`, `container_memory_working_set_bytes` |

**Interesting finding:** on Minikube's Docker driver, cAdvisor only reports **pod-level** series (`container=""`), not per-container. Queries filtering `container="kubewatch-app"` returned nothing, so I switched to pod-level series – they exist on every Kubernetes setup. (The chart's built-in "Compute Resources" dashboards show "No data" on Minikube for this reason.)

#### 📘 V.4 Integrating Prometheus and Grafana in EKS – concept
Same Helm chart on an EKS cluster (`helm install` after `aws eks update-kubeconfig`). Add a **PVC with the EBS CSI driver** for Prometheus storage, expose Grafana with an **ALB Ingress**, or use **Amazon Managed Service for Prometheus** + **Amazon Managed Grafana**.

#### ✅ V.5 Dashboards for CPU, memory and network usage
CPU and memory: my Grafana dashboard + KubeWatch dashboard. Network: the *Node Exporter / Nodes* dashboard (network received/transmitted).

#### 🟡 V.6 Configuring data sources and variables
- **Data source:** Prometheus, auto-provisioned ✅.
- **Variables:** dropdowns that change queries (`$namespace`, `$pod`). The built-in dashboards use them (`namespace = kubewatch` in screenshot 09's sibling dashboards). My own dashboard uses fixed queries – adding a `$pod` variable is easy future work.

#### ✅ V.7 Visualization best practices (applied in my dashboards)
- Right panel type: **stat** for current values, **time series** for trends.
- **Instant queries** for stat panels (show "now", not "anything in the last 30 min" – I fixed a bug where 4 pods showed UP for 2 pods).
- Units on every axis (req/s, ms, MiB, %), thresholds/colours (green/yellow/red).
- Golden signals at the top, details below; group by row.
- Exclude noise (probe traffic); show limits as reference lines (CPU/memory charts).
- One unit per axis (no dual axes).

#### ✅ V.8 Industry case studies on cloud-native monitoring
Prometheus was created at **SoundCloud** and is a **CNCF graduated project** (second after Kubernetes). Grafana + Prometheus is the de facto standard stack; cloud providers offer managed versions (Amazon Managed Prometheus/Grafana, Google Managed Prometheus).

---

### UNIT VI – Automation and Future Trends

#### ✅ VI.1 Automating Prometheus and Grafana setup with Helm charts and Operators
- **Helm** installs everything with one command and versioned values (`monitoring/values.yaml`).
- **Operator** turns my ServiceMonitor and PrometheusRule YAML into Prometheus config automatically.
- **Grafana sidecar** loads dashboards from ConfigMaps (dashboards as code).
- **My scripts:** `setup.bat` (whole setup, stops on errors, removes failed installs, pre-loads images), `verify.bat` (19 PASS/FAIL checks), `port-forward.bat` (auto-reconnect), `demo.bat` (all scenarios), `cleanup.bat`.

#### 🟡 VI.2 Securing monitoring tools (TLS, authentication, authorization)
- **Have:** Grafana login (admin user); kubelet scraped over HTTPS (port 10250); ClusterIP Services (not exposed publicly – only via port-forward); non-root containers; demo endpoints can be switched off with `CHAOS_ENABLED=false`.
- **Production additions (future):** Ingress with **TLS** certificates (cert-manager), Grafana **SSO/OAuth** and roles (Viewer/Editor/Admin), passwords in **Secrets**, **RBAC** least privilege, **NetworkPolicies** so only Prometheus can scrape, basic auth on Prometheus/Alertmanager.

#### ✅ VI.3 Backup and restore of Grafana dashboards
- My dashboard is stored as **JSON in Git** (`monitoring/grafana-dashboards/kubewatch-dashboard.json`) and loaded from a ConfigMap → a deleted dashboard comes back automatically; restore = re-apply the ConfigMap. This is "dashboards as code" – the best backup.
- Other methods: Grafana UI → Export JSON / Import; Grafana HTTP API (`/api/dashboards/uid/...`); back up Grafana's database (or its PVC).

#### ✅ VI.4 Managing data retention in Prometheus
- `retention: 2d` in `values.yaml` – data older than 2 days is deleted automatically. Can also limit by size (`retentionSize`).
- Trade-off: longer retention = more disk and memory.
- Long-term storage options: Thanos, Cortex/Mimir, remote_write to a managed service.

#### ✅ VI.5 Troubleshooting and optimization (real problems I solved)
See **Part C2** – each one is a good viva story.
Useful commands: `kubectl describe pod`, `kubectl get events`, `kubectl logs`, Prometheus *Target health* page, `amtool config routes test` (tested my Alertmanager routing), `helm status`.

#### 📘 VI.6 Future trends – OpenTelemetry, Grafana Loki, AWS CloudWatch, end-to-end pipeline
- **OpenTelemetry (OTel):** vendor-neutral standard for **metrics, logs and traces**. Would add distributed tracing to my app (a Java agent).
- **Grafana Loki:** log storage "like Prometheus, but for logs" (indexes labels only); Promtail/Alloy ships pod logs; view logs next to metrics in Grafana.
- **AWS CloudWatch:** AWS monitoring; Container Insights for EKS; Grafana can use CloudWatch as a data source.
- **End-to-end pipeline for Kubernetes/EKS:** app instrumentation (Micrometer/OTel) → collection (Prometheus, OTel Collector) → storage (TSDB, Loki, Tempo) → visualisation (Grafana) → alerting (Alertmanager) → automated response (HPA, self-healing). **My project implements the metrics part of this pipeline end to end.**

---

### Practical list – what my project covers

| # | Experiment | Covered? |
|---|-----------|----------|
| 1 | Install Kubernetes using Minikube and deploy a sample app | ✅ Fully |
| 2 | Kubernetes cluster with kubeadm (master + worker) | 📘 Concept only (single laptop) |
| 3 | Deploy and manage an EKS cluster | 📘 Concept only (paid cloud) – future scope |
| 4 | Deployments, Services and Ingress | ✅ Deployments + Services; 📘 Ingress future scope |
| 5 | Persistent Volumes and Autoscaling | ✅ Autoscaling (HPA); 🟡 PV concept (Prometheus uses emptyDir) |
| 6 | Install and configure Prometheus on Kubernetes | ✅ Fully |
| 7 | Integrate Grafana with Prometheus | ✅ Fully |
| 8 | Grafana dashboards for monitoring | ✅ (on Minikube; same dashboards work on EKS) |
| 9 | Prometheus Alertmanager for notifications | ✅ Fully (webhook receiver) |
| 10 | Automate monitoring setup with Helm charts | ✅ Fully |
| 11 | Case study: full monitoring stack with Prometheus and Grafana | ✅ This whole project |

---

## PART C – DEMO, RESULTS AND VIVA

### C1. Verified results (measured on my cluster – quote these)
| Scenario | What I did | Result |
|----------|-----------|--------|
| Load balancing | 100 requests through the Service | Split **47 / 53** across 2 pods |
| Error alert | 5xx errors spread over 90 s | Pending in ~45 s, **firing ~2.5 min**, delivered to webhook |
| Autoscaling | CPU load on one pod (hits its 500m limit) | HPA **101 % / 70 % → 3 replicas** in ~2 min 13 s |
| Self-healing | Deleted a pod | Replacement **Running in ~20 s** |
| Liveness failure | Probe returns 503 | **Container restarted** (count 2 → 3), alert fired |
| Rolling update | 1.0.0 → 1.0.1 | **41 s**, never fewer than 2 pods available |
| Rollback | `kubectl rollout undo` | Back to 1.0.0 |
| Total outage | Scaled to 0 | **KubeWatchAppDown (critical)** firing in ~100 s |

### C2. Problems I found and solved (shows real understanding)
1. **p95 latency panel was empty.** Spring Boot doesn't publish histogram buckets by default → enabled `percentiles-histogram` for `http.server.requests` in `application.yaml`.
2. **AppDown alert could never fire on a full outage.** At 0 pods there are no targets, so `up == 0` returns *nothing*. Fixed with `(sum(up) or vector(0)) == 0`.
3. **HPA scaled to 5 pods while idle.** Memory target (JVM never frees heap) + tiny 100m CPU request (JVM start-up looked like 360 % CPU). Fixed: CPU-only HPA, 250m request, 60 s scale-up stabilisation.
4. **CPU/memory charts empty on Minikube.** cAdvisor had no per-container series → used pod-level series (`container=""`).
5. **A single burst of errors didn't trigger the alert.** A counter series is created at its first value, and `rate()` ignores that first jump → spread the errors over 90 s so the counter rises across several scrapes.
6. **Alertmanager "failed to send" critical alert.** It tried to deliver AppDown to the app that was down → routed AppDown to `null` and added an inhibit rule.
7. **JAVA_OPTS was ignored.** The Dockerfile's `ENTRYPOINT` never used it → switched to `JAVA_TOOL_OPTIONS` (read by the JVM automatically).
8. **Fake dashboard.** The original HTML dashboard was hard-coded "demo data" → replaced with a live dashboard querying Prometheus.
9. **Laptop crashed / Docker kept failing.** C: drive full → Windows couldn't grow its page file → out of memory → capped Docker's VM at 6 GB (`.wslconfig`) and identified the full disk.

### C3. Viva questions and answers

**Basics**
1. **What is Kubernetes?** A container orchestrator that keeps the desired state you declare in YAML, with self-healing, scaling, service discovery and rolling updates.
2. **Pod vs container?** A pod is a wrapper around one or more containers sharing an IP and storage; Kubernetes schedules pods, not containers.
3. **Deployment vs ReplicaSet?** ReplicaSet keeps N pods; Deployment manages ReplicaSets and adds rolling updates and rollbacks (one ReplicaSet per version).
4. **What does the scheduler do?** Chooses a node for each new pod, based on resource requests and constraints.
5. **What is etcd?** The key-value database that stores all cluster state.
6. **What does kubelet do?** Runs on every node; starts containers, runs probes, reports status.
7. **What does kube-proxy do?** Implements Services by setting up load-balancing rules to pod IPs.
8. **Why namespaces?** To group and isolate resources – I separate the app (`kubewatch`) from monitoring (`monitoring`).
9. **Why Minikube and not kubeadm/EKS?** Free and runs on a laptop with the full Kubernetes API; my manifests and charts work unchanged on kubeadm or EKS.

**Deployment & config**
10. **Explain the three probes.** Startup waits for the app to start; readiness controls traffic; liveness restarts the container.
11. **Readiness fail vs liveness fail?** Readiness: removed from the Service, not restarted. Liveness: container restarted.
12. **ConfigMap vs Secret?** ConfigMap for normal config, Secret for sensitive data (base64, can be encrypted at rest).
13. **How does the Service find the pods?** Label selector `app: kubewatch-app`.
14. **What is an annotation used for here?** `change-cause` shown in `kubectl rollout history`.
15. **What is RBAC?** Roles define permissions; RoleBindings assign them to users/ServiceAccounts. Prometheus uses a ClusterRole to discover pods.

**Networking & scaling**
16. **ClusterIP vs NodePort vs LoadBalancer?** Internal only / node port 30000–32767 / cloud load balancer.
17. **Why port-forward?** ClusterIP isn't reachable from my laptop; port-forward tunnels to it. In production: Ingress or LoadBalancer.
18. **What is Ingress?** HTTP routing rules by host/path into Services, implemented by an Ingress controller; also TLS termination.
19. **How does HPA calculate replicas?** `ceil(current × currentUtil / targetUtil)`, utilisation measured against the CPU request.
20. **HPA vs VPA?** HPA adds pods; VPA resizes pod requests/limits.
21. **Request vs limit?** Request = guaranteed, used for scheduling; limit = maximum (CPU throttled, memory OOMKilled).
22. **What QoS class are your pods?** Burstable (requests < limits).
23. **How is a rolling update zero-downtime?** `maxSurge 1, maxUnavailable 0`: a new pod must pass readiness before an old pod is removed; `preStop` + graceful shutdown drain requests.
24. **How does rollback work?** The old ReplicaSet is kept; `kubectl rollout undo` scales it back up.
25. **PV vs PVC vs StorageClass?** Storage / request for storage / automatic provisioning of storage.

**Helm**
26. **What is Helm?** Kubernetes package manager: charts (templates + values), releases with revisions, upgrade/rollback.
27. **What did Helm install?** kube-prometheus-stack: Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics, CRDs, RBAC, default rules/dashboards.
28. **Why pin the chart version?** Reproducible installs; values keys change between major versions.

**Prometheus & Grafana**
29. **Pull vs push?** Prometheus pulls (scrapes) targets; easier to detect a dead target (`up = 0`).
30. **What is a ServiceMonitor?** A Prometheus Operator CRD that says which Services to scrape; the Operator converts it to Prometheus config.
31. **What is an exporter?** A program that exposes another system's metrics in Prometheus format (node-exporter, kube-state-metrics).
32. **Counter vs gauge vs histogram?** Only-up / up-and-down / buckets for percentiles.
33. **Why `rate()` on counters?** Counters only increase and reset on restart; `rate()` gives per-second speed and handles resets.
34. **How do you calculate p95?** `histogram_quantile(0.95, sum by (le)(rate(..._bucket[5m])))`.
35. **What is `for` in an alert rule?** How long the condition must stay true before firing – prevents flapping.
36. **What does Alertmanager do that Prometheus doesn't?** Grouping, de-duplication, inhibition, silencing, routing to receivers.
37. **What is inhibition?** Suppressing alerts while a related, more important alert fires (critical hides warning).
38. **How is Grafana connected to Prometheus?** Prometheus data source auto-provisioned by the chart.
39. **How is your dashboard backed up?** JSON in Git, loaded from a ConfigMap by Grafana's sidecar.
40. **What is retention?** How long Prometheus keeps data – 2 days in my setup.

**Project-specific**
41. **How does Prometheus discover new pods created by HPA?** The ServiceMonitor selects the Service; Prometheus reads its Endpoints from the API, so new pods are scraped automatically.
42. **Why exclude `/actuator` from the error rate?** Probes and scrapes always succeed; including them hides real errors.
43. **Where do alerts go?** Alertmanager → webhook in the app (logged and counted); in production → email/Slack/pager.
44. **How would you move this to EKS?** Push the image to ECR, `aws eks update-kubeconfig`, `kubectl apply -f k8s/`, `helm install` the same monitoring values, add a PVC for Prometheus and an Ingress/ALB with TLS.
45. **What would you improve?** EKS deployment, Ingress + TLS, Secrets and RBAC, persistent storage, OpenTelemetry traces and Loki logs.

### C4. Command cheat sheet
```powershell
# Setup & access
.\scripts\setup.bat ; .\scripts\port-forward.bat ; .\scripts\verify.bat ; .\scripts\demo.bat

# Cluster & objects
kubectl config current-context
kubectl get nodes
kubectl get deploy,rs,pods,svc,hpa -n kubewatch -o wide
kubectl describe deployment kubewatch-app -n kubewatch
kubectl get events -n kubewatch --sort-by=.lastTimestamp
kubectl logs -l app=kubewatch-app -n kubewatch --tail=20
kubectl top pods -n kubewatch

# Scaling & updates
kubectl scale deployment kubewatch-app --replicas=3 -n kubewatch
kubectl get hpa -n kubewatch -w
kubectl rollout status deployment/kubewatch-app -n kubewatch
kubectl rollout history deployment/kubewatch-app -n kubewatch
kubectl rollout undo deployment/kubewatch-app -n kubewatch

# Monitoring objects
helm list -n monitoring
kubectl get pods -n monitoring
kubectl get servicemonitor,prometheusrule -n kubewatch
```

| URL | What |
|-----|------|
| http://localhost:8080 | KubeWatch dashboard |
| http://localhost:3000 | Grafana (admin / kubewatch-admin) |
| http://localhost:9090/targets | Prometheus targets |
| http://localhost:9090/alerts | Prometheus alerts |
| http://localhost:9093 | Alertmanager |

### C5. Honest limitations (say these confidently – it shows maturity)
- Single-node Minikube cluster, not multi-node (kubeadm) or cloud (EKS).
- Prometheus data is not persistent (emptyDir), kept for 2 days.
- Access via port-forward, no Ingress/TLS.
- Grafana password in values.yaml, not in a Secret.
- Alerts go to a webhook in the app, not to email/Slack.
- Demo endpoints (CPU load, failure injection) are enabled for the viva; they'd be disabled in production with `CHAOS_ENABLED=false`.

> **Closing line for the viva:** "The project covers the full path the syllabus describes – containerize, deploy on Kubernetes, scale, monitor with Prometheus, visualise with Grafana, alert with Alertmanager, and automate it all with Helm – and every feature was demonstrated live on a real cluster."
