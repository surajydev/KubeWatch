# KubeWatch – Kubernetes Monitoring and Alerting Platform
## Project Report

| | |
|---|---|
| **Course** | INT334 – Enterprise Application Automation |
| **Project** | KubeWatch – Kubernetes Monitoring and Alerting Platform |
| **Student** | [Your Name] · [Registration No.] · [Section] |
| **Guide** | [Faculty Name] |
| **Repository** | https://github.com/surajydev/KubeWatch |
| **Live deployment** | AWS EC2 (Mumbai) – dashboard on port 8080, Grafana on port 3000 (started on demand) |

---

## Contents
1. Abstract
2. Problem statement
3. Objectives
4. Use cases
5. System overview and architecture
6. Technology stack – what is used and why
7. Implementation details
8. Monitoring and alerting design
9. Automation
10. Cloud deployment on AWS
11. Security
12. Testing and results
13. Challenges and solutions
14. Syllabus mapping – topics relevant to this project
15. Limitations and future scope
16. Conclusion
17. Appendix – repository structure, commands, URLs

---

## 1. Abstract

KubeWatch is an end-to-end platform that deploys a containerized Spring Boot application on Kubernetes and makes it **observable, self-healing and scalable**. The application is packaged with Docker and runs as multiple replicas on a Kubernetes cluster (Minikube). The **kube-prometheus-stack**, installed with Helm, provides **Prometheus** for metrics collection, **Alertmanager** for notifications and **Grafana** for visualisation; the **Prometheus Operator** discovers the application automatically through a ServiceMonitor. Ten alert rules detect outages, error spikes, latency, resource pressure and pod failures. Kubernetes features — health probes, a Horizontal Pod Autoscaler and rolling updates — keep the service available without manual intervention. Every behaviour (load balancing, alerting, autoscaling, self-healing, zero-downtime update, rollback, outage detection) was demonstrated and measured on a live cluster, first locally and then on an **AWS EC2** server that makes the platform publicly accessible.

---

## 2. Problem statement

Modern applications run as many short-lived containers across machines. This brings three problems:

1. **Visibility** – a pod can crash, slow down or return errors without anyone noticing. Pod IPs change constantly, so fixed monitoring targets don't work.
2. **Reaction time** – problems are often found only when users complain; manual checking does not scale.
3. **Manual operations** – restarting failed instances, adding capacity during peaks and releasing new versions safely all take human effort and cause downtime if done by hand.

**KubeWatch addresses these** by combining automatic **monitoring** (what is happening), **alerting** (tell a human when something is wrong) and **Kubernetes automation** (fix common problems without a human).

---

## 3. Objectives

1. Containerize a Spring Boot application with a secure, efficient Docker image.
2. Deploy it on Kubernetes with multiple replicas, configuration, health checks and resource limits.
3. Expose it through a Kubernetes Service with load balancing.
4. Scale it automatically with a Horizontal Pod Autoscaler.
5. Update it with zero downtime and roll back safely.
6. Install a complete monitoring stack (Prometheus, Alertmanager, Grafana) with Helm.
7. Discover and scrape the application automatically with the Prometheus Operator.
8. Build dashboards for application, pod and node metrics.
9. Define alert rules and route notifications through Alertmanager.
10. Automate setup, verification and demonstration with scripts.
11. Deploy the platform on AWS so it is reachable from any browser.

---

## 4. Use cases

### 4.1 Real-world use cases this project models
| Use case | Who needs it | How KubeWatch addresses it |
|----------|-------------|----------------------------|
| **Production monitoring of microservices** | DevOps / SRE teams | Golden signals (traffic, errors, latency, saturation) per service and per pod |
| **Incident alerting** | On-call engineers | Alert rules with severities, grouping, inhibition and routing to a receiver |
| **Handling traffic spikes** (sales, exam results, ticket booking) | E-commerce, education portals | HPA adds pods automatically when CPU rises, removes them afterwards |
| **Continuous delivery without downtime** | Development teams releasing often | Rolling updates with readiness gating; instant rollback |
| **Self-healing services** | Any always-on service | Liveness/readiness probes, ReplicaSet replacement of failed pods |
| **Capacity planning** | Platform/infra teams | CPU and memory usage versus requests and limits, node metrics |
| **Teaching / demonstrating Kubernetes operations** | Students, trainers | One-click scenarios on the dashboard and `demo.bat` |

### 4.2 Use cases demonstrated in the project
1. View live health, traffic, errors, latency and resources of the application (dashboard + Grafana).
2. Generate traffic and observe load balancing across pods.
3. Inject server errors and watch an alert go *pending → firing → delivered*.
4. Apply CPU load and watch the HPA add a pod.
5. Delete a pod and watch Kubernetes replace it.
6. Break the liveness probe and watch the container restart.
7. Release version 1.0.1 with zero downtime and roll back to 1.0.0.
8. Scale to zero and receive the *AppDown* critical alert.

