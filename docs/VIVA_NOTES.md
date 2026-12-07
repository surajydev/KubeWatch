# KubeWatch – Viva Notes (only what this project uses)

> Every topic below is **used in the project**. Each one has: **What it is** → **How my project uses it** (real values from the files) → **Deeper points** (for follow-up questions) → **Questions**.
> Course: INT334 – Enterprise Application Automation.

---

## 1. The project in one minute

> "KubeWatch is a Kubernetes monitoring and alerting platform. A Spring Boot application is packaged with Docker and deployed on a Minikube Kubernetes cluster with 2 replicas, a Service, a ConfigMap, health probes and an autoscaler. The monitoring stack – Prometheus, Alertmanager and Grafana – is installed with one Helm chart and configured through the Prometheus Operator. Prometheus scrapes the app and the cluster every 15 seconds, Grafana and my own dashboard display the data, and 10 alert rules notify Alertmanager, which sends the alerts back to the application's webhook. Kubernetes self-heals, autoscales and performs zero-downtime rolling updates, and I demonstrated each of these live. Finally, I deployed the whole platform on an AWS EC2 server, so anyone can open the live dashboard and Grafana from a browser."

### Architecture

```
Browser ──port-forward──► Service kubewatch-app (ClusterIP :8080)
                                   │ load balancing (kube-proxy)
                           ┌───────┴───────┐
                         Pod 1           Pod 2        (namespace: kubewatch, HPA 2–5 pods)
                           │  /actuator/prometheus  │
                           └───────┬───────┘
                      ServiceMonitor (selects the Service)
                                   │
        ┌──────────────── namespace: monitoring (Helm: kube-prometheus-stack) ───────────────┐
        │ Prometheus ◄── node-exporter (node) ◄── kube-state-metrics (K8s objects)          │
        │     │      ◄── kubelet/cAdvisor (pod CPU, memory)                                  │
        │     ├──► Grafana (dashboards)                                                      │
        │     └──► Alertmanager ──webhook──► app /api/alerts/webhook                        │
        └─────────────────────────────────────────────────────────────────────────────────────┘
metrics-server ──► HPA ──► Deployment replicas
```

| Flow | Path |
|------|------|
| App metrics | Spring Boot + Micrometer → `/actuator/prometheus` → ServiceMonitor → Prometheus → Grafana / KubeWatch dashboard |
| Cluster metrics | node-exporter + kube-state-metrics + cAdvisor → Prometheus |
| Alerting | PrometheusRule (10 rules) → Prometheus → Alertmanager → app webhook |
| Autoscaling | metrics-server → HPA → Deployment |

### Versions
Java 21 · Spring Boot 3.2.5 · Docker 29 · Minikube (Kubernetes v1.35.1, Docker driver) · Helm v4 · kube-prometheus-stack 93.11.0 (Operator v0.95.2) · Prometheus v3.15.1 · Alertmanager v0.34.1 · Grafana 13.3.2

---

## 2. The application (Spring Boot)

**What it does:** a small REST API whose job is to produce realistic signals (traffic, latency, errors, CPU) to monitor, alert on and scale.

| Endpoint | Purpose |
|----------|---------|
| `/` | KubeWatch web dashboard |
| `/api/info`, `/api/health` | Name, version, pod name, uptime, JVM memory |
| `/api/metrics-demo` | Simulated 10–100 ms of work |
| `/api/error-demo` | Always returns HTTP 500 |
| `/api/dashboard` | Data for the dashboard (runs PromQL queries against Prometheus) |
| `/api/alerts/webhook` | Receives alerts from Alertmanager |
| `/api/traffic`, `/api/load`, `/api/chaos/liveness`, `/api/chaos/readiness` | Demo tools |
| `/actuator/health/liveness`, `/actuator/health/readiness` | Used by Kubernetes probes |
| `/actuator/prometheus` | All metrics in Prometheus format |

**Spring Boot Actuator:** adds production endpoints (health, metrics, info). We expose `health, prometheus, info, metrics`.
**Micrometer:** the metrics library inside Spring Boot ("SLF4J for metrics"). It measures HTTP requests and JVM internals automatically and lets me create my own metrics. The Prometheus registry turns them into Prometheus text format.

**Custom metrics I created (`HomeController.java`):**
- `kubewatch_requests_total` – counter, demo requests
- `kubewatch_errors_total` – counter, simulated errors
- `kubewatch_processing_duration` – timer (histogram) for the demo work
- `kubewatch_alert_notifications_total` – counter of alerts received from Alertmanager (labels: alertname, status, severity)

**Common tags:** every metric has `application="kubewatch-app"` (set in `application.yaml` and `MetricsConfig.java`) – that's why PromQL filters on it.

**Histogram for latency:** `management.metrics.distribution.percentiles-histogram.http.server.requests: true` makes Micrometer publish `http_server_requests_seconds_bucket`. Without it, p95 latency cannot be calculated (the Grafana panel was empty before I fixed this).

**Health groups:** `management.endpoint.health.probes.enabled: true` creates `/actuator/health/liveness` and `/readiness`. Spring Boot keeps a **LivenessState** (CORRECT/BROKEN) and **ReadinessState** (ACCEPTING_TRAFFIC/REFUSING_TRAFFIC). My chaos endpoints change these states to demo probe failures.

**Graceful shutdown:** `server.shutdown: graceful` – on stop, the app finishes in-flight requests before exiting.

**Questions**
- *Why is the app so simple?* The subject is automation and monitoring; the app only needs to generate signals.
- *What is Actuator / Micrometer?* Actuator exposes health/metrics endpoints; Micrometer collects metrics and exports them in Prometheus format.
- *How does the app know its version and pod name?* Version from the `APP_VERSION` env var baked into the image (else build-info); pod name from `HOSTNAME`, which Kubernetes sets to the pod name.

---

## 3. Containerization with Docker

**What it is:** a container packages the app with its runtime and libraries and runs isolated on a shared OS kernel (Linux **namespaces** isolate what it sees, **cgroups** limit CPU/memory). Lighter and faster than a VM. An **image** is the read-only template (made of **layers**); a **container** is a running instance.

**My Dockerfile (`app/Dockerfile`) – multi-stage build:**
```dockerfile
FROM eclipse-temurin:21-jdk-alpine AS builder      # stage 1: has JDK + Maven wrapper
COPY pom.xml, .mvn, mvnw → RUN ./mvnw dependency:go-offline   # cached dependency layer
COPY src → RUN ./mvnw package -DskipTests           # builds the JAR

FROM eclipse-temurin:21-jre-alpine                  # stage 2: only a JRE (small)
ARG/ENV APP_VERSION=1.0.0                           # version label
ENV JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=60.0 -XX:+ExitOnOutOfMemoryError"
RUN adduser appuser → USER appuser                  # non-root
COPY --from=builder /build/target/*.jar app.jar
EXPOSE 8080
HEALTHCHECK ... /actuator/health/liveness
ENTRYPOINT ["java","-jar","app.jar"]
```

