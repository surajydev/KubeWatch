# KubeWatch: Kubernetes Monitoring and Alerting Platform

> **Course:** INT334 – Enterprise Application Automation
> **Stack:** Spring Boot 3.2 · Java 21 · Docker · Kubernetes (Minikube) · Helm · Prometheus · Grafana · Alertmanager

KubeWatch deploys a Spring Boot service on Kubernetes and monitors it end to end: the app exposes metrics, Prometheus scrapes them, Grafana and a built-in web dashboard visualise them, and alert rules fire through Alertmanager back into the app. The deployment self-heals, autoscales on CPU and rolls out new versions with zero downtime, and every one of those behaviours can be triggered live from the dashboard or `scripts\demo.bat`.

---

## 1. Architecture

```mermaid
graph LR
    subgraph user["Laptop"]
        B["Browser"]
    end
    subgraph mk["Minikube cluster"]
        subgraph kw["namespace: kubewatch"]
            SVC["Service kubewatch-app :8080"]
            P1["Pod 1"]
            P2["Pod 2 … 5"]
            HPA["HPA (CPU 70%)"]
            SM["ServiceMonitor"]
            PR["PrometheusRule (10 alerts)"]
        end
        subgraph mon["namespace: monitoring (Helm: kube-prometheus-stack)"]
            PROM["Prometheus"]
            AM["Alertmanager"]
            GRAF["Grafana"]
            KSM["kube-state-metrics"]
            NE["node-exporter"]
        end
        MS["metrics-server"]
    end
    B -- "port-forward :8080 dashboard" --> SVC
    B -- ":3000 / :9090 / :9093" --> mon
    SVC --> P1 & P2
    SM -. "selects" .-> SVC
    PROM -- "scrape /actuator/prometheus every 15s" --> P1 & P2
    KSM & NE --> PROM
    PR -. "loaded by" .-> PROM
    PROM -- "firing alerts" --> AM
    AM -- "webhook /api/alerts/webhook" --> SVC
    GRAF -- "PromQL" --> PROM
    P1 -- "/api/dashboard queries PromQL" --> PROM
    MS --> HPA --> SVC
```

| Flow | Path |
|------|------|
| App metrics | Micrometer → `/actuator/prometheus` → ServiceMonitor → Prometheus → Grafana + KubeWatch dashboard |
| Cluster metrics | kube-state-metrics (pods, restarts, HPA) + cAdvisor (CPU, memory) + node-exporter → Prometheus |
| Alerting | PrometheusRule → Prometheus → Alertmanager → webhook back into the app (logged and counted) |
| Autoscaling | metrics-server → HPA → Deployment replicas (2–5) |
| Health | startup / readiness / liveness probes → `/actuator/health/{liveness,readiness}` |

More detail: [docs/architecture.md](docs/architecture.md).

---

## 2. What's in the repo

```
app/                         Spring Boot application
  src/main/java/com/kubewatch/
    controller/              HomeController       core API (/api/info, /api/health, demo endpoints)
                             DashboardController  /api/dashboard (data for the web UI)
                             AlertWebhookController  receives Alertmanager notifications
                             TrafficController    /api/traffic  load-balanced traffic generator
                             ChaosController      /api/load, /api/chaos/*  fault injection
    service/                 PrometheusClient, DashboardService, LocalMetrics, AppInfo
  src/main/resources/
    application.yaml         Actuator, metrics histograms, kubewatch.* settings
    static/index.html        The KubeWatch web dashboard (served at /)
  Dockerfile                 Multi-stage build, non-root, container-aware JVM
k8s/                         Namespace, ConfigMap, Deployment, Service, HPA
monitoring/
  values.yaml                kube-prometheus-stack values (pinned chart 93.11.0)
  servicemonitor.yaml        tells Prometheus to scrape the app
  prometheus-rules.yaml      10 alert rules
  grafana-dashboards/        Grafana dashboard JSON (auto-loaded by setup.bat)
helm/kubewatch-app/          Same app packaged as a Helm chart (alternative to k8s/)
scripts/                     setup, port-forward, demo, generate-traffic, verify, cleanup
  aws/                       aws-up/start/stop/extend/tunnel/destroy, cloud-init, expose.sh
docs/
  DEMO_GUIDE.md              presenter script: Part A dashboard clicks, Part B kubectl steps, checklist
  EXPLAIN_TO_TEACHER.md      plain-language explanation of every part
  VIVA_NOTES.md              viva notes on the topics the project uses
  PROJECT_REPORT.md          full project report (use cases, tools, syllabus mapping)
  architecture.md            architecture details
  screenshots/               presentation screenshots with an index
```

