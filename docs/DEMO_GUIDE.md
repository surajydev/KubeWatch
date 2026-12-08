# KubeWatch – Demonstration & Viva Guide

> **Course:** INT334 – Enterprise Application Automation
> **Demo length:** ~25 minutes · **Prepare:** 10 minutes before
> **Where it runs:** everything (Docker, Minikube/Kubernetes, the app, Prometheus, Grafana, Alertmanager) runs on the **AWS EC2 server**. Your laptop is only a browser + one terminal.

The demo has two parts, listed separately:

- **Part A – Dashboard demo:** everything you show by **clicking in the browser** (no commands).
- **Part B – Server commands demo:** features you show by **running `kubectl` commands** on the EC2 server.

Do Part A first, then Part B. A checklist at the end covers every feature.

---

## Before the demo (T – 10 min)

1. **Start the server** (from the project folder on your laptop):
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\aws\aws-start.ps1
   ```
   It prints the server's **IP address** (it changes on every start) and the auto-stop time. Wait ~3–4 minutes.
2. **Give yourself enough time** – the server stops itself 30 minutes after boot. Extend it to cover the whole demo:
   ```powershell
   powershell -ExecutionPolicy Bypass -File scripts\aws\aws-extend.ps1 -Minutes 90
   ```
3. **Open a terminal on the server** (needed for Part B) and leave it open:
   ```powershell
   ssh -i $HOME\.ssh\kubewatch-key.pem ubuntu@<IP>
   ```
   *(No laptop/SSH? AWS Console → EC2 → instance `kubewatch` → **Connect** → **EC2 Instance Connect** → Connect.)*
4. **Open the browser tabs** (type `http://` yourself – not https):
   - Tab 1: KubeWatch dashboard – `http://<IP>:8080`
   - Tab 2: Grafana – `http://<IP>:3000`
5. Press **Ctrl+F5** on the dashboard. The top banner should be green, **2/2 pods ready**, no alerts firing.

> Right after a start you may see a *Pod restarted* warning for ~10 minutes: the server rebooted, so the pod restart counters went up. It clears on its own.

---

## All links

Replace `<IP>` with the address printed by `aws-start.ps1`.

| What | Link |
|---|---|
| **KubeWatch dashboard (main demo)** | `http://<IP>:8080` |
| **Grafana – KubeWatch dashboard** | `http://<IP>:3000/d/kubewatch-app-dashboard/kubewatch-application-dashboard` |
| Grafana – Prometheus overview (scrape targets) | dashboard → *Monitoring stack* → **Prometheus overview** |
| Grafana – Prometheus alert rules | dashboard → *Monitoring stack* → **Prometheus alerts** |
| Grafana – Alertmanager alerts | dashboard → *Monitoring stack* → **Alertmanager** |
| App info (shows which pod answered) | `http://<IP>:8080/api/info` |
| Raw metrics (what Prometheus scrapes) | `http://<IP>:8080/actuator/prometheus` |
| Health probes | `http://<IP>:8080/actuator/health` |
| Alerts the app received from Alertmanager | `http://<IP>:8080/api/alerts/received` |
| Source code | https://github.com/surajydev/KubeWatch |

Grafana is public **read-only** (anyone can view, nobody can edit). Prometheus and Alertmanager have no login of their own, so they are not opened to the internet – the public sees them through Grafana's read-only views.

---

# Part A – Dashboard demo (click only)

Everything here is done in the browser. Each button's result is written to the **Activity** panel on the right.

### A1 · Introduce the project (2 min) – *no clicks*
Show the dashboard top to bottom:
- **Status banner** – overall health.
- **KPI tiles** – requests/s, error rate, p95 latency, ready pods, CPU, memory.
- **Charts** – traffic, CPU, memory (last 30 min, from Prometheus).
- **Pods table** – each pod's name, status, CPU, memory, restarts, image. The **"you"** tag marks the pod that served this page.
- **Alerts panel** – live alerts from Prometheus.
- **Theme button** (top right) – light/dark.
> *"KubeWatch is a Spring Boot app running as pods on Kubernetes, on an AWS EC2 server. Prometheus collects its metrics, Grafana and this dashboard show them, and Alertmanager sends alerts. Anyone with the link can open it."*