**Deeper points**
- **Multi-stage:** the final image has no JDK/Maven/source → smaller, faster to pull, fewer vulnerabilities.
- **Layer caching:** `pom.xml` is copied and dependencies downloaded *before* the source code, so code changes don't re-download dependencies.
- **Retry:** the dependency step retries once, because DNS inside build containers can fail right after Docker starts.
- **Non-root user:** if the app is compromised, the attacker isn't root in the container.
- **`JAVA_TOOL_OPTIONS` vs `JAVA_OPTS`:** the JVM reads `JAVA_TOOL_OPTIONS` automatically; `JAVA_OPTS` needs a shell script. The original project set `JAVA_OPTS`, which was silently ignored – I fixed this.
- **`MaxRAMPercentage=60`:** heap = 60 % of the *container* memory limit (512Mi → ~307 MB), leaving room for non-heap memory (metaspace, threads).
- **`.dockerignore`:** excludes `target/`, `.git`, etc. from the build context (it must *not* exclude `.mvn`/`mvnw`, which the build needs – that was a bug I fixed).
- **`HEALTHCHECK`** is for plain Docker; Kubernetes ignores it and uses its own probes.

**Building for Minikube:** `minikube docker-env` points my Docker CLI at Minikube's own Docker daemon, so `docker build -t kubewatch-app:1.0.0 ./app` puts the image *directly inside* the cluster – no registry needed. That's why the Deployment uses `imagePullPolicy: Never`.

**Questions**
- *Image vs container?* Template vs running instance.
- *Why multi-stage?* Small, secure runtime image.
- *Why `imagePullPolicy: Never`?* The image only exists inside Minikube; Kubernetes must not try to download it.
- *How did you make version 1.0.1?* `docker build --build-arg APP_VERSION=1.0.1 -t kubewatch-app:1.0.1`.

---

## 4. Kubernetes architecture (as used in my demos)

**Kubernetes:** a container orchestrator. You declare the **desired state** in YAML; **controllers** run a **reconciliation loop** that keeps the **actual state** equal to it.

| Component | Role | Where it shows up in my project |
|-----------|------|--------------------------------|
| **kube-apiserver** | Front door; every kubectl command and component talks to it | All `kubectl` commands; Prometheus service discovery reads it |
| **etcd** | Database of the cluster state | Stores my Deployment, Service, HPA, ConfigMap… |
| **kube-scheduler** | Chooses a node for each new pod (uses resource *requests*) | Places pods created by self-healing, HPA and rollouts |
| **kube-controller-manager** | Runs controllers (Deployment, ReplicaSet, HPA…) | Recreates deleted pods, runs rollouts, runs the HPA |
| **kubelet** (node) | Starts containers, runs probes, exposes cAdvisor metrics | Restarts the container when liveness fails; source of pod CPU/memory metrics |
| **kube-proxy** (node) | Implements Services (load-balancing rules) | Spreads traffic across my pods (47/53) |
| **Container runtime** | Runs containers | Docker inside Minikube |

**Minikube runs one node that is both control plane and worker** (`kubectl get nodes` → role `control-plane`).

**Explain a demo through the architecture (strong answer):**
- *Pod deleted* → ReplicaSet controller sees 1 of 2 → creates a pod via apiserver → scheduler picks the node → kubelet starts it.
- *Liveness fails* → kubelet restarts the container (same pod, restart count +1).
- *Load* → HPA controller reads metrics-server → updates Deployment replicas → new pods scheduled.

**Questions**
- *What happens when you run `kubectl apply`?* kubectl sends the YAML to the apiserver → stored in etcd → controllers notice the change and act.
- *What is the reconciliation loop?* Controllers continuously compare desired vs actual state and fix differences – the basis of self-healing.

---

## 5. Minikube and kubectl

**Minikube:** creates a local Kubernetes cluster. I use the **Docker driver** (the "node" is a Docker container). Commands I used:
```powershell
minikube start --driver=docker --cpus=4 --memory=6144
minikube addons enable metrics-server     # resource metrics for HPA and kubectl top
minikube docker-env                       # build images inside the cluster
minikube image load <image>               # copy an image from Windows Docker into Minikube
minikube status / minikube stop
```
**Addon:** optional component Minikube can install; I use **metrics-server**.

**kubectl and contexts:** kubectl reads `~/.kube/config`, which contains clusters, users and **contexts** (cluster + user + namespace). My PC has `minikube` and `docker-desktop` contexts; `setup.bat` runs `kubectl config use-context minikube`.
```powershell
kubectl config get-contexts
kubectl config current-context
```

**kubectl commands I used:** `get, describe, apply, delete, logs, exec, top, scale, rollout status/history/undo, set image, annotate, port-forward, wait`.

**Questions**
- *Why Minikube?* Full Kubernetes API on one laptop, free; the same YAML and Helm charts work on any cluster.
- *What is a context?* A named combination of cluster, user and namespace that kubectl uses.

---

## 6. Kubernetes objects I used

### 6.1 Namespace
Virtual cluster for grouping and isolation. Mine: **`kubewatch`** (app objects) and **`monitoring`** (Prometheus stack). Names must be unique only inside a namespace; DNS names include the namespace (`kubewatch-app.kubewatch.svc.cluster.local`).

### 6.2 Pod
Smallest deployable unit: one or more containers sharing an IP and storage. Pods are **temporary** – when replaced they get a new name and IP (which is why we need Services). My pods have one container each: `kubewatch-app-<replicaset-hash>-<random>`.

### 6.3 ReplicaSet
Keeps a set number of identical pods running. Created and managed by the Deployment – **one ReplicaSet per version** of the pod template. Old ReplicaSets are kept (scaled to 0), which makes rollback possible (`revisionHistoryLimit: 5`).

### 6.4 Deployment (`k8s/deployment.yaml`)
Manages ReplicaSets and adds **rolling updates** and **rollback**.
```yaml
replicas: 2
selector: {matchLabels: {app: kubewatch-app}}
strategy: {type: RollingUpdate, rollingUpdate: {maxSurge: 1, maxUnavailable: 0}}
template:  # pod blueprint
  containers:
    image: kubewatch-app:1.0.0, imagePullPolicy: Never, port 8080 named "http"
    envFrom: ConfigMap kubewatch-config
    env: POD_NAMESPACE from the Downward API
    resources: requests 250m / 384Mi, limits 500m / 512Mi
    startupProbe / readinessProbe / livenessProbe
    lifecycle.preStop: sleep 5
  terminationGracePeriodSeconds: 30
```

**Rolling update (`maxSurge: 1, maxUnavailable: 0`):**
1. Create 1 new pod (surge) → wait until it passes **readiness**.
2. Only then terminate 1 old pod.
3. Repeat → capacity never drops below 2 → **zero downtime** (measured: 41 s, never below 2 available).

**Rollback:** `kubectl rollout undo` scales the previous ReplicaSet back up. `kubectl rollout history` lists revisions with the **change-cause** annotation.

**Questions**
- *Deployment vs ReplicaSet?* ReplicaSet keeps N pods; Deployment manages ReplicaSets and adds updates/rollback.
- *What does maxSurge/maxUnavailable mean?* Max extra pods during an update / max pods allowed to be unavailable.
- *What triggers a rollout?* Any change to the pod template (image, env, annotations) – e.g. `kubectl set image` or `kubectl rollout restart`.
- *Why didn't `kubectl apply` restart pods after rebuilding the same 1.0.0 tag?* The template didn't change, so `setup.bat` runs `kubectl rollout restart`.