---

## 3. Prerequisites (Windows 10/11)

**Your PC needs:** 16 GB RAM (8 GB minimum, with other apps closed), 4+ CPU cores, **≥ 15 GB free disk on the drive Docker uses**, and internet for the first run (about 1.5 GB of images are downloaded once).

| Tool | Install (PowerShell) | Check |
|------|----------------------|-------|
| Git | `winget install Git.Git` | `git --version` |
| Docker Desktop | `winget install Docker.DockerDesktop` (then start it; Settings → Resources: ≥ 6 GB memory) | `docker info` |
| Minikube | `winget install Kubernetes.minikube` | `minikube version` |
| kubectl | included with Docker Desktop (or `winget install Kubernetes.kubectl`) | `kubectl version --client` |
| Helm | `winget install Helm.Helm` | `helm version` |
| Java 21 + Maven *(optional)* | only to build/test outside Docker | `java -version` |

Open a **new** PowerShell window after installing so the tools are on the PATH.

> **macOS / Linux:** the `.bat` scripts are Windows-only; follow the *Manual setup* commands below instead (same tools, installed with Homebrew or your package manager).

---

## 4. Quick start

```powershell
git clone https://github.com/surajydev/KubeWatch.git
cd KubeWatch
# Start Docker Desktop and wait for "Engine running", then:
.\scripts\setup.bat          # ~10 min the first time: cluster, image, app, monitoring stack
.\scripts\port-forward.bat   # opens 4 auto-reconnecting port-forwards and the dashboard
.\scripts\verify.bat         # PASS/FAIL check of every component
```

| URL | What |
|-----|------|
| http://localhost:8080 | **KubeWatch dashboard** – live pods, traffic, CPU/memory, alerts, demo buttons |
| http://localhost:3000 | Grafana (`admin` / `kubewatch-admin`) – opens on the KubeWatch dashboard |
| http://localhost:9090 | Prometheus – `/targets`, `/alerts`, PromQL |
| http://localhost:9093 | Alertmanager |

Then run `.\scripts\demo.bat` for the scenarios below. The full presenter script is in **[docs/DEMO_GUIDE.md](docs/DEMO_GUIDE.md)**.

<details>
<summary>Manual setup (what setup.bat does)</summary>

```powershell
minikube start --driver=docker --cpus=4 --memory=6144
minikube addons enable metrics-server

# Build the image inside Minikube's Docker daemon (imagePullPolicy: Never)
minikube docker-env --shell powershell | Invoke-Expression
docker build --build-arg APP_VERSION=1.0.0 -t kubewatch-app:1.0.0 ./app

kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml -f k8s/deployment.yaml -f k8s/service.yaml -f k8s/hpa.yaml

helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm upgrade --install monitoring prometheus-community/kube-prometheus-stack --version 93.11.0 `
  -n monitoring --create-namespace -f monitoring/values.yaml --wait --timeout 15m