### A2 · The app and its metrics (2 min)
Open from the **Monitoring stack** card:
- **API info** (`/api/info`) – app name, version, pod name.
- **Raw metrics** (`/actuator/prometheus`) – press Ctrl+F and find:
  `kubewatch_requests_total`, `kubewatch_errors_total` (our custom counters), `http_server_requests_seconds_bucket` (latency histogram for p95), `jvm_memory_used_bytes` (JVM metrics).
- **Health probes** (`/actuator/health`) – the status Kubernetes checks.
> *"Spring Boot Actuator and Micrometer expose these metrics; Prometheus scrapes them every 15 seconds."*

### A3 · Load balancing (2 min)
1. Open **API info** and press **F5** 4–5 times → the `hostname` (pod name) changes between the two pods.
2. Back on the dashboard click **Send traffic**.
3. **Activity** shows the split, e.g. `…-rp8nk: 49 · …-z7ddm: 51`. The traffic chart rises and both pods show Req/s in the pods table.
> *"Requests go through the Kubernetes Service, which spreads them across all ready pods."*

### A4 · Prometheus discovery (1 min)
Monitoring stack → **Prometheus overview** → targets are up.
> *"We never edited Prometheus' config: our ServiceMonitor tells the Prometheus Operator which pods to scrape, and new pods are discovered automatically."*

### A5 · Grafana dashboard (2 min)
Monitoring stack → **Grafana**. Walk through: pods up, request rate by URI, p95 latency, 4xx/5xx errors, JVM heap, CPU/memory per pod. Traffic from A3 shows as a spike.
> *"Grafana draws these with PromQL queries. The dashboard is loaded automatically from a Kubernetes ConfigMap."*

### A6 · Error alert (3 min, mostly waiting)
1. Click **Inject 5xx errors** (90 failing requests over 90 s).
2. The **Error rate** tile turns red and the 5xx line rises.
3. Alerts panel / Monitoring stack → **Prometheus alerts**: **KubeWatchAppHighErrorRate** goes **Pending** (~30–45 s) → **Firing** (~2–3 min).
4. Monitoring stack → **Alertmanager**: the alert is there.
5. Open `/api/alerts/received` → the alert Alertmanager delivered to our app's webhook.
> *"The rule fires when more than 10 % of requests fail for 2 minutes. Prometheus sends it to Alertmanager, which routes it to our webhook."*

**→ Start A7 while you wait for the alert to fire.**

### A7 · Autoscaling – HPA (4 min)
1. Click **CPU load (4 min)**.
2. CPU chart and tile go above 70 %.
3. After **~2 minutes** a **3rd pod** appears in the pods table (Ready pods 3/3).
4. ~1–2 minutes after the load ends it scales back to **2**.
> *"The HPA checks CPU. If it stays above 70 % for a minute it adds a pod (minimum 2, maximum 5), and removes it when the load is gone."*

*(Optional: run `kubectl get hpa -n kubewatch -w` in the server terminal to show TARGETS and REPLICAS changing – see B2.)*

### A8 · Readiness probe – take a pod out of traffic (2 min)
1. Click **Fail readiness (45s)**.
2. In the pods table that pod becomes **Not ready**; its **restart count does not change**.
3. After 45 s it is **Ready** again.
> *"A failing readiness probe removes the pod from the Service so it gets no traffic – but Kubernetes does not restart it. Users never reach a broken pod."*