### 6.5 YAML manifests and declarative management
Every manifest: `apiVersion`, `kind`, `metadata` (name, namespace, labels, annotations), `spec` (desired state). `kubectl apply -f` is **declarative**: Kubernetes works out the difference and makes only the needed changes; re-applying the same file changes nothing.

### 6.6 Labels, selectors and annotations
- **Label** `app: kubewatch-app` on the Deployment, pods and Service.
- **Selectors** use it: Deployment → its pods; Service → pods to send traffic to; ServiceMonitor → the Service to scrape. **One label links Deployment → Service → Prometheus.**
- **Annotations** hold non-identifying info: `kubernetes.io/change-cause` (rollout history); in the Helm chart `checksum/config` (restarts pods when the ConfigMap changes).

### 6.7 ConfigMap and the Downward API
**ConfigMap `kubewatch-config`** (non-sensitive configuration, injected with `envFrom` as environment variables):
| Key | Value | Used for |
|-----|-------|----------|
| `PROMETHEUS_URL` | `http://monitoring-kube-prometheus-prometheus.monitoring.svc.cluster.local:9090` | Dashboard API queries Prometheus |
| `SERVICE_URL` | `http://kubewatch-app.kubewatch.svc.cluster.local:8080` | Traffic generator goes through the Service |
| `CHAOS_ENABLED` | `"true"` | Turns demo endpoints on/off |
| `MANAGEMENT_ENDPOINTS_WEB_EXPOSURE_INCLUDE` | `health,prometheus,info,metrics` | Actuator endpoints |

Spring Boot maps env vars to properties automatically (`PROMETHEUS_URL` → `kubewatch.prometheus-url`). Env vars are read **at start-up** → after changing a ConfigMap you must restart pods (`kubectl rollout restart`).
A second ConfigMap, `kubewatch-grafana-dashboard`, stores the Grafana dashboard JSON (Section 12).

**Downward API:** passes pod information into the container: `POD_NAMESPACE` from `metadata.namespace`.

### 6.8 Probes (health checks)
| Probe | Path | Settings | On failure |
|-------|------|----------|-----------|
| **Startup** | `/actuator/health/liveness` | initialDelay 15 s, every 5 s, 20 failures (~115 s max) | Other probes wait until it passes – protects slow JVM start-up |
| **Readiness** | `/actuator/health/readiness` | every 5 s, 2 failures | Pod removed from the Service endpoints – **no traffic, no restart** |
| **Liveness** | `/actuator/health/liveness` | every 10 s, 3 failures (~30 s) | kubelet **restarts the container** |

**Demos:** "Fail readiness" → pod shows 0/1, leaves the Service, comes back after 45 s. "Fail liveness" → `/liveness` returns 503 → event "failed liveness probe, will be restarted" → restart count +1.

**Questions**
- *Why a startup probe?* Without it, liveness could kill the JVM before it finishes starting.
- *Readiness vs liveness?* Readiness = "can I take traffic?"; liveness = "am I alive or stuck?".
- *Restart vs new pod?* Liveness failure restarts the container in the same pod (count +1); deleting a pod creates a new pod (count 0).

### 6.9 Graceful shutdown
When a pod is terminated: it is removed from the Service → `preStop: sleep 5` gives kube-proxy time to stop sending traffic → SIGTERM → Spring Boot finishes in-flight requests (`server.shutdown: graceful`) → exits within `terminationGracePeriodSeconds: 30`.

---

## 7. Services and networking

**Why a Service:** pod IPs change. A Service gives a **stable virtual IP + DNS name** and **load-balances** across all **ready** pods matching its selector.

**My Service (`k8s/service.yaml`):** type **ClusterIP** (reachable only inside the cluster), port `8080` → `targetPort: http` (the named container port).

**How it works:**
- The Service selects pods → Kubernetes maintains **EndpointSlices** listing the ready pod IPs (`kubectl get endpointslices -n kubewatch`).
- **kube-proxy** programs rules so traffic to the Service IP is spread across those pod IPs.
- **Cluster DNS** (CoreDNS) resolves `kubewatch-app.kubewatch.svc.cluster.local` (`<service>.<namespace>.svc.cluster.local`). Alertmanager and the traffic generator use this name.
- A pod that fails readiness is removed from the EndpointSlice → gets no traffic.

**Proof:** "Send traffic" sends 100 requests to the Service's DNS name from inside the cluster → split **47 / 53**. A new TCP connection per request (`Connection: close`) lets kube-proxy choose a pod each time.

**`kubectl port-forward`:** tunnels a laptop port into the cluster (8080 app, 9090 Prometheus, 3000 Grafana, 9093 Alertmanager). `port-forward svc/...` connects to **one** pod, so it doesn't load-balance – that's why the traffic generator calls the Service from inside. My `port-forward.bat` reconnects automatically when a pod is replaced.

**Questions**
- *Why ClusterIP?* Nothing needs public access; the browser reaches it via port-forward.
- *What is an EndpointSlice?* The list of ready pod IPs behind a Service.
- *How does Alertmanager reach the app?* Through the Service DNS name, across namespaces.

---

## 8. Resources, requests and limits

| | CPU | Memory |
|---|---|---|
| **Request** (guaranteed; used by the scheduler; baseline for HPA %) | `250m` (0.25 core) | `384Mi` |
| **Limit** (maximum) | `500m` | `512Mi` |

- Over the **CPU limit** → throttled (slowed). My CPU-load demo pins one pod at exactly **500m**.
- Over the **memory limit** → container killed (**OOMKilled**) and restarted. `ExitOnOutOfMemoryError` makes Java exit cleanly in that case.
- **QoS class:** requests < limits → **Burstable** (Guaranteed = requests equal limits; BestEffort = none set).
- Why 250m and not 100m: with 100m, the normal JVM start-up burst (~350m) looked like 350 % and the HPA scaled out for no reason.

---

## 9. Horizontal Pod Autoscaler (HPA) and metrics-server

**metrics-server:** a Minikube addon collecting live CPU/memory from each kubelet; provides the **resource metrics API** used by the HPA and `kubectl top`. Data refreshes roughly every minute on Minikube.

**My HPA (`k8s/hpa.yaml`):**
```yaml
minReplicas: 2, maxReplicas: 5
metrics: cpu, target averageUtilization 70   # % of the CPU REQUEST, averaged over pods
behavior:
  scaleUp:   stabilizationWindowSeconds: 60, max +2 pods / 30 s
  scaleDown: stabilizationWindowSeconds: 60, max −1 pod / 30 s
```
**Formula:** `desiredReplicas = ceil(currentReplicas × currentUtilization / targetUtilization)`
Example from my demo: one pod at 500m (200 % of 250m), one idle → average ≈ 101 % → `ceil(2 × 101 / 70) = 3`.

**Stabilisation window:** the HPA uses the *lowest* recommendation in the last 60 s for scale-up, so CPU must stay high for a full minute – ignoring JVM start-up spikes. For scale-down it waits 60 s before removing pods.