---

## 5. System overview and architecture

### 5.1 Architecture

```
                                   ┌──────────────── Kubernetes cluster (Minikube) ─────────────────┐
 Users / browser                   │                                                                │
   │  dashboard (8080)             │   namespace: kubewatch                                         │
   ├──────────────────────────────►│   Service kubewatch-app (ClusterIP :8080) ── load balancing    │
   │                               │        ├─► Pod 1  Spring Boot app ──┐                          │
   │                               │        └─► Pod 2  Spring Boot app ──┤  /actuator/prometheus    │
   │                               │   HPA (2–5 pods) ◄─ metrics-server  │                          │
   │                               │   ConfigMap · ServiceMonitor · PrometheusRule                  │
   │                               │                                     ▼                          │
   │  Grafana (3000)               │   namespace: monitoring  (Helm: kube-prometheus-stack)         │
   ├──────────────────────────────►│   Prometheus ◄─ node-exporter · kube-state-metrics · cAdvisor  │
   │                               │       ├─► Grafana (dashboards)                                 │
   │                               │       └─► Alertmanager ──webhook──► app /api/alerts/webhook    │
   │                               │   Prometheus Operator (manages Prometheus & Alertmanager)     │
   │                               └────────────────────────────────────────────────────────────────┘
   └── runs on: laptop (Docker Desktop + Minikube)  or  AWS EC2 (Ubuntu + Docker + Minikube)
```

### 5.2 Data flows
| Flow | Path |
|------|------|
| Application metrics | Spring Boot + Micrometer → `/actuator/prometheus` → ServiceMonitor → Prometheus |
| Cluster metrics | node-exporter (node), kube-state-metrics (Kubernetes objects), kubelet/cAdvisor (pod CPU and memory) → Prometheus |
| Visualisation | Prometheus → Grafana dashboards; Prometheus HTTP API → KubeWatch web dashboard |
| Alerting | PrometheusRule → Prometheus (every 15 s) → Alertmanager → webhook in the app |
| Autoscaling | metrics-server → HPA → Deployment replicas |
| Self-healing | kubelet probes → container restart; ReplicaSet controller → pod replacement |

---

## 6. Technology stack – what is used and why

| Technology | Version | Role | Why it was chosen (and alternatives considered) |
|------------|---------|------|--------------------------------------------------|
| **Java 21** | 21 (Eclipse Temurin) | Language/runtime | Long-term-support release; container-aware JVM (sizes heap from the container limit). |
| **Spring Boot** | 3.2.5 | Application framework | Built-in **Actuator** health and metrics endpoints and **Kubernetes probe groups** – exactly what monitoring needs with almost no code. Alternatives (Node.js/Express, Flask) need extra libraries for the same. |
| **Micrometer** | (with Spring Boot) | Metrics library | Native Prometheus format, automatic HTTP/JVM metrics, histograms for percentiles. |
| **Docker** | 29 | Containerization | Industry standard; multi-stage builds; Minikube can build directly into its own Docker daemon (no registry needed). Podman would work but Docker Desktop also provides the WSL runtime on Windows. |
| **Minikube** | Kubernetes v1.35.1 | Kubernetes cluster | Full Kubernetes API on one machine, free, quick to reset. Chosen over **kubeadm** (needs several machines) and **EKS** (paid). The same YAML and Helm charts run unchanged on any cluster. |
| **kubectl** | – | Cluster management | Standard Kubernetes CLI. |
| **Helm** | v3/v4 | Package manager | Installs the ~30-object monitoring stack in one versioned command; supports upgrade and rollback; templating for my own chart. Plain YAML would be thousands of lines to maintain. |
| **kube-prometheus-stack** | chart 93.11.0 | Monitoring bundle | One chart with Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics, default rules and dashboards. Pinned version for reproducible installs. |
| **Prometheus** | v3.15.1 | Metrics database and rule engine | De facto standard for Kubernetes metrics (CNCF graduated); pull model with Kubernetes service discovery; PromQL. |
| **Prometheus Operator** | v0.95.2 | Manages Prometheus via CRDs | Monitoring configured declaratively with `ServiceMonitor` and `PrometheusRule` objects instead of hand-editing `prometheus.yml`. |
| **Alertmanager** | v0.34.1 | Alert routing | Grouping, de-duplication, inhibition, silences and receivers – features Prometheus alone lacks. |
| **Grafana** | 13.3.2 | Dashboards | Best-known visualisation tool for Prometheus; dashboards as JSON (version-controlled). |
| **metrics-server** | Minikube addon | Resource metrics API | Required by the HPA and `kubectl top`. |
| **Windows batch / PowerShell / Bash scripts** | – | Automation | Repeatable setup, verification, demo and AWS operations on Windows; `setup.sh` for Linux/macOS/EC2. |
| **AWS EC2** | m7i-flex.large, Ubuntu 24.04 | Public hosting | Free-Tier-eligible 8 GB server can run the full stack. **EKS** was considered but is not covered by the Free Tier. |
| **AWS CLI** | v2 | Infrastructure automation | Create, start, stop and destroy cloud resources from scripts. |