### A9 · Liveness probe – self-healing restart (2 min)
1. Click **Fail liveness** and confirm.
2. The page may show *offline* for 5–10 s (it reconnects by itself).
3. After ~30 s that pod's **restart count goes up by 1** and it becomes Ready again. **KubeWatchPodRestarted** appears in alerts.
> *"A failing liveness probe means the app is stuck, so the kubelet restarts the container. That is self-healing."*

---

# Part B – Server commands demo (kubectl on EC2)

Run these in the **server terminal** (`ssh … ubuntu@<IP>` from *Before the demo*, step 3). Keep the **dashboard visible** next to the terminal – the pods table shows every change.

> When pods are replaced, the dashboard may show *offline* for 5–10 s. The public port reconnects automatically – just wait.

### B1 · Kubernetes objects (2 min)
```bash
kubectl get deploy,pods,svc,hpa -n kubewatch -o wide
kubectl get pods -A
```
Point out: Deployment with **2/2** pods, ClusterIP **Service**, **HPA 2–5 at 70 % CPU**, and the monitoring pods (Prometheus, Grafana, Alertmanager) in namespace `monitoring`.
```bash
kubectl describe deployment kubewatch-app -n kubewatch | grep -A3 -E "StrategyType|Liveness|Readiness|Startup"
```
> *"Rolling update with maxUnavailable 0 / maxSurge 1; three probes – startup, readiness, liveness. Configuration comes from a ConfigMap."*

### B2 · Watch the autoscaler (during A7)
```bash
kubectl get hpa -n kubewatch -w        # Ctrl+C to stop
```
TARGETS rises above 70 %, then REPLICAS goes 2 → 3.

### B3 · Self-healing – delete a pod (2 min)
```bash
kubectl get pods -n kubewatch
kubectl delete pod <one-pod-name> -n kubewatch --wait=false
kubectl get pods -n kubewatch -w       # Ctrl+C when the new pod is 1/1
```
A new pod with a **new name** is created and Ready in ~20 s; the dashboard pods table shows it.
> *"The ReplicaSet always brings the actual state back to the desired state: 2 replicas."*

### B4 · Zero-downtime rolling update (3 min)
```bash
# create the v1.0.1 image once (skipped if it already exists)
minikube image ls | grep -q kubewatch-app:1.0.1 || { mkdir -p /tmp/v101 && printf 'FROM docker.io/library/kubewatch-app:1.0.0\nENV APP_VERSION=1.0.1\n' > /tmp/v101/Dockerfile && minikube image build -t kubewatch-app:1.0.1 /tmp/v101; }

kubectl set image deployment/kubewatch-app kubewatch-app=kubewatch-app:1.0.1 -n kubewatch
kubectl annotate deployment/kubewatch-app -n kubewatch kubernetes.io/change-cause="Rolling update to 1.0.1" --overwrite
kubectl rollout status deployment/kubewatch-app -n kubewatch
kubectl rollout history deployment/kubewatch-app -n kubewatch
```
Dashboard (Ctrl+F5): the header shows **v1.0.1**, pods table shows image `kubewatch-app:1.0.1`.
> *"A new pod must pass its readiness probe before an old one is removed, so capacity never drops."*

### B5 · Rollback (1 min)
```bash
kubectl rollout undo deployment/kubewatch-app -n kubewatch
kubectl rollout status deployment/kubewatch-app -n kubewatch
```
The dashboard returns to **v1.0.0**.

### B6 · Total outage → AppDown alert (3 min, optional)
```bash
kubectl scale deployment/kubewatch-app --replicas=0 -n kubewatch
```
The dashboard goes **offline** (no pods left). In **Grafana** (`:3000` – still up) → Alerting → **KubeWatchAppDown** goes Pending → **Firing** after ~1–2 min.
Restore:
```bash
kubectl scale deployment/kubewatch-app --replicas=2 -n kubewatch
kubectl rollout status deployment/kubewatch-app -n kubewatch --timeout=180s
```
> *"With zero pods there is no `up` series at all, so the rule uses `or vector(0)` to still evaluate to 0 and fire."*

