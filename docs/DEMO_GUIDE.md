# KubeWatch – Demonstration & Viva Guide

> **Course:** INT334 – Enterprise Application Automation
> **Demo length:** ~20 minutes · **Prepare:** 30 minutes before

This is the presenter script: what to run, what the examiner will see, and what to say. Every scenario can be run from the **KubeWatch dashboard** (http://localhost:8080, "Demo scenarios" panel) or from `scripts\demo.bat`.

---

## Before the demo (T – 30 min)

1. **Free memory.** Close browsers tabs/IDEs you don't need. Docker Desktop → Settings → Resources: ≥ 6 GB.
2. **Start Docker Desktop** and wait for "Engine running".
3. Run the setup (safe to re-run; ~3 min if already set up, ~10 min from scratch):
   ```powershell
   cd <path-to-this-repo>      # e.g. cd D:\Project334
   .\scripts\setup.bat
   ```
4. Start the port-forwards (4 windows open; leave them running — they reconnect on their own):
   ```powershell
   .\scripts\port-forward.bat
   ```
5. Check everything:
   ```powershell
   .\scripts\verify.bat          # expect: ALL CHECKS PASSED
   ```
6. Warm up the graphs: run `.\scripts\generate-traffic.bat` in its own window and **leave it running** for the whole demo (≈4 req/s with ~1 % errors). It keeps every chart alive and makes the injected error rate look realistic (~20 %).
7. Open these tabs in order: **KubeWatch dashboard (:8080)**, **Grafana (:3000)**, **Prometheus alerts (:9090/alerts)**, **Alertmanager (:9093)**, and one terminal.

> **If a step fails:** see *Recovery* at the end.

---

## The demonstration

### 1 · Architecture (1 min, no commands)
Show the diagram in `README.md`.
> *"A Spring Boot service runs as 2+ pods behind a Kubernetes Service. Micrometer exposes metrics at /actuator/prometheus; Prometheus finds the pods through a ServiceMonitor and scrapes them every 15 seconds. Grafana and our own dashboard query Prometheus. Alert rules fire into Alertmanager, which calls a webhook back in our app. An HPA scales the deployment on CPU."*

### 2 · Kubernetes deployment (2 min)
`demo.bat` → **1**  (or `kubectl get deploy,pods,svc,hpa -n kubewatch -o wide`)

Point out: 2/2 pods Ready, ClusterIP Service, HPA `2–5` replicas at 70 % CPU, EndpointSlice listing the pod IPs.
> *"Each pod has a startup probe (gives the JVM up to ~2 minutes), a readiness probe (controls whether it gets traffic) and a liveness probe (restarts it if it hangs). Configuration comes from a ConfigMap injected as environment variables."*

Optional: `kubectl describe deployment kubewatch-app -n kubewatch` → RollingUpdate `maxUnavailable 0, maxSurge 1`.

### 3 · Application & metrics (2 min)
Open http://localhost:8080/api/info and http://localhost:8080/actuator/prometheus. Ctrl+F for:
- `kubewatch_requests_total`, `kubewatch_errors_total` – our custom Micrometer counters
- `http_server_requests_seconds_bucket` – latency histogram (used for p95)
- `jvm_memory_used_bytes` – JVM metrics
> *"These are the raw metrics Prometheus scrapes."*

### 4 · Prometheus discovery (2 min)
http://localhost:9090/targets → find `serviceMonitor/kubewatch/kubewatch-app-monitor/0` → **2/2 UP**.
In *Query* run: `sum(up{job="kubewatch-app"})` → `2`.
> *"We never edited Prometheus' config: the Prometheus Operator turns our ServiceMonitor into scrape configuration automatically."*

### 5 · Dashboards (3 min)
**KubeWatch dashboard (:8080):** status banner, KPI tiles, traffic/CPU/memory charts (30 min window from Prometheus), pod table with per-pod CPU, memory, restarts, image, and live alerts. The "you" tag marks the pod that served the page.

**Grafana (:3000, admin / kubewatch-admin):** opens on *KubeWatch Application Dashboard* (loaded automatically from a ConfigMap). Walk through the rows: health stats, request rate by URI, p95 latency, 4xx/5xx, JVM heap, pod CPU/memory.
Bonus: *Dashboards → Kubernetes / Compute Resources / Namespace (Pods)* → namespace `kubewatch`.

### 6 · Load balancing (1 min)
Dashboard → **Send traffic** (or `demo.bat` → 2). The Activity log shows the burst split, e.g. `…-7jvm6: 55 · …-hp8rk: 45`, and the pod table's *Req/s* column shows both pods taking traffic.
> *"The requests go through the Kubernetes Service from inside the cluster, and kube-proxy spreads them across the ready pods."*

### 7 · Error injection → alert (3 min, mostly waiting)
Dashboard → **Inject 5xx errors** (or `demo.bat` → 3). This sends 90 failing requests spread over 90 s.
- KPI *Error rate* turns red (> 10 %), the orange 5xx line rises.
- http://localhost:9090/alerts: **KubeWatchAppHighErrorRate** goes *Pending* → *Firing* after 2 min (talk through scenario 8 meanwhile).
- http://localhost:9093: the alert appears in Alertmanager.
- Terminal: `kubectl logs -l app=kubewatch-app -n kubewatch --tail=20 | Select-String ALERT` shows `ALERT FIRING [warning] KubeWatchAppHighErrorRate` — Alertmanager delivered it to our webhook. The alerts card shows the delivered-notification count.
> *"The rule is a PromQL ratio of 5xx to all requests over 5 minutes, excluding health-probe traffic, with a 2-minute 'for' clause to avoid flapping."*

### 8 · Self-healing (2 min)
`demo.bat` → **5** deletes *one* pod and watches. The pod goes `Terminating`, a new one appears `ContainerCreating` → `Running` → `1/1`.
> *"The ReplicaSet controller continuously reconciles actual state with desired state (2 replicas)."*

### 9 · Liveness probe → container restart (2 min)
Dashboard → **Fail liveness** (or `demo.bat` → 6). After ~30 s the **same pod** shows `RESTARTS 1`; the pod table on the dashboard shows the restart; **KubeWatchPodRestarted** fires.
> *"Deleting a pod creates a new pod. A liveness failure restarts the container inside the same pod — that's what the restart counter and the restart alert measure."*

### 10 · Autoscaling (3 min)
Dashboard → **CPU load (4 min)** (or `demo.bat` → 4, which also watches the HPA).
`kubectl get hpa -n kubewatch -w` → TARGETS rises above 70 % within ~1 min (metrics-server refreshes about once a minute on Minikube); **about 2 minutes** after starting the load REPLICAS goes 2 → 3. Talk through the HPA while you wait. The dashboard's "Ready pods" tile and pod table show the new pods. When the load stops, the HPA scales back to 2 after ~1–2 min.
> *"Utilization is measured against the CPU request (250m). The HPA waits for 60 s of sustained load before scaling up, because a JVM burns a lot of CPU in its first minute and would otherwise trigger false scale-outs. We scale on CPU only — JVM memory doesn't shrink after load, so a memory target would scale out and never back in."*

### 11 · Zero-downtime rolling update (2 min)
`demo.bat` → **7** builds `kubewatch-app:1.0.1`, updates the deployment and shows `rollout status` + `rollout history`. Refresh the dashboard: the header shows **v1.0.1**, the pod table shows the new image.
> *"maxUnavailable 0 / maxSurge 1: a new pod must pass readiness before an old one is removed, so capacity never drops."*
Then `demo.bat` → **8** to roll back.

### 12 · Total outage → AppDown (2 min, optional)
`demo.bat` → **9** scales to 0. After ~1 min **KubeWatchAppDown** fires (Prometheus + Alertmanager). Restore with `demo.bat` → **10**.
While the app is down you may also see **AlertmanagerFailedToSendAlerts** go pending: Alertmanager could not reach the app's webhook. That is the monitoring stack correctly monitoring itself; it clears a few minutes after the restore.
> *"With zero pods there is no 'up' series at all, so the rule uses `or vector(0)` to still evaluate to 0."*

### 13 · Helm (1 min, talk only)
`helm list -A` → the `monitoring` release (kube-prometheus-stack, pinned 93.11.0) installed with our `monitoring/values.yaml`. Mention `helm/kubewatch-app` packages the app itself.

---

## Recovery during the demo

| Problem | Fix |
|---------|-----|
| Dashboard shows "Connection lost" | Wait 2–5 s — the port-forward window reconnects automatically |
| Port-forward window closed | Re-run `.\scripts\port-forward.bat` |
| Pods `Pending` after scaling | Node is out of CPU/memory; that's the scheduler working — scale down |
| Alert not firing yet | Check the `for:` duration; Prometheus evaluates every 15 s |
| HPA `<unknown>` | `minikube addons enable metrics-server`, wait 1 min |
| Everything broken | `minikube stop; minikube start; .\scripts\setup.bat` |

---

## Viva questions

**What problem does the project solve?**
Observability for a containerised service: we can see whether it is up, how fast and how often it fails, how much CPU/memory it uses, and we are alerted automatically — while Kubernetes keeps it running (self-healing, autoscaling, rolling updates).

**How does Prometheus find the pods?**
The ServiceMonitor (a Prometheus Operator CRD) selects the Service by label `app=kubewatch-app` and port `http`. The operator turns it into scrape config; Prometheus then scrapes every pod behind the Service (via its Endpoints) at `/actuator/prometheus` every 15 s and adds `namespace`, `pod` and `service` labels.

**What is Micrometer?**
A vendor-neutral metrics facade for the JVM (like SLF4J for metrics). Spring Boot Actuator auto-instruments HTTP requests and JVM internals; we add custom counters and a timer. The Prometheus registry renders them in Prometheus' text format.

**How is p95 latency calculated?**
The app publishes a histogram (`http_server_requests_seconds_bucket`, enabled with `percentiles-histogram` in application.yaml). Prometheus computes `histogram_quantile(0.95, …)` over the bucket rates, so it aggregates correctly across pods.

**Difference between the three probes?**
Startup: holds the other probes off until the JVM has started. Readiness: failing removes the pod from Service endpoints (no traffic) but does not restart it. Liveness: failing makes the kubelet restart the container.

**Pod restart vs pod replacement?**
A liveness failure or crash restarts the *container* inside the same pod (restart count +1). Deleting a pod makes the ReplicaSet create a *new* pod (new name, restart count 0).

**How does the HPA work here?**
metrics-server reports pod CPU; the HPA compares average usage to 70 % of the CPU *request* (250m) and adjusts replicas between 2 and 5. Both directions use a 60 s stabilisation window: scale-up needs a minute of sustained load (ignores JVM start-up spikes), scale-down waits a minute after load drops.

**Why are the errors injected over 90 s and not all at once?**
Micrometer creates a counter series the first time a status code is seen, so after a pod starts, a single burst creates the series already at its final value. `rate()` has no earlier sample to compare with and reports 0. Spreading the requests makes the counter rise across several 15 s scrapes, which is exactly what `rate()` measures.

**Why `maxUnavailable: 0`?**
So a rollout never reduces serving capacity: a new pod must become ready before an old one is terminated.

**How do alerts reach someone?**
Prometheus evaluates PrometheusRules every 15 s; when an expression stays true for its `for:` duration the alert fires to Alertmanager, which groups, de-duplicates, inhibits (critical suppresses matching warnings) and routes it. Our route sends it to a webhook in the app; email/Slack receivers could be added in values.yaml.

**Why a multi-stage Dockerfile?**
The JDK + Maven stage builds the JAR; the final image contains only a JRE and the JAR (smaller, fewer CVEs, no build tools), runs as a non-root user, and sizes the heap from the container's memory limit (`MaxRAMPercentage`).

**Why Helm?**
It installs the entire monitoring stack (operator, Prometheus, Alertmanager, Grafana, exporters, CRDs, default rules and dashboards) as one versioned release configured by a single values file, and supports upgrade and rollback. Our app is packaged as a chart too.

**What would you change for production?**
Persistent storage for Prometheus, real notification receivers, secrets for credentials instead of plain values, an Ingress with TLS instead of port-forward, an image registry with pinned digests, authentication on the chaos endpoints (or disable them), resource quotas and PodDisruptionBudgets.

---

## Checklist

- [ ] `verify.bat` → all checks pass
- [ ] Pods, Service, HPA shown
- [ ] `/actuator/prometheus` custom metrics shown
- [ ] Prometheus target UP
- [ ] KubeWatch dashboard + Grafana dashboard live
- [ ] Load-balanced traffic distribution shown
- [ ] Error alert pending → firing → Alertmanager → app log
- [ ] Pod deleted and replaced
- [ ] Liveness failure → container restart
- [ ] HPA scaled out and back in
- [ ] Rolling update to 1.0.1 and rollback
- [ ] (Optional) AppDown on scale to 0