**Why CPU only:** the JVM keeps its heap after load ends, so memory never falls → a memory target would scale out and never scale in (the original config sat at 5 pods while idle).

**Result:** CPU load → `101%/70%` → **2 → 3 replicas** after ~2 min 13 s (metrics-server delay + 60 s window). Event: *"New size: 3; reason: cpu resource utilization (percentage of request) above target"*.

**Interaction with manual scaling:** if the Deployment is scaled to 0, the HPA stops acting (used for the outage demo).

---

## 10. Helm

**What it is:** the package manager for Kubernetes.
- **Chart:** a package of templated YAML: `Chart.yaml` (name, version), `values.yaml` (settings), `templates/`.
- **Templates:** Go templates, e.g. `{{ .Values.replicaCount }}`, `{{ .Chart.Name }}`, `{{- if .Values.autoscaling.enabled }}`.
- **Release:** an installed chart with a name and **revisions**; `helm upgrade` creates a new revision, `helm rollback` returns to an old one.
- **Values override:** `-f values.yaml` or `--set key=value`.

**Use 1 – monitoring stack:**
```powershell
helm upgrade --install monitoring kube-prometheus-stack-93.11.0.tgz `
  -n monitoring --create-namespace -f monitoring/values.yaml --wait --timeout 15m
```
One command installs: Prometheus Operator, Prometheus, Alertmanager, Grafana, node-exporter (DaemonSet), kube-state-metrics, the CRDs, RBAC for them, default alert rules and default dashboards. Release `monitoring` is at **revision 2** (I upgraded it to change Alertmanager routing).

**Key settings in my `monitoring/values.yaml`:**
| Setting | Value | Why |
|---------|-------|-----|
| `scrapeInterval` / `evaluationInterval` | 15s | How often to scrape / evaluate rules |
| `retention` | 2d | Keep 2 days of data (laptop disk) |
| `serviceMonitorSelectorNilUsesHelmValues` | false | Discover **all** ServiceMonitors, not only ones labelled `release: monitoring` |
| `ruleSelectorNilUsesHelmValues` | false | Same for PrometheusRules |
| Prometheus/Alertmanager image tags | v3.15.1 / v0.34.1 | Pinned (already downloaded, reproducible) |
| `grafana.adminPassword` | kubewatch-admin | Login |
| `grafana.sidecar.dashboards.label` | grafana_dashboard | Auto-load dashboards from ConfigMaps |
| `kubeControllerManager/Scheduler/Etcd/Proxy.enabled` | false | On Minikube these listen on localhost only → would cause false "down" alerts |
| `alertmanager.config` | routes, receivers, inhibit rules | Section 11.4 |

**Use 2 – my own chart (`helm/kubewatch-app/`):** templates for Deployment, Service, HPA, ConfigMap, ServiceMonitor and an optional Namespace (`createNamespace: false` by default, so it works with `--create-namespace`). The `checksum/config` annotation is the SHA-256 of the rendered ConfigMap – when config changes, the checksum changes and Helm rolls the pods. Checked with `helm lint` and `helm template`.

**Questions**
- *Why Helm instead of plain YAML for monitoring?* The stack is ~30+ objects with dependencies; Helm installs, versions, upgrades and rolls back them as one release.
- *Chart vs release?* Chart = package; release = installed instance.
- *Why pin the chart version?* Reproducible installs; settings change between major versions.
- *How do you change config?* Edit `values.yaml` → `helm upgrade` → new revision.

---

## 11. Prometheus

### 11.1 Monitoring basics
- **Metrics** = numbers over time (this project). Logs = `kubectl logs` (used for alert evidence).
- **Golden signals**, all on my dashboard: **latency** (p95), **traffic** (req/s), **errors** (5xx %), **saturation** (CPU/memory vs limits).

### 11.2 Prometheus architecture
- **Pull model:** Prometheus **scrapes** each target's HTTP endpoint every 15 s. A target that can't be reached gets `up = 0`.
- **TSDB:** built-in time-series database. A **time series** = metric name + labels; each sample = timestamp + value.
- **Service discovery:** finds targets through the Kubernetes API.
- **Rule engine:** evaluates alert rules every 15 s.
- **HTTP API:** `/api/v1/query`, `/query_range`, `/alerts` – used by Grafana and by my dashboard (`PrometheusClient.java`).
- **Alertmanager:** separate component that sends notifications.
- **Retention:** 2 days; older data deleted automatically. Storage is `emptyDir` (lost if the Prometheus pod is recreated – fine for a demo).

### 11.3 The Prometheus Operator and CRDs
**Operator pattern:** a controller that manages an application using **Custom Resource Definitions (CRDs)**. The Prometheus Operator watches these CRDs and generates Prometheus/Alertmanager configuration – **I never edit `prometheus.yml` by hand.**

| CRD | Created by | Purpose |
|-----|-----------|---------|
| `Prometheus` | Helm chart | Defines the Prometheus server (StatefulSet `prometheus-…-0`) |
| `Alertmanager` | Helm chart | Defines Alertmanager (StatefulSet `alertmanager-…-0`) |
| **`ServiceMonitor`** | **me** (`monitoring/servicemonitor.yaml`) | What to scrape |
| **`PrometheusRule`** | **me** (`monitoring/prometheus-rules.yaml`) | Alert rules |

**My ServiceMonitor:**
```yaml
selector: {matchLabels: {app: kubewatch-app}}   # find the Service
namespaceSelector: {matchNames: [kubewatch]}
endpoints:
  - port: http                    # named Service port
    path: /actuator/prometheus
    interval: 15s
    scrapeTimeout: 10s