kubectl apply -f monitoring/servicemonitor.yaml -f monitoring/prometheus-rules.yaml
kubectl create configmap kubewatch-grafana-dashboard -n monitoring `
  --from-file=kubewatch-dashboard.json=monitoring/grafana-dashboards/kubewatch-dashboard.json `
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -
```
</details>

---

## 5. Application API

| Endpoint | Purpose |
|----------|---------|
| `GET /` | Web dashboard |
| `GET /api/info` | Name, version, pod name, endpoint list |
| `GET /api/health` | Status, pod name, uptime, JVM memory |
| `GET /api/metrics-demo` | Simulated 10–100 ms workload; increments `kubewatch_requests_total` |
| `GET /api/error-demo` | Always HTTP 500; increments `kubewatch_errors_total` |
| `GET /api/dashboard` | Aggregated data for the dashboard (queries Prometheus; falls back to local metrics) |
| `POST /api/alerts/webhook` | Alertmanager webhook receiver · `GET /api/alerts/received` lists recent ones |
| `POST /api/traffic?count=&kind=ok\|error[&seconds=]` | Sends requests **through the Service**; without `seconds` it reports which pod served each, with `seconds` it spreads them over time in the background |
| `POST /api/load?seconds=&threads=` | Burns CPU on the receiving pod (HPA demo) |
| `POST /api/chaos/liveness` | Fails the liveness probe → container restart |
| `POST /api/chaos/readiness?seconds=` | Fails readiness temporarily → pod leaves the Service |
| `GET /actuator/health`, `/actuator/health/{liveness,readiness}` | Probe endpoints |
| `GET /actuator/prometheus` | Metrics in Prometheus format (incl. latency histogram buckets) |

The demo endpoints are on by default for the viva; set `CHAOS_ENABLED: "false"` in `k8s/configmap.yaml` to switch them off.

---

## 6. Alert rules

| Alert | Fires when | Severity | How to trigger it |
|-------|-----------|----------|-------------------|
| KubeWatchAppDown | no instance scrapeable for 1 min (also when scaled to 0) | critical | demo.bat → 9 |
| KubeWatchAppHighErrorRate | > 10 % of requests are 5xx over 5 min, for 2 min | warning | demo.bat → 3 / "Inject 5xx errors" |
| KubeWatchHighLatency | p95 latency > 500 ms for 5 min | warning | – |
| KubeWatchHighCPU | CPU > 80 % of limits for 5 min | warning | sustained CPU load |
| KubeWatchHighMemory | working set > 85 % of limits for 5 min | warning | – |
| KubeWatchJVMHeapHigh | heap > 90 % of max for 5 min | warning | – |
| KubeWatchPodRestarted | any container restart in 10 min | warning | demo.bat → 6 / "Fail liveness" |
| KubeWatchPodCrashLooping | ≥ 3 restarts in 30 min | critical | fail liveness 3 times |
| KubeWatchPodNotReady | running but not ready for 2 min | warning | – |
| KubeWatchReplicasMismatch | available ≠ desired replicas for 3 min | warning | rollout to a missing image |

Alertmanager delivers every alert to `POST /api/alerts/webhook` on the app (see `monitoring/values.yaml`). The app logs it (`kubectl logs -l app=kubewatch-app -n kubewatch`) and counts it in `kubewatch_alert_notifications_total`. To add email or Slack, add a receiver there.

**Alert timing.** Prometheus scrapes and evaluates the rules every **15 s**. A rule must stay true for its *for* time (above) before it fires, so short blips don't alert. Alertmanager then waits `group_wait` (**10 s**, critical **5 s**) to group alerts, re-sends after `group_interval` **1 min** for new alerts in a group, and repeats a still-firing alert every **1 h**. Measured in the demo: *HighErrorRate* pending after ~30–45 s, firing after ~2.5 min; *AppDown* firing ~1.5 min after scaling to 0.

### Autoscaling (HPA) timing

| Setting (`k8s/hpa.yaml`) | Value |
|---|---|
| Target | **70 %** average CPU of the **250m request** (the dashboard's *CPU vs limit* tile uses the 500m limit, so ~35 % there ≈ 70 % for the HPA) |
| Replicas | min **2**, max **5** |
| Scale up | CPU above target for **60 s** (stabilisation window), then up to **+2 pods / 30 s** |
| Scale down | low CPU for **60 s**, then **−1 pod / 30 s** (default would be 5 min) |
| Metric source | metrics-server (CPU per pod), HPA re-evaluates every 15 s |

One click on **CPU load (4 min)** is enough: a 3rd pod appears after **~2 min** and the deployment returns to 2 pods ~1–2 min after the load ends. The HPA shows `<unknown>` for about a minute after the cluster starts, until metrics-server has data. CPU only, because a JVM keeps its heap after load drops; a memory target would never scale back in.

---

## 7. Useful PromQL

```promql
sum(up{job="kubewatch-app"})                                                         # healthy targets
sum(rate(http_server_requests_seconds_count{uri!~"/actuator.*"}[1m])) by (pod)       # req/s per pod
sum(rate(http_server_requests_seconds_count{status=~"5..",uri!~"/actuator.*"}[5m]))
  / sum(rate(http_server_requests_seconds_count{uri!~"/actuator.*"}[5m]))            # error ratio
histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket[5m])))   # p95 latency
sum by (pod) (rate(container_cpu_usage_seconds_total{namespace="kubewatch",pod=~"kubewatch-app-.*", container=""}[2m]))
kube_pod_container_status_restarts_total{namespace="kubewatch"}
kube_horizontalpodautoscaler_status_current_replicas{namespace="kubewatch"}
```

---

## 8. Helm chart for the app (alternative to `k8s/`)

```powershell
kubectl delete -f k8s/deployment.yaml -f k8s/service.yaml -f k8s/hpa.yaml -f k8s/configmap.yaml   # use one or the other
helm upgrade --install kubewatch-app ./helm/kubewatch-app -n kubewatch --create-namespace
helm upgrade kubewatch-app ./helm/kubewatch-app -n kubewatch --set image.tag=1.0.1               # rolling update via Helm
helm rollback kubewatch-app 1 -n kubewatch
```

---

## 9. Development

```powershell
cd app
mvn test                 # 11 tests: API, dashboard fallback, webhook, probes, metrics + histogram export
mvn spring-boot:run      # http://localhost:8080 - dashboard runs in "this instance" mode without Prometheus
```

Opening `app/src/main/resources/static/index.html` without a backend (or the Vercel deployment) shows **Demo mode** with simulated data, clearly labelled in the UI.

---

## 10. Public deployment on AWS EC2 (optional)

The same project can run on one AWS EC2 server so anyone can open it in a browser (no local install).

```powershell
# Needs: AWS CLI v2 logged in (aws configure). Creates resources in your account (~USD 0.10/hour, Free Tier credits on new accounts).
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-up.ps1      # create server + deploy (~15 min)
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-stop.ps1    # pause billing
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-start.ps1   # start again (prints the new public IP)
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-extend.ps1  # postpone the auto-stop by 30 min
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-tunnel.ps1  # private access to Prometheus / Alertmanager
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-destroy.ps1 # delete everything
```

| Created | Details |
|---------|---------|
| EC2 instance `kubewatch` | m7i-flex.large (2 vCPU, 8 GB), Ubuntu 24.04, 30 GB gp3, region ap-south-1 |
| Security group `kubewatch-sg` | 8080 (dashboard) and 3000 (Grafana, read-only) public; SSH only from your network and EC2 Instance Connect |
| Key pair `kubewatch-key` | private key saved to `%USERPROFILE%\.ssh\kubewatch-key.pem` |

On the server, `cloud-init.yaml` installs Docker, Minikube, kubectl and Helm; `scripts/setup.sh` deploys everything (with `monitoring/values-aws.yaml`); `scripts/aws/expose.sh` publishes the ports as systemd services that survive reboots. **Auto-stop:** the server stops itself 30 minutes after every start (systemd schedules `shutdown`; the instance's shutdown behaviour is *stop*, so data is kept) – postpone with `aws-extend.ps1` or `sudo shutdown -c`. Grafana gets a random admin password (saved to `%USERPROFILE%\.ssh\kubewatch-grafana-admin.txt`) and anonymous read-only viewing. Prometheus and Alertmanager stay private.

**Public links** (`<IP>` is printed by `aws-start.ps1` and changes on every start; type `http://`, not https):