### B7 · Alert delivery in the logs (1 min)
```bash
kubectl logs -l app=kubewatch-app -n kubewatch --tail=200 --prefix | grep ALERT
```
Shows `ALERT FIRING … KubeWatchAppHighErrorRate` (and RESOLVED) – Alertmanager called our webhook.

### B8 · Helm (1 min)
```bash
helm list -A
```
The `monitoring` release (kube-prometheus-stack 93.11.0) installed the whole monitoring stack from `monitoring/values.yaml` in one command. `helm/kubewatch-app` packages our app as a chart.

### B9 · The server itself (1 min)
```bash
docker --version; minikube status; kubectl version --client
systemctl list-units 'kubewatch-*' --no-pager
sudo shutdown --show
```
> *"Docker, Minikube, kubectl and Helm are installed on the EC2 server by cloud-init. systemd services start Minikube, expose the dashboard and Grafana, and stop the server automatically after 30 minutes to save cost."*

---

## After the demo

Stop the server (keeps everything for next time):
```powershell
powershell -ExecutionPolicy Bypass -File scripts\aws\aws-stop.ps1
```
(It also stops by itself at the auto-stop time.)

---

## Recovery during the demo

| Problem | Fix |
|---------|-----|
| Link does not open | Type `http://<IP>:8080` yourself (browser may force https); check the IP from `aws-start.ps1` – it changes on every start |
| Dashboard shows *offline* / "Connection lost" | Wait 5–10 s – the public port reconnects after pods change |
| `ssh` times out | Your internet IP changed: run `aws-start.ps1` again (it allows your new IP) or use **EC2 Instance Connect** in the AWS Console |
| Server stopped during the demo | Auto-stop reached: `aws-start.ps1`, wait 3–4 min, then `aws-extend.ps1 -Minutes 60` |
| 4th pod `Pending` | The 2-CPU server only fits 3 app pods – that is the scheduler working; say so |
| Alert not firing yet | Check its `for:` time; Prometheus evaluates every 15 s |
| HPA shows `<unknown>` | metrics-server starts ~1 min after boot – wait |

---

## Running locally instead (no AWS)

On a PC with Docker Desktop (≥ 6 GB RAM for Docker):
```powershell
.\scripts\setup.bat          # builds and deploys everything on Minikube
.\scripts\port-forward.bat   # dashboard :8080, Grafana :3000, Prometheus :9090, Alertmanager :9093
.\scripts\verify.bat         # expect: ALL CHECKS PASSED
.\scripts\demo.bat           # menu with the Part B scenarios
```
Part A is identical at `http://localhost:8080`; the Monitoring stack card then opens Prometheus and Alertmanager directly (Grafana login: admin / kubewatch-admin).

---

## Viva questions

**What problem does the project solve?**
Observability for a containerised service: we can see whether it is up, how fast and how often it fails, how much CPU/memory it uses, and we are alerted automatically — while Kubernetes keeps it running (self-healing, autoscaling, rolling updates).

**Where does it run? Why Minikube on EC2 and not EKS?**
On one AWS EC2 server (m7i-flex.large, Free-Tier eligible) running Docker + Minikube. EKS charges for its control plane and needs extra worker nodes, which the Free Tier does not cover; Minikube gives the same Kubernetes API on one server.

**How does Prometheus find the pods?**
The ServiceMonitor (a Prometheus Operator CRD) selects the Service by label `app=kubewatch-app` and port `http`. The operator turns it into scrape config; Prometheus then scrapes every pod behind the Service at `/actuator/prometheus` every 15 s and adds `namespace`, `pod` and `service` labels.

**What is Micrometer?**
A vendor-neutral metrics facade for the JVM (like SLF4J for metrics). Spring Boot Actuator auto-instruments HTTP requests and JVM internals; we add custom counters and a timer. The Prometheus registry renders them in Prometheus' text format.