---

## 7. Implementation details

### 7.1 Application (Spring Boot)
| Endpoint | Purpose |
|----------|---------|
| `/` | KubeWatch web dashboard |
| `/api/info`, `/api/health` | Version, pod name, uptime, JVM memory |
| `/api/metrics-demo` | Simulated 10–100 ms workload |
| `/api/error-demo` | Always returns HTTP 500 (for alert testing) |
| `/api/dashboard` | Aggregated data for the dashboard (PromQL queries to Prometheus, 3 s cache; falls back to local metrics) |
| `/api/alerts/webhook` | Receives Alertmanager notifications (logs and counts them) |
| `/api/traffic` | Sends requests **through the Kubernetes Service** to show load balancing |
| `/api/load`, `/api/chaos/liveness`, `/api/chaos/readiness` | Fault injection for the autoscaling and self-healing demos |
| `/actuator/health/liveness`, `/readiness` | Kubernetes probes |
| `/actuator/prometheus` | Metrics |

**Metrics published:** HTTP request count and **latency histogram** (`http_server_requests_seconds_bucket`), JVM memory/GC/threads, and custom metrics `kubewatch_requests_total`, `kubewatch_errors_total`, `kubewatch_processing_duration`, `kubewatch_alert_notifications_total`. Every metric is tagged `application="kubewatch-app"`.

**Why these features:** the subject is automation and monitoring, so the app is designed to produce realistic signals (traffic, latency, errors, CPU) and to let each Kubernetes mechanism be triggered on demand.

### 7.2 Docker image
- **Multi-stage build:** JDK stage compiles the JAR; the runtime stage contains only a JRE and the JAR → small image, no build tools in production.
- **Layer caching:** dependencies are downloaded before the source is copied, so code changes rebuild quickly.
- **Non-root user** for security.
- **`JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=60`**: the heap follows the container memory limit (≈ 307 MB of 512 MiB), leaving room for non-heap memory.
- **Version via build argument** (`APP_VERSION`), used for the 1.0.0 → 1.0.1 rolling-update demo.
- Built **inside Minikube's Docker daemon**, so the Deployment uses `imagePullPolicy: Never`.

### 7.3 Kubernetes resources (`k8s/`)
| Resource | Key settings | Why |
|----------|-------------|-----|
| **Namespace** `kubewatch` | – | Separates the app from the monitoring stack (`monitoring`). |
| **ConfigMap** `kubewatch-config` | `PROMETHEUS_URL`, `SERVICE_URL`, `CHAOS_ENABLED`, actuator exposure; injected with `envFrom` | Configuration outside the image; same image in every environment. |
| **Deployment** `kubewatch-app` | 2 replicas; RollingUpdate `maxSurge 1, maxUnavailable 0`; requests 250m/384Mi, limits 500m/512Mi; three probes; `preStop` sleep 5 s; Downward API `POD_NAMESPACE` | High availability, zero-downtime updates, predictable scheduling, self-healing, graceful shutdown. |
| **Service** `kubewatch-app` | ClusterIP, port 8080 → named port `http`, selector `app: kubewatch-app` | Stable name and IP, load balancing across ready pods. Internal only – external access via port-forward (laptop) or the EC2 server's public port. |
| **HPA** `kubewatch-app-hpa` | 2–5 replicas, 70 % CPU of request, 60 s stabilisation up and down | Automatic scaling under load; CPU only because JVM memory does not shrink after load. |

**Health probes**
| Probe | Endpoint | Timing | Effect of failure |
|-------|----------|--------|-------------------|
| Startup | `/actuator/health/liveness` | 15 s delay, every 5 s, 20 failures | Gives the JVM up to ~115 s to start |
| Readiness | `/actuator/health/readiness` | every 5 s, 2 failures | Pod removed from the Service (no traffic) |
| Liveness | `/actuator/health/liveness` | every 10 s, 3 failures | kubelet restarts the container |