```

### 11.4 Service discovery – how my pods are found
ServiceMonitor → selects the Service by label → Prometheus reads the Service's **endpoints** from the Kubernetes API → scrapes **every pod IP** behind it → adds labels `namespace`, `pod`, `service`, `container`, `endpoint`, `instance`, `job="kubewatch-app"`. New pods (HPA, self-healing, rollout) are discovered automatically. Prometheus has a **ClusterRole** (created by the chart) that allows it to list and watch pods/endpoints.
**Show:** Prometheus → Status → Target health → `serviceMonitor/kubewatch/kubewatch-app-monitor/0` → **2/2 UP**.

### 11.5 Where metrics come from
| Source | Type | Example metrics |
|--------|------|-----------------|
| My app (Micrometer) | `/actuator/prometheus` | `http_server_requests_seconds_*`, `jvm_memory_used_bytes`, `kubewatch_*` |
| **node-exporter** | DaemonSet (one per node) | `node_cpu_seconds_total`, `node_memory_MemAvailable_bytes`, disk, network |
| **kube-state-metrics** | Reads the K8s API | `kube_pod_status_ready`, `kube_pod_container_status_restarts_total`, `kube_deployment_status_replicas_available`, `kube_horizontalpodautoscaler_status_current_replicas`, `kube_pod_container_resource_limits` |
| **kubelet / cAdvisor** | Built into kubelet | `container_cpu_usage_seconds_total`, `container_memory_working_set_bytes` |

**Exporter:** a program that exposes another system's data in Prometheus format.
**Minikube detail:** cAdvisor there only has **pod-level** series (`container=""`), so my CPU/memory queries use `pod=~"kubewatch-app-.*", container=""`.

### 11.6 Metric types
| Type | Behaviour | Mine | Query with |
|------|-----------|------|-----------|
| **Counter** | Only increases; resets to 0 on restart | `kubewatch_requests_total`, `http_server_requests_seconds_count` | `rate()`, `increase()` |
| **Gauge** | Up and down | `jvm_memory_used_bytes`, `up` | directly, `avg/max` |
| **Histogram** | Counts values into buckets (`_bucket{le="0.1"}`), plus `_sum` and `_count` | `http_server_requests_seconds` | `histogram_quantile()` |

**Why histogram, not summary:** histogram buckets can be **added across pods**, then the percentile is computed in Prometheus. Percentiles calculated inside each pod (summaries) cannot be averaged correctly.

### 11.7 The `up` metric
Prometheus creates `up{job, instance}` for every target: 1 = last scrape succeeded, 0 = failed. My `KubeWatchAppDown` alert and the dashboard's "Availability" tile are based on it.

---

## 12. PromQL (queries I actually use)

| Syntax | Meaning |
|--------|---------|
| `metric{label="x"}` | Select series; `=~` regex match, `!~` regex exclude |
| `[5m]` | Range vector: samples from the last 5 minutes |
| `rate(c[1m])` | Per-second increase of a counter (handles restarts) |
| `increase(c[10m])` | Total increase over the window |
| `sum by (pod) (...)` | Aggregate and keep only the `pod` label |
| `histogram_quantile(0.95, ...)` | 95th percentile from buckets |
| `or vector(0)` | Return 0 when the left side has no data |
| `a / b`, `> 0.1` | Arithmetic and comparison (comparison filters for alerts) |

```promql
# 1. Request rate per pod (business traffic only)
sum by (pod) (rate(http_server_requests_seconds_count{application="kubewatch-app", uri!~"/actuator.*"}[1m]))

# 2. Error ratio – HighErrorRate fires above 0.1 (10 %)
sum(rate(http_server_requests_seconds_count{application="kubewatch-app", uri!~"/actuator.*", status=~"5.."}[5m]))
  / sum(rate(http_server_requests_seconds_count{application="kubewatch-app", uri!~"/actuator.*"}[5m]))

# 3. p95 latency
histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket{application="kubewatch-app", uri!~"/actuator.*"}[5m])))

# 4. App down, also when there are 0 pods
(sum(up{job="kubewatch-app"}) or vector(0)) == 0

# 5. Pod CPU (pod-level cAdvisor series)
sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="kubewatch", pod=~"kubewatch-app-.*", container=""}[2m]))

# 6. Container restarts in the last 10 minutes
increase(kube_pod_container_status_restarts_total{namespace="kubewatch", container="kubewatch-app"}[10m]) > 0
```

**Deeper points**
- **Why exclude `/actuator.*`?** Probes and scrapes are HTTP requests too, and always succeed; counting them hides real errors.
- **Why `sum by (le)` before `histogram_quantile`?** It adds the buckets of all pods/URIs together while keeping the bucket boundary `le`, so the percentile covers the whole app.
- **Why `or vector(0)`?** With 0 pods there are no targets, so `up == 0` returns *nothing* and the alert never fires.
- **A subtle `rate()` behaviour I found:** a counter series is created at its first value. `rate()` needs two samples, so a single burst right after a pod starts is invisible. My error injection therefore spreads errors over 90 s.

---

## 13. Alerting – rules and Alertmanager

### 13.1 Alert rules (`PrometheusRule`)
```yaml
- alert: KubeWatchAppHighErrorRate
  expr: <error ratio> > 0.1
  for: 2m                               # must stay true for 2 min
  labels: {severity: warning, application: kubewatch-app}
  annotations: {summary: ..., description: "{{ $value | humanizePercentage }} ..."}
```
**States:** `inactive` → **`pending`** (expression true, waiting for `for`) → **`firing`** (sent to Alertmanager) → resolved.
**`for`** avoids alerting on short spikes (flapping).

**My 10 rules (3 groups):**
| Alert | Condition | Severity |
|-------|-----------|----------|
| KubeWatchAppDown | `(sum(up) or vector(0)) == 0` for 1 min | critical |
| KubeWatchAppHighErrorRate | 5xx ratio > 10 % for 2 min | warning |
| KubeWatchHighLatency | p95 > 500 ms for 5 min | warning |
| KubeWatchHighCPU | CPU > 80 % of limits for 5 min | warning |
| KubeWatchHighMemory | memory > 85 % of limits for 5 min | warning |
| KubeWatchJVMHeapHigh | heap > 90 % of max for 5 min | warning |
| KubeWatchPodRestarted | any restart in 10 min | warning |
| KubeWatchPodCrashLooping | ≥ 3 restarts in 30 min | critical |
| KubeWatchPodNotReady | running but not ready for 2 min | warning |
| KubeWatchReplicasMismatch | available ≠ desired for 3 min | warning |

The chart also adds **default rules** (Kubernetes, node, Prometheus self-monitoring), e.g. `Watchdog` (always firing – proves the alerting pipeline works), `AlertmanagerFailedToSendAlerts`.

### 13.2 Alertmanager
Receives firing alerts from Prometheus and decides **who gets notified, how and when**.

**My configuration (`monitoring/values.yaml → alertmanager.config`):**
```yaml
route:
  receiver: kubewatch-app                 # default
  group_by: [alertname, namespace]        # one notification per group
  group_wait: 10s                         # wait to collect alerts of a new group
  group_interval: 1m                      # wait before sending updates for a group
  repeat_interval: 1h                     # re-send if still firing
  routes:
    - alertname =~ "Watchdog|InfoInhibitor" → receiver "null"
    - alertname = "KubeWatchAppDown"       → receiver "null"
    - severity = "critical"                → kubewatch-app, group_wait 5s
receivers:
  - name: "null"                           # discard
  - name: kubewatch-app
    webhook_configs:
      - url: http://kubewatch-app.kubewatch.svc.cluster.local:8080/api/alerts/webhook
        send_resolved: true
inhibit_rules:
  - critical suppresses warning with the same alertname + namespace
  - KubeWatchAppDown suppresses all other kubewatch-app alerts