**How is p95 latency calculated?**
The app publishes a histogram (`http_server_requests_seconds_bucket`). Prometheus computes `histogram_quantile(0.95, …)` over the bucket rates, so it aggregates correctly across pods.

**Difference between the three probes?**
Startup: holds the other probes off until the JVM has started. Readiness: failing removes the pod from the Service (no traffic) but does not restart it. Liveness: failing makes the kubelet restart the container.

**Pod restart vs pod replacement?**
A liveness failure or crash restarts the *container* inside the same pod (restart count +1). Deleting a pod makes the ReplicaSet create a *new* pod (new name, restart count 0).

**How does the HPA work here?**
metrics-server reports pod CPU; the HPA compares average usage to 70 % of the CPU *request* (250m) and adjusts replicas between 2 and 5. Both directions use a 60 s stabilisation window. We scale on CPU only — JVM memory doesn't shrink after load, so a memory target would scale out and never back in.

**Why are the errors injected over 90 s and not all at once?**
`rate()` needs the counter to rise across several 15 s scrapes. A single burst right after a pod starts creates the series already at its final value, so `rate()` would report 0.

**Why `maxUnavailable: 0`?**
So a rollout never reduces serving capacity: a new pod must become ready before an old one is terminated.

**How do alerts reach someone?**
Prometheus evaluates PrometheusRules every 15 s; when an expression stays true for its `for:` duration the alert goes to Alertmanager, which groups, de-duplicates, inhibits (critical suppresses matching warnings) and routes it. Our route sends it to a webhook in the app; email/Slack receivers could be added in values.yaml.

**Why are Prometheus and Alertmanager not public?**
They have no login: anyone could create silences or reload Prometheus. Only the app and a read-only Grafana are exposed; Grafana blocks write requests from anonymous viewers (HTTP 403).

**Why a multi-stage Dockerfile?**
The JDK + Maven stage builds the JAR; the final image contains only a JRE and the JAR (smaller, fewer CVEs, no build tools), runs as a non-root user, and sizes the heap from the container's memory limit (`MaxRAMPercentage`).

**Why Helm?**
It installs the entire monitoring stack (operator, Prometheus, Alertmanager, Grafana, exporters, CRDs, rules, dashboards) as one versioned release configured by a single values file, and supports upgrade and rollback.

**What would you change for production?**
Managed Kubernetes (EKS) with several nodes, persistent storage for Prometheus, real notification receivers (email/Slack), secrets for credentials, an Ingress with TLS and a domain instead of port-forward, an image registry (ECR) with pinned digests, authentication on the demo endpoints, and PodDisruptionBudgets.

---

## Checklist – every feature

**Part A – Dashboard**
- [ ] A1 Dashboard tour (KPIs, charts, pods table, alerts, theme)
- [ ] A2 `/api/info`, `/actuator/prometheus` custom metrics, `/actuator/health`
- [ ] A3 Load balancing (pod name changes + Send traffic split)
- [ ] A4 Prometheus targets up
- [ ] A5 Grafana dashboard
- [ ] A6 Error alert Pending → Firing → Alertmanager → `/api/alerts/received`
- [ ] A7 HPA scales 2 → 3 → 2
- [ ] A8 Readiness: pod Not ready, no restart
- [ ] A9 Liveness: container restart, PodRestarted alert

**Part B – Server commands**
- [ ] B1 Deployment, Service, HPA, probes
- [ ] B2 HPA watch
- [ ] B3 Pod deleted → replaced
- [ ] B4 Rolling update to 1.0.1
- [ ] B5 Rollback to 1.0.0
- [ ] B6 Scale to 0 → AppDown alert → restore
- [ ] B7 Alert webhook in logs
- [ ] B8 Helm release
- [ ] B9 Docker/Minikube/systemd/auto-stop on EC2