**Labels** connect everything: `app: kubewatch-app` is used by the Deployment selector, the Service selector and the ServiceMonitor selector. **Annotations** record the rollout reason (`kubernetes.io/change-cause`) shown in `kubectl rollout history`.

### 7.4 Helm chart for the application (`helm/kubewatch-app/`)
Templates for Deployment, Service, HPA, ConfigMap, ServiceMonitor and an optional Namespace. A `checksum/config` annotation restarts pods automatically when the configuration changes. Validated with `helm lint` and `helm template`. It is an alternative to the plain manifests in `k8s/`.

### 7.5 KubeWatch web dashboard
A single self-contained page (no internet/CDN needed) served by the app. It shows a health banner, KPI tiles (availability, ready pods, request rate, error rate, p95 latency, CPU vs limit), 30-minute charts for traffic/CPU/memory, a pod table (status, CPU, memory, requests/s, restarts, age, image), active alerts and buttons for every demo scenario. Modes: **live cluster** (Prometheus reachable), **this instance** (fallback), **demo** (no backend, e.g. a static Vercel preview).

---

## 8. Monitoring and alerting design

### 8.1 Metric sources
| Source | Provides |
|--------|----------|
| Application (Micrometer) | HTTP traffic, errors, latency histogram, JVM, custom counters |
| node-exporter | Node CPU, memory, disk, network |
| kube-state-metrics | Pod readiness, restarts, phases, Deployment replicas, HPA state, requests/limits |
| kubelet / cAdvisor | Pod CPU and memory usage |

### 8.2 Service discovery
A **ServiceMonitor** selects the Service by label; the Prometheus Operator generates scrape configuration; Prometheus reads the Service's endpoints from the Kubernetes API and scrapes **every pod** every 15 s, adding `namespace`, `pod`, `service` and `job` labels. Pods created by the HPA, self-healing or rollouts are discovered automatically.

### 8.3 Key PromQL
```promql
# Request rate per pod (business traffic; probes and scrapes excluded)
sum by (pod) (rate(http_server_requests_seconds_count{application="kubewatch-app", uri!~"/actuator.*"}[1m]))
# Error ratio
sum(rate(http_server_requests_seconds_count{uri!~"/actuator.*", status=~"5.."}[5m]))
  / sum(rate(http_server_requests_seconds_count{uri!~"/actuator.*"}[5m]))
# p95 latency
histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket{uri!~"/actuator.*"}[5m])))
# Outage, also when no pod exists
(sum(up{job="kubewatch-app"}) or vector(0)) == 0
```

### 8.4 Alert rules (`monitoring/prometheus-rules.yaml`)
| Alert | Condition | Severity |
|-------|-----------|----------|
| KubeWatchAppDown | no scrapeable instance for 1 min | critical |
| KubeWatchAppHighErrorRate | > 10 % 5xx for 2 min | warning |
| KubeWatchHighLatency | p95 > 500 ms for 5 min | warning |
| KubeWatchHighCPU | > 80 % of CPU limits for 5 min | warning |
| KubeWatchHighMemory | > 85 % of memory limits for 5 min | warning |
| KubeWatchJVMHeapHigh | heap > 90 % for 5 min | warning |
| KubeWatchPodRestarted | any container restart in 10 min | warning |
| KubeWatchPodCrashLooping | ≥ 3 restarts in 30 min | critical |
| KubeWatchPodNotReady | running but not ready for 2 min | warning |
| KubeWatchReplicasMismatch | available ≠ desired for 3 min | warning |

### 8.5 Alertmanager routing (`monitoring/values.yaml`)
- **Grouping** by `alertname, namespace`; `group_wait 10s`, `group_interval 1m`, `repeat_interval 1h`.
- **Receivers:** the app's webhook (`/api/alerts/webhook`, `send_resolved: true`) and a `null` receiver.
- **Routes:** `Watchdog`/`InfoInhibitor` → null; **`KubeWatchAppDown` → null** (a down app cannot receive its own outage notification; in production this would go to email/Slack/pager); critical alerts sent faster.
- **Inhibition:** critical suppresses the matching warning; while `KubeWatchAppDown` fires, the app's other alerts are suppressed.
- Single Alertmanager replica (cluster mode disabled – no HA peers needed on one node).

### 8.6 Grafana
- Prometheus data source provisioned automatically.
- **Dashboard as code:** `monitoring/grafana-dashboards/kubewatch-dashboard.json` is stored in Git and loaded from a ConfigMap by Grafana's sidecar; it is the Grafana home page.
- 4 rows / 12 panels: application health (stat panels with instant queries), HTTP metrics, JVM memory, pod CPU/memory. Built-in dashboards (e.g. *Node Exporter / Nodes*) add node metrics.