| Link | What |
|---|---|
| `http://<IP>:8080` | KubeWatch dashboard with the demo buttons |
| `http://<IP>:3000/d/kubewatch-app-dashboard/kubewatch-application-dashboard` | Grafana, KubeWatch dashboard (read-only) |
| `http://<IP>:8080/api/info` | Pod name changes on refresh (load balancing) |
| `http://<IP>:8080/api/alerts/received` | Alerts delivered by Alertmanager |

When the dashboard is opened on the server (not `localhost`), its **Monitoring stack** tiles switch from the local port-forward URLs to Grafana's read-only views: *Grafana*, *Prometheus overview* (targets), *Prometheus alerts* (rule state) and *Alertmanager* (active alerts). Anonymous viewers cannot write through Grafana's data-source proxy (control calls such as `/-/reload` return 403).

**Demo on AWS:** follow [docs/DEMO_GUIDE.md](docs/DEMO_GUIDE.md): Part A is clicks on the dashboard; Part B runs `kubectl` on the server over `ssh -i $HOME\.ssh\kubewatch-key.pem ubuntu@<IP>` (or EC2 Instance Connect). Part B also has the one-line command that creates the `kubewatch-app:1.0.1` image on the server for the rolling-update demo. Extend the auto-stop before a long demo: `aws-extend.ps1 -Minutes 90`.

**Why Minikube on EC2 and not EKS or k3s?** EKS charges for its control plane and needs worker nodes outside the Free Tier. k3s would work too, but Minikube is the same tool used locally. The manifests, Helm charts and rules are standard Kubernetes and run unchanged on any of them. The app is exposed through its **ClusterIP Service** plus `kubectl port-forward` (a systemd service) and the security group; an Ingress or cloud load balancer would be the production choice.

---

## 11. Troubleshooting

| Symptom | Fix |
|---------|-----|
| `setup.bat` says Docker is not running | Start Docker Desktop; if it shows a WSL error, run `wsl --shutdown` and start it again |
| Helm install times out / API server unreachable | Not enough memory: close other apps, give Docker ≥ 6 GB, `minikube stop && minikube start` |
| Pod `ErrImageNeverPull` | Image was built outside Minikube – re-run `setup.bat` (it uses `minikube docker-env`) |
| Dashboard says "Prometheus not reachable" | Monitoring stack not installed yet, or `PROMETHEUS_URL` in the ConfigMap is wrong |
| HPA shows `<unknown>` | `minikube addons enable metrics-server`, wait ~1 min |
| Prometheus target missing | `kubectl get servicemonitor -n kubewatch`; values.yaml must keep `serviceMonitorSelectorNilUsesHelmValues: false` |
| Port-forward dropped | `port-forward.bat` windows reconnect automatically within 2 s |
| AWS link does not open | Type `http://<IP>:8080` yourself (the browser may force https) and use the IP from the latest `aws-start.ps1` |
| AWS dashboard *offline* for a few seconds | Pods were replaced (self-healing, liveness, rollout); the public port reconnects in 5–10 s |
| `ssh` to the server times out | Your internet IP changed: run `aws-start.ps1` again (it allows your new IP) or use EC2 Instance Connect |
| *Pod restarted* warning right after `aws-start` | The reboot restarted the containers; it clears after 10 minutes |

Cleanup: `.\scripts\cleanup.bat` (removes the namespaces and Helm releases; leaves Minikube running).