```

| Concept | Meaning |
|---------|---------|
| **Routing tree** | Alerts go down the route tree; the first matching child route decides the receiver |
| **Receiver** | Where notifications go (webhook here; email/Slack/PagerDuty also possible) |
| **Grouping** | Many alerts of the same kind → one notification |
| **Inhibition** | Suppress alerts while a more important related alert fires |
| **Silences** | Temporarily mute alerts (Alertmanager UI → New Silence) |
| **send_resolved** | Also notify when the alert ends |

**Why route AppDown to `null`?** The app can't receive a notification about its own outage – Alertmanager kept failing to deliver it, which triggered `AlertmanagerClusterFailedToSendAlerts` (critical). In production this route would go to email/Slack/pager. Verified with `amtool config routes test`.

**The app's webhook (`AlertWebhookController.java`):** logs `ALERT FIRING` / `ALERT RESOLVED` (`kubectl logs`), counts `kubewatch_alert_notifications_total` and keeps the last 50 alerts at `/api/alerts/received`.

**Alertmanager "Cluster Status: disabled":** clustering = several Alertmanager replicas sharing state (gossip between "peers") for high availability. I run **one** replica, so it is disabled – expected on single-node Minikube. Production: `alertmanager.alertmanagerSpec.replicas: 3`.

**Questions**
- *What does Alertmanager do that Prometheus doesn't?* Grouping, de-duplication, routing, inhibition, silencing, sending.
- *Pending vs firing?* Pending = condition true but `for` not yet reached.
- *What is Watchdog?* An always-firing alert proving the alert pipeline works end to end.

---

## 14. Grafana

**What it is:** a visualisation tool that queries data sources and shows dashboards made of panels.

**In my project:**
- Installed by the Helm chart; login **admin / kubewatch-admin**.
- **Data source:** Prometheus, auto-provisioned by the chart (uid `prometheus`). This is "connecting Grafana with Prometheus".
- **Dashboard provisioning (dashboards as code):** the Grafana pod has a **sidecar container** (`k8s-sidecar`) that watches all namespaces for ConfigMaps labelled `grafana_dashboard=1` and writes their JSON into `/tmp/dashboards`, where Grafana loads them. `setup.bat` creates the ConfigMap from `monitoring/grafana-dashboards/kubewatch-dashboard.json`.
- **Home dashboard:** `grafana.ini → dashboards.default_home_dashboard_path` points to the KubeWatch dashboard.
- **Backup/restore:** the dashboard JSON lives in Git; re-applying the ConfigMap restores it.

**My dashboard – 4 rows, 12 panels:**
| Row | Panels |
|-----|--------|
| Application Health (stat panels) | App status (UP/DOWN per pod), running pods, restarts (1 h), error rate % |
| HTTP Metrics (time series) | Request rate by URI, p95 latency, 4xx/5xx, custom counters |
| JVM Metrics | Heap and non-heap memory per pod |
| Kubernetes Resources | Pod CPU and memory |

**Deeper points**
- **Stat panels use instant queries** (current value). Before my fix, "Application Status" showed 4 UP tiles for 2 pods because it included pods from earlier in the time range.
- Units, thresholds (green/yellow/red), legends by pod/URI, time range "Last 30 minutes".
- **Built-in dashboards** from the chart, e.g. *Node Exporter / Nodes* (node CPU, memory, disk, network).

**My own web dashboard (`localhost:8080`):** also built on Prometheus – the backend runs about 20 PromQL queries (`DashboardService.java`, cached 3 s) and the page refreshes every 5 s. Modes: *Live · cluster* (Prometheus reachable), *Live · this instance* (fallback to the pod's own metrics), *Demo mode* (no backend, e.g. Vercel).

---

## 15. Automation scripts

| Script | What it automates |
|--------|-------------------|
| `setup.bat` | Checks tools → starts Minikube → metrics-server → pre-loads images → builds the image → applies manifests → Helm installs monitoring (removes failed installs first) → applies ServiceMonitor, rules and dashboard → waits for rollout. Stops on the first error. |
| `preload-images.bat` | Downloads the 9 monitoring images on Windows and loads them into Minikube (in-cluster downloads were unreliable) |
| `port-forward.bat` | 4 auto-reconnecting port-forwards; closes old ones first |
| `verify.bat` | 19 PASS/FAIL checks (tools, cluster, Helm, CRDs, endpoints, Prometheus target UP) |
| `demo.bat` | Menu of all scenarios (traffic, errors, CPU load, self-heal, liveness, rolling update, rollback, outage, restore, logs) |
| `generate-traffic.bat` | Continuous background traffic |
| `cleanup.bat` | Removes everything the project installed |

---

## 16. Results (measured on my cluster)

| Scenario | Result |
|----------|--------|
| Prometheus targets | 2/2 UP |
| Load balancing | 100 requests split **47 / 53** |
| Error injection | Pending ~45 s, **firing ~2.5 min**, delivered to the app webhook |
| Autoscaling | **101 % / 70 % → 2 → 3 replicas** in ~2 min 13 s |
| Self-healing | Deleted pod replaced, **Running in ~20 s** |
| Liveness failure | Probe 503 → **container restarted** (count 2 → 3) |
| Rolling update | 1.0.0 → 1.0.1 in **41 s**, never below 2 available |
| Rollback | Back to 1.0.0 |
| Outage (scale to 0) | **KubeWatchAppDown (critical) firing in ~100 s** |

---

## 17. Problems I found and fixed (great viva stories)

| Problem | Cause | Fix |
|---------|-------|-----|
| p95 latency panel empty | No histogram buckets | `percentiles-histogram` in `application.yaml` |
| AppDown never fired at 0 pods | `up == 0` returns no data when there are no targets | `(sum(up) or vector(0)) == 0` |
| HPA at 5 pods while idle | Memory target + 100m CPU request | CPU-only, 250m request, 60 s scale-up window |
| CPU/memory charts empty | No per-container cAdvisor series on Minikube | Pod-level series (`container=""`) |
| Error burst didn't fire alert | New counter series invisible to `rate()` | Spread errors over 90 s |
| Critical "failed to send" alert | AppDown sent to the down app's webhook | Route AppDown to `null` + inhibit rule |
| JVM memory setting ignored | `JAVA_OPTS` not read by the JVM | `JAVA_TOOL_OPTIONS` |
| Docker build failed | `.dockerignore` excluded `.mvn`/`mvnw` | Removed those lines |
| Fake dashboard | Hard-coded numbers | Live dashboard on the Prometheus API |
| Grafana showed 4 UP for 2 pods | Range query in a stat panel | Instant queries |
| Monitoring install stuck | Image downloads failing inside Minikube | `preload-images.bat` |
| PC freezing / Docker crashing | C: drive full → Windows out of virtual memory | Capped Docker's VM at 6 GB, moved swap to D: |

---

## 18. Viva questions (only on what the project uses)

**Docker**
1. *Image vs container?* Read-only template (layers) vs running instance.
2. *Why multi-stage?* Final image has only the JRE and JAR – smaller and safer.
3. *Why a non-root user?* Limits damage if the container is compromised.
4. *Why `imagePullPolicy: Never`?* The image is built inside Minikube's Docker, not in a registry.

**Kubernetes core**
5. *What is the reconciliation loop?* Controllers keep actual state equal to desired state – the basis of self-healing.
6. *Pod vs Deployment vs ReplicaSet?* Pod runs containers; ReplicaSet keeps N pods; Deployment manages ReplicaSets with updates/rollback.
7. *What happens when you delete a pod?* The ReplicaSet controller creates a replacement; the scheduler places it; the kubelet starts it.
8. *Readiness vs liveness?* Readiness controls traffic; liveness restarts the container.
9. *Why a startup probe?* Gives the JVM time to start before liveness checks begin.
10. *How do labels connect your objects?* `app: kubewatch-app` – Deployment → pods, Service → pods, ServiceMonitor → Service.
11. *How does config reach the app?* ConfigMap via `envFrom` → env vars → Spring Boot properties.
12. *What is the Downward API?* Passes pod info (namespace) into the container.

**Networking & scaling**
13. *Why do we need a Service?* Pod IPs change; the Service gives a stable IP/DNS and load-balances.
14. *What does kube-proxy do?* Programs rules that spread Service traffic across ready pod IPs.
15. *What is the Service's DNS name?* `kubewatch-app.kubewatch.svc.cluster.local`.
16. *Why doesn't port-forward show load balancing?* It connects to one pod only.
17. *Request vs limit?* Request = guaranteed, used for scheduling and HPA %; limit = max (CPU throttled, memory OOMKilled).
18. *What is your QoS class?* Burstable.
19. *HPA formula?* `ceil(current × currentUtil / targetUtil)`.
20. *Why CPU-only autoscaling?* JVM memory doesn't drop after load.
21. *What is a stabilisation window?* The HPA waits for a sustained signal (60 s) before scaling.
22. *How is the rolling update zero-downtime?* maxUnavailable 0, maxSurge 1, readiness gating, preStop + graceful shutdown.
23. *How does rollback work?* The previous ReplicaSet is scaled back up.

**Helm**
24. *Chart vs release vs revision?* Package / installed instance / version of that installation.
25. *What did your Helm release install?* Operator, Prometheus, Alertmanager, Grafana, node-exporter, kube-state-metrics, CRDs, RBAC, default rules/dashboards.
26. *What is `checksum/config` for?* Restarts pods automatically when the ConfigMap changes.

**Prometheus**
27. *Pull vs push?* Prometheus pulls; a target that can't be scraped is visible as `up = 0`.
28. *What is a ServiceMonitor?* Operator CRD that tells Prometheus which Service/port/path to scrape.
29. *What is the Operator pattern?* A controller managing an app through CRDs.
30. *What is an exporter? Name yours.* Exposes metrics in Prometheus format: node-exporter, kube-state-metrics (+ cAdvisor in kubelet).
31. *node-exporter vs kube-state-metrics?* Machine metrics vs state of Kubernetes objects.
32. *Counter vs gauge vs histogram?* Only up / up-down / buckets for percentiles.
33. *Why `rate()`?* Per-second speed of a counter; handles restarts.
34. *What is retention?* How long data is kept – 2 days.

**PromQL & alerting**
35. *Explain your p95 query.* Rate of buckets over 5 min, summed by `le`, then `histogram_quantile(0.95, …)`.
36. *Why `or vector(0)`?* So the outage alert fires when no targets exist.
37. *What does `for: 2m` do?* Condition must stay true 2 minutes – avoids flapping.
38. *Pending vs firing?* Waiting for `for` vs sent to Alertmanager.
39. *What is grouping / inhibition / silencing?* Combine related alerts / suppress lower-priority alerts / mute temporarily.
40. *Where do your alerts go?* App webhook (logged + counted); AppDown → null.
41. *Why is Alertmanager cluster status "disabled"?* Single replica – no HA peers.

**Grafana**
42. *How is Grafana connected to Prometheus?* Auto-provisioned data source.
43. *How is your dashboard loaded?* Sidecar loads ConfigMaps labelled `grafana_dashboard=1`.
44. *How do you back up the dashboard?* JSON in Git + ConfigMap.
45. *Why instant queries in stat panels?* Show the current value, not every series in the time range.

---

## 19. Deployment on AWS (EC2) – the public version

### 19.1 What changed and why
On the laptop, only I could see the project (`localhost`). To let anyone open it, I moved the **same project** to a cloud server on AWS. Nothing in the app, Kubernetes YAML, Helm values or alert rules changed – I only added scripts and a few AWS-specific settings.

| | Laptop version | AWS version |
|---|---|---|
| Where Kubernetes runs | Minikube on my Windows PC | Minikube on an **EC2 server** (Ubuntu Linux) in **Mumbai (ap-south-1)** |
| Who can open it | Only me (`localhost`) | Anyone: `http://<public-IP>:8080` (dashboard) and `:3000` (Grafana) |
| Setup script | `scripts\setup.bat` | `scripts/setup.sh` (Linux version), run automatically by `scripts\aws\aws-up.ps1` |
| Access to services | `kubectl port-forward` from the laptop | `kubectl port-forward --address 0.0.0.0` as **systemd services** on the server |
| Cost | Free | ≈ USD 0.10/hour from **AWS Free Tier credits**; stopped when not in use |