### 8.7 Monitoring stack configuration (`monitoring/values.yaml`)
Scrape and evaluation interval 15 s; retention 2 days; resource limits for every component; discovery of ServiceMonitors and rules in all namespaces; Minikube control-plane scrapes disabled (they listen on localhost only and would cause false alerts).

---

## 9. Automation

| Script | Automates |
|--------|-----------|
| `scripts/setup.bat` / `setup.sh` | Prerequisite checks → Minikube + metrics-server → image pre-load → image build → app deployment → Helm install (recovers failed installs) → ServiceMonitor, rules, dashboard → rollout wait. Stops on the first error. |
| `scripts/preload-images.bat` | Downloads the 9 monitoring images on the host and loads them into Minikube (reliable on slow networks) |
| `scripts/port-forward.bat` | Four auto-reconnecting port-forwards; closes old ones first |
| `scripts/verify.bat` | 19 PASS/FAIL checks of tools, cluster, Helm release, CRDs, endpoints and Prometheus targets |
| `scripts/demo.bat` | Menu for every demonstration scenario |
| `scripts/generate-traffic.bat` | Continuous background traffic |
| `scripts/cleanup.bat` | Removes everything the project installed |
| `scripts/aws/*.ps1` | Create, start, stop, tunnel to and destroy the AWS deployment |

---

## 10. Cloud deployment on AWS

### 10.1 Why
To make the live system reachable from any browser, without installing anything, for evaluation and sharing.

### 10.2 What is deployed
| Resource | Configuration |
|----------|--------------|
| EC2 instance `kubewatch` | m7i-flex.large (2 vCPU, 8 GB), Ubuntu 24.04, 30 GB gp3, region ap-south-1 (Mumbai) |
| Security group `kubewatch-sg` | 8080 (dashboard) and 3000 (Grafana, read-only) public; SSH only from the owner's network range and EC2 Instance Connect |
| Key pair `kubewatch-key` | SSH access; private key kept on the owner's machine |
| cloud-init | Installs Docker, Minikube, kubectl, Helm and a swap file on first boot |
| systemd services | Start Minikube on boot, publish ports 8080 and 3000, generate background traffic |

### 10.3 How
`scripts/aws/aws-up.ps1` creates the resources with the AWS CLI, waits for cloud-init, copies the project, runs `setup.sh` with `monitoring/values-aws.yaml` (smaller CPU requests for a 2-CPU node, anonymous read-only Grafana, random admin password) and runs `expose.sh`.

### 10.4 Cost
≈ USD 0.10/hour while running, covered by AWS Free Tier credits; stopped between uses (`aws-stop.ps1`), costing only the disk (≈ USD 0.10/day).

### 10.5 Minikube on EC2 vs Amazon EKS
Minikube on EC2 was chosen for cost (Free Tier) and simplicity. EKS would give a managed, highly available control plane and multiple nodes; the project's manifests and Helm charts would deploy unchanged — only cluster creation and public exposure (LoadBalancer/Ingress) would differ.

---

## 11. Security

| Area | Measure |
|------|---------|
| Container | Non-root user; minimal JRE image; no build tools at runtime |
| Kubernetes | Resource limits (no noisy neighbour); separate namespaces; ClusterIP Services (not exposed by default) |
| Configuration | No secrets in the image; configuration through ConfigMap |
| Monitoring access (local) | Reachable only via `kubectl port-forward` |
| Monitoring access (AWS) | Grafana anonymous users are **read-only Viewers** (editing blocked – verified HTTP 403); admin password randomly generated per deployment and never stored in Git; Prometheus and Alertmanager not exposed (SSH tunnel only) |
| Server access (AWS) | SSH key-only login; security group limits SSH to the owner's network range and EC2 Instance Connect |
| Cost safety | Stop/destroy scripts; budget alert in the AWS Billing console |
| Demo endpoints | Bounded effects (CPU load ≤ 5 min, HPA max 5, automatic restarts); can be disabled with `CHAOS_ENABLED=false` |

---

## 12. Testing and results

### 12.1 Automated tests
11 JUnit tests (`mvn test`) verify: dashboard served at `/`, API endpoints, dashboard fallback without Prometheus, Alertmanager webhook parsing, CPU-load endpoint, probe endpoints, and that `/actuator/prometheus` exports the custom metrics **and** the latency histogram.

### 12.2 System verification
`verify.bat` – all 19 checks pass (tools, cluster, deployment, HPA, Helm release, ServiceMonitor, PrometheusRule, Grafana dashboard, all endpoints, Prometheus scraping the app).

### 12.3 Measured scenario results
| Scenario | Action | Result |
|----------|--------|--------|
| Service discovery | Deploy app + ServiceMonitor | Prometheus target **2/2 UP** |
| Load balancing | 100 requests through the Service | Split **47 / 53** across two pods |
| Error alert | 90 × HTTP 500 over 90 s | Pending after ~45 s, **firing at ~2.5 min**, delivered to webhook, logged by the app |
| Autoscaling | CPU load on one pod (500m) | HPA **101 % / 70 % → 2 → 3 replicas** in ~2 min 13 s |
| Self-healing | Delete a pod | Replacement **Running in ~20 s** |
| Liveness failure | Probe returns 503 | **Container restarted** (restart count +1), restart alert fired |
| Rolling update | 1.0.0 → 1.0.1 | **41 s, never below 2 available pods** |
| Rollback | `kubectl rollout undo` | Back to 1.0.0 |
| Outage | Scale to 0 | **KubeWatchAppDown (critical) firing in ~100 s** |
| Public access (AWS) | Open dashboard and Grafana from the internet | Both reachable; Grafana read-only for visitors |

Screenshots of each result are in `docs/screenshots/` (index in `docs/screenshots/README.md`).

---

## 13. Challenges and solutions

| # | Challenge | Root cause | Solution |
|---|-----------|-----------|----------|
| 1 | p95 latency panel empty | No histogram buckets published | Enabled `percentiles-histogram` for HTTP requests |
| 2 | Outage alert never fired | `up == 0` returns no data when there are no targets | `(sum(up) or vector(0)) == 0` |
| 3 | HPA ran 5 pods while idle | Memory target + tiny CPU request (JVM start-up spike looked like overload) | CPU-only target, 250m request, 60 s scale-up stabilisation |
| 4 | CPU/memory charts empty on Minikube | cAdvisor reports only pod-level series there | Pod-level queries (`container=""`) |
| 5 | Error burst invisible to alerts | A new counter series starts at its first value; `rate()` ignores that jump | Spread error injection over 90 s |
| 6 | Critical "failed to send" alert | AppDown notification sent to the down app | Route AppDown to `null`; inhibit other app alerts |
| 7 | JVM memory option ignored | `JAVA_OPTS` not read by the JVM | `JAVA_TOOL_OPTIONS` |
| 8 | Docker build failed | `.dockerignore` excluded the Maven wrapper | Fixed ignore rules |
| 9 | Original dashboard showed fake data | Hard-coded HTML | Live dashboard built on the Prometheus API |
| 10 | Grafana showed 4 UP for 2 pods | Range query in a stat panel | Instant queries |
| 11 | Monitoring images failed to download | Unreliable in-cluster downloads | Pre-load images from the host |
| 12 | Laptop froze, Docker crashed | Disk full → Windows out of virtual memory | Capped the Docker VM memory; moved swap; freed disk |
| 13 | SSH to EC2 timed out | Mobile carrier NAT uses different public IPs per connection | Allow the network's /24 range |
| 14 | Limited IAM permissions | IAM user lacked SSM/Budgets access | EC2-only AMI lookup; budget created in the console |

---

## 14. Syllabus mapping – topics relevant to this project

### Unit I – Introduction to Kubernetes and Containerization
| Topic | Relevance in this project |
|-------|--------------------------|
| Containerization concepts | The app runs in a container; isolation via namespaces/cgroups; image vs container; layers |
| Tools for containerization (Docker) | Multi-stage Dockerfile, non-root user, build inside Minikube's daemon |
| Kubernetes overview and core components | Desired state + reconciliation explains every demo |
| Architecture (control plane & node components) | apiserver (all kubectl calls, service discovery), etcd (state), scheduler (places new pods – and leaves a 4th pod *Pending* on the 2-CPU AWS node), controller-manager (Deployment/ReplicaSet/HPA controllers), kubelet (probes, restarts, cAdvisor metrics), kube-proxy (Service load balancing) |
| Pods, ReplicaSets, Deployments, Namespaces | All used; one ReplicaSet per version enables rollback |
| Minikube; setting up Kubernetes with Minikube | The cluster for both the laptop and the AWS deployment |
| kubeadm and EKS – comparison | Design decision: Minikube chosen for cost and simplicity; EKS is the production path (Section 10.5) |
| Use of Kubernetes in industry | Use cases in Section 4 |