### 19.2 AWS architecture
```
 Internet (any browser)
   │  :8080 dashboard, :3000 Grafana (read-only)
   ▼
 Security Group "kubewatch-sg"  (cloud firewall)
   │  22 (SSH) only from my network range + AWS EC2 Instance Connect
   ▼
 EC2 instance "kubewatch"  – m7i-flex.large (2 vCPU, 8 GB), Ubuntu 24.04, 30 GB gp3 disk
   ├─ Docker
   ├─ Minikube (Kubernetes) ── namespace kubewatch:   2–3 app pods, Service, HPA, ConfigMap
   │                        └─ namespace monitoring:  Prometheus, Alertmanager, Grafana, exporters (Helm)
   └─ systemd services: kubewatch-minikube (start on boot), kubewatch-forward (:8080),
                        kubewatch-grafana (:3000), kubewatch-traffic (background traffic)
```

### 19.3 AWS concepts I used
| Concept | What it is | In my project |
|---------|-----------|---------------|
| **EC2 instance** | A virtual server in AWS | `kubewatch`, type **m7i-flex.large** (2 vCPU, 8 GB RAM) – Free Tier eligible on my account |
| **Region** | Geographic location of AWS data centres | **ap-south-1 (Mumbai)** – closest to India, lower latency |
| **AMI** (Amazon Machine Image) | The OS image a server starts from | Official **Ubuntu 24.04** (from Canonical, owner ID 099720109477) |
| **EBS volume** | The server's disk | 30 GB **gp3** SSD, deleted together with the server |
| **Security Group** | Virtual firewall (inbound rules) | 8080 + 3000 open to everyone; **22 (SSH) only from my network and from EC2 Instance Connect** |
| **Key pair** | SSH login key (no passwords) | `kubewatch-key`; private key only on my laptop |
| **Public IP** | Internet address of the server | Changes after a stop/start (no Elastic IP, to save cost) |
| **User data / cloud-init** | A script the server runs on its first boot | `scripts/aws/cloud-init.yaml` installs Docker, Minikube, kubectl, Helm and a 2 GB swap file |
| **IAM user** | AWS identity with limited permissions | `devops-int333-admin` – the AWS CLI uses it to create and manage the server |
| **EC2 Instance Connect** | Opens a terminal in the browser from the AWS Console | Lets me run `kubectl` commands from any computer, without the key file |
| **Free Tier credits** | New-account credits ($100+) for eligible services | Pay the ≈ $0.10/hour; `aws-stop.ps1` stops billing for compute |

### 19.4 How the deployment is automated (Infrastructure as code with the AWS CLI)
`scripts\aws\aws-up.ps1` does everything in order (re-running it reuses what exists):
1. Checks the AWS account and region.
2. Creates the **key pair** and saves the private key.
3. Creates the **security group** and its rules.
4. Finds the newest **Ubuntu 24.04 AMI** and launches the **EC2 instance** with the cloud-init script.
5. Waits until the server is reachable and the tools are installed.
6. Copies the project to the server (archive + `scp`, with retries).
7. Runs `scripts/setup.sh` on the server: Minikube → build the image → deploy the app → Helm install of the monitoring stack → ServiceMonitor, alert rules, Grafana dashboard.
8. Runs `scripts/aws/expose.sh`: creates the **systemd** services that publish ports 8080 and 3000 and keep traffic flowing.