### Unit II – Deployment and Configuration of Kubernetes
| Topic | Relevance |
|-------|-----------|
| Configuring kubectl and context management | `minikube` vs `docker-desktop` contexts; scripts select `minikube` |
| Deploying applications using YAML manifests | `k8s/*.yaml` applied declaratively |
| Labels, selectors and annotations | `app: kubewatch-app` links Deployment → Service → ServiceMonitor; `change-cause` and `checksum/config` annotations |
| Managing Kubernetes clusters | kubectl get/describe/logs/events/exec/top/scale/rollout; verify and cleanup scripts |
| RBAC | Created by the Helm chart so Prometheus can list/watch pods and endpoints |
| ConfigMaps (and Secrets) | ConfigMap for app config and for the Grafana dashboard; Grafana admin password handled by the chart's Secret |

### Unit III – Kubernetes Networking and Scaling
| Topic | Relevance |
|-------|-----------|
| Services (ClusterIP, NodePort, LoadBalancer) | ClusterIP Service with load balancing; on AWS the port is published by the server instead of a cloud LoadBalancer (cost decision) |
| Ingress | Not needed for a single service; the production path for HTTPS host/path routing |
| Storage (PV, PVC, StorageClass) | App is stateless; Prometheus uses `emptyDir` (data kept 2 days, lost on pod recreation) – a PVC is the production path |
| Horizontal Pod Autoscaling | HPA 2–5 on CPU with stabilisation windows; demonstrated 2 → 3 |
| Resource requests and limits | 250m/384Mi requests, 500m/512Mi limits; Burstable QoS; scheduler capacity on AWS |
| Helm overview and chart management | kube-prometheus-stack release with revisions; own chart for the app |
| Best practices for production-ready deployments | Probes, limits, replicas, zero-downtime updates, graceful shutdown, non-root image, config outside the image, pinned versions, monitoring |

### Unit IV – Introduction to Prometheus and Grafana
| Topic | Relevance |
|-------|-----------|
| Monitoring in Kubernetes environments | Golden signals; dynamic targets require service discovery |
| Prometheus architecture, features, installation | Pull model, TSDB, rule engine, HTTP API; installed with Helm |
| Configuring Prometheus in Kubernetes | Prometheus Operator with ServiceMonitor and PrometheusRule CRDs |
| Metrics collection and service discovery | App, node-exporter, kube-state-metrics, cAdvisor; automatic pod discovery |
| Grafana installation, features, configuration | Installed by the chart; sidecar provisioning; anonymous read-only access on AWS |
| Connecting Grafana with Prometheus | Auto-provisioned Prometheus data source |
| Dashboards for cluster and application monitoring | KubeWatch Grafana dashboard + node dashboard + custom web dashboard |

### Unit V – Advanced Monitoring and Visualization
| Topic | Relevance |
|-------|-----------|
| PromQL | rate, increase, sum by, histogram_quantile, regex label matching, `or vector(0)` |
| Alertmanager setup and alerting rules | 10 rules; routing, grouping, inhibition, webhook receiver |
| Monitoring node, pod and container metrics | node-exporter, kube-state-metrics, cAdvisor |
| Dashboards for CPU, memory and network usage | CPU/memory in KubeWatch dashboards; network in the node dashboard |
| Configuring data sources (and variables) | Data source provisioning; variables used in the built-in dashboards |
| Visualization best practices | Stat vs time series panels, instant queries for current values, units, thresholds, limits as reference lines, probe traffic excluded |
| Cloud-native monitoring case | This project is itself a complete cloud-native monitoring case study, deployed on AWS |

### Unit VI – Automation and Future Trends
| Topic | Relevance |
|-------|-----------|
| Automating Prometheus and Grafana with Helm charts and Operators | One Helm command + Operator CRDs + dashboard ConfigMap |
| Securing monitoring tools (authentication, authorization) | Grafana read-only Viewer + private admin password; Prometheus/Alertmanager kept private; SSH restricted (Section 11) |
| Backup and restore of Grafana dashboards | Dashboard JSON in Git, restored by re-applying the ConfigMap |
| Managing data retention in Prometheus | `retention: 2d` |
| Troubleshooting and optimization | 14 real problems solved (Section 13) |
| End-to-end monitoring pipeline | Instrumentation → collection → storage → visualisation → alerting → automated response (HPA, self-healing) |
| Future trends (OpenTelemetry, Loki, CloudWatch) | Next steps for traces and logs (Section 15) |

### Practical list coverage
| Practical | Status in this project |
|-----------|-----------------------|
| 1. Install Kubernetes using Minikube and deploy a sample app | ✅ Done |
| 4. Deployments and Services | ✅ Done (Ingress: future scope) |
| 5. Autoscaling (and Persistent Volumes) | ✅ HPA; PV: future scope |
| 6. Install and configure Prometheus on Kubernetes | ✅ Done |
| 7. Integrate Grafana with Prometheus | ✅ Done |
| 8. Grafana dashboards for monitoring | ✅ Done (on Minikube/EC2) |
| 9. Prometheus Alertmanager for notifications | ✅ Done |
| 10. Automate monitoring setup using Helm charts | ✅ Done |
| 11. Case study: full monitoring stack with Prometheus and Grafana | ✅ This project |
| 2. kubeadm cluster · 3. EKS cluster | Not implemented (single-node Minikube; EKS cost) – discussed as alternatives |