Other scripts: `aws-stop.ps1` (pause billing), `aws-start.ps1` (start again, prints the new IP), `aws-tunnel.ps1` (private SSH tunnel to Prometheus/Alertmanager), `aws-destroy.ps1` (delete everything).

**Auto-stop (cost safety):** a systemd service `kubewatch-autostop` runs at every boot and schedules `shutdown -h +30`. The instance is configured with *instance-initiated shutdown behaviour = stop*, so the OS shutdown **stops** the EC2 instance (disk and data kept) instead of terminating it. The server therefore can never run for hours by mistake. `aws-extend.ps1` (or `sudo shutdown -c`) postpones it.

**systemd** = Linux's service manager. My services start automatically when the server boots and restart themselves if they stop (`Restart=always`) – so after `aws-start.ps1` the whole demo comes back on its own.

### 19.5 Settings that differ on AWS (`monitoring/values-aws.yaml`)
- **Smaller CPU requests** for Prometheus (100m), Grafana (50m) and Alertmanager (25m): the server has only **2 CPUs**, and Kubernetes control-plane + monitoring already request ~1.6 CPU. This leaves room for the HPA to schedule a **3rd app pod** (a 4th would stay *Pending* – the scheduler has no CPU left; good point to explain requests vs capacity).
- **Grafana anonymous access as Viewer**: visitors see dashboards without logging in, but **cannot edit** (tested: edit → HTTP 403).
- **New random admin password** for Grafana (the demo password is visible in the public GitHub repo, so it must not be used on a public server). Stored only on my laptop.
- Minikube sized for the server: `--cpus=2 --memory=6144`.

### 19.6 Security decisions (Unit VI – securing monitoring tools)
| Risk | What I did |
|------|-----------|
| Anyone could SSH into the server | Port 22 open only to my network range and AWS Instance Connect; key-based login only |
| Public Grafana with a known password | Random admin password + anonymous **read-only** Viewer role |
| Prometheus and Alertmanager have no login | **Not exposed** publicly – only through an SSH tunnel |
| Unexpected AWS bill | Free-Tier eligible server, stop/destroy scripts, monthly budget alert (Billing console) |
| Demo buttons are public (my choice for the viva) | App limits damage: CPU load ≤ 5 min, HPA max 5 pods, failed pods restart automatically. In production I'd set `CHAOS_ENABLED=false`. |

### 19.7 Problems I solved during the AWS deployment
| Problem | Cause | Fix |
|---------|-------|-----|
| SSH to the server timed out | My mobile network uses **carrier-grade NAT**: websites saw IP .20 but SSH came from .240 | Allow the network's **/24 range** instead of one IP |
| A file copy failed once | Mobile connection dropped one connection | `scp` retries up to 3 times |
| Couldn't read the "latest Ubuntu" SSM parameter, couldn't create a budget | IAM user lacks `ssm:GetParameter` / `budgets:*` permissions | Look up the AMI with `ec2 describe-images` (EC2 permission only); budget created in the console |
| HPA might not fit a 3rd pod on 2 CPUs | Monitoring stack's CPU requests | `values-aws.yaml` lowers them |

### 19.8 Minikube on EC2 vs Amazon EKS (likely question!)
| | **My setup: Minikube on EC2** | **Amazon EKS** |
|---|---|---|
| Control plane | Inside Minikube on my server | Managed by AWS (highly available) |
| Nodes | 1 | Many (managed node groups) |
| Cost | ≈ $0.10/hour, Free-Tier eligible | ≈ $0.10/hour control plane + nodes + load balancer – not free |
| Public access | port-forward + Security Group | Service `type: LoadBalancer` / Ingress with AWS load balancers |
| Good for | Demo, learning, low cost | Production |

*Answer:* "I used Minikube on EC2 because it runs within the Free Tier and uses exactly the same Kubernetes API, YAML and Helm charts. Moving to EKS would only change the cluster creation – my manifests, Helm values and monitoring would deploy unchanged."

### 19.9 Questions on the AWS part
1. *Why EC2 and not EKS?* Free-Tier cost; same Kubernetes API; EKS is the production next step.
2. *What is a Security Group?* A stateful virtual firewall for the instance; I allow only 8080/3000 publicly and SSH from restricted ranges.
3. *What is cloud-init / user data?* A script run on first boot – it installs Docker, Minikube, kubectl and Helm.
4. *How do visitors reach a ClusterIP Service on EC2?* A systemd service runs `kubectl port-forward --address 0.0.0.0`, and the Security Group allows the port.
5. *What happens when you stop and start the server?* systemd starts Minikube, the port-forwards and the traffic generator automatically; the public IP changes.
6. *Why isn't Prometheus public?* It has no authentication – exposed only via SSH tunnel.
7. *How is Grafana secured?* Random admin password; anonymous users are read-only Viewers.
8. *What is EC2 Instance Connect?* Browser-based SSH from the AWS Console using a short-lived key pushed by AWS.
9. *How much does it cost?* ≈ $0.10/hour from Free Tier credits; I stop it when not in use.
10. *Why was the 4th pod Pending (if it happens)?* The node has only 2 CPUs; all CPU is already *requested*, so the scheduler can't place another 250m pod.

---

## 20. Command cheat sheet

```powershell
# Run
.\scripts\setup.bat ; .\scripts\port-forward.bat ; .\scripts\verify.bat ; .\scripts\demo.bat

# Cluster
kubectl config current-context
kubectl get nodes
kubectl get deploy,rs,pods,svc,hpa -n kubewatch -o wide
kubectl get endpointslices -n kubewatch
kubectl describe deployment kubewatch-app -n kubewatch
kubectl get events -n kubewatch --sort-by=.lastTimestamp
kubectl logs -l app=kubewatch-app -n kubewatch --tail=20
kubectl top pods -n kubewatch

# Scaling and updates
kubectl get hpa -n kubewatch -w
kubectl rollout status deployment/kubewatch-app -n kubewatch
kubectl rollout history deployment/kubewatch-app -n kubewatch
kubectl rollout undo deployment/kubewatch-app -n kubewatch

# Monitoring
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

**On AWS** (IP changes after stop/start – `aws-start.ps1` prints it):

| URL / action | What |
|-----|------|
| `http://<public-IP>:8080` | KubeWatch dashboard (public) |
| `http://<public-IP>:3000` | Grafana (public, read-only without login) |
| AWS Console → EC2 → kubewatch → Connect → EC2 Instance Connect (user `ubuntu`) | Terminal in the browser for `kubectl` / `helm` commands |
| `powershell -ExecutionPolicy Bypass -File scripts\aws\aws-start.ps1` / `aws-stop.ps1` | Start / pause the server |
| `powershell -ExecutionPolicy Bypass -File scripts\aws\aws-tunnel.ps1` | Private access to Prometheus (:9090) and Alertmanager (:9093) |