---

## 15. Limitations and future scope

| Limitation | Future improvement |
|-----------|--------------------|
| Single-node Minikube | Multi-node cluster with kubeadm or **Amazon EKS** with managed node groups |
| Port-forward / server port for access | **Ingress** controller with HTTPS (TLS certificates) and a domain name |
| Prometheus data not persistent (2 days, emptyDir) | **PersistentVolumeClaim** (EBS on AWS) and long-term storage |
| Alerts go to an app webhook | Email / Slack / PagerDuty receivers |
| One Alertmanager replica | 3 replicas in cluster mode for high availability |
| Credentials in Helm values | Kubernetes **Secrets** / AWS Secrets Manager, least-privilege **RBAC** |
| Metrics only | **OpenTelemetry** tracing and **Grafana Loki** logs; **AWS CloudWatch** integration |
| Manual script runs | CI/CD pipeline (build → test → push image → deploy) |

---

## 16. Conclusion

KubeWatch demonstrates a complete enterprise automation workflow: an application is containerized, deployed on Kubernetes with production practices, scaled automatically, updated without downtime, monitored with Prometheus, visualised in Grafana and protected by alerting through Alertmanager — all installed and configured as code with Helm and the Prometheus Operator, and automated with scripts. Each capability was measured on a live cluster, and the whole platform was deployed to AWS so it can be used from any browser. The project covers the core of the INT334 syllabus — containerization, Kubernetes deployment and scaling, Helm, Prometheus, Grafana, PromQL, alerting and monitoring automation — in one working system.

---

## 17. Appendix

### 17.1 Repository structure
```
app/                       Spring Boot application, Dockerfile, tests
  src/main/java/com/kubewatch/
    controller/            Home, Dashboard, AlertWebhook, Traffic, Chaos
    service/               PrometheusClient, DashboardService, LocalMetrics, AppInfo
  src/main/resources/      application.yaml, static/index.html (dashboard)
k8s/                       namespace, configmap, deployment, service, hpa
helm/kubewatch-app/        Helm chart for the app
monitoring/                values.yaml, values-aws.yaml, servicemonitor.yaml,
                           prometheus-rules.yaml, grafana-dashboards/
scripts/                   setup (.bat/.sh), port-forward, verify, demo, traffic,
                           preload-images, cleanup, aws/ (up, start, stop, tunnel, destroy)
docs/                      PROJECT_REPORT.md, VIVA_NOTES.md, DEMO_GUIDE.md,
                           architecture.md, screenshots/
```

### 17.2 Key commands
```powershell
.\scripts\setup.bat ; .\scripts\port-forward.bat ; .\scripts\verify.bat ; .\scripts\demo.bat
kubectl get deploy,rs,pods,svc,hpa -n kubewatch
kubectl rollout status|history|undo deployment/kubewatch-app -n kubewatch
helm list -n monitoring
kubectl get servicemonitor,prometheusrule -n kubewatch
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-start.ps1   # / aws-stop.ps1
```

### 17.3 Access
| Service | Local | AWS |
|---------|-------|-----|
| KubeWatch dashboard | http://localhost:8080 | http://&lt;public-IP&gt;:8080 |
| Grafana | http://localhost:3000 (admin / kubewatch-admin) | http://&lt;public-IP&gt;:3000 (read-only without login) |
| Prometheus | http://localhost:9090 | SSH tunnel (`aws-tunnel.ps1`) |
| Alertmanager | http://localhost:9093 | SSH tunnel (`aws-tunnel.ps1`) |

### 17.4 References
- Kubernetes documentation – https://kubernetes.io/docs/
- Prometheus documentation – https://prometheus.io/docs/
- Prometheus Operator – https://prometheus-operator.dev/
- kube-prometheus-stack Helm chart – https://github.com/prometheus-community/helm-charts
- Grafana documentation – https://grafana.com/docs/
- Spring Boot Actuator – https://docs.spring.io/spring-boot/reference/actuator/
- Micrometer – https://micrometer.io/docs
- Helm documentation – https://helm.sh/docs/
- AWS EC2 documentation – https://docs.aws.amazon.com/ec2/
- Course textbooks: *Kubernetes Essentials* (Code Academy); *Prometheus: Up & Running* (Brian Brazil); *End-to-End Observability with Grafana* (Yeruva, Ramu)
