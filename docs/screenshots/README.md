# KubeWatch – Presentation Screenshots

Captured from the running project on Minikube (2 Dec 2026). Slide numbers refer to the Gamma presentation outline.

| # | File | What it shows | Use on slide | Caption for the slide |
|---|------|---------------|--------------|-----------------------|
| 1 | [01-kubectl-kubernetes-objects.png](01-kubectl-kubernetes-objects.png) | `kubectl` on the Minikube context: Deployment 2/2, two Running pods, ClusterIP Service, HPA (2–5 pods, 70 % CPU target), ConfigMap | **6 – Kubernetes Deployment on Minikube** (also fits 7) | Kubernetes objects of the app in namespace `kubewatch` |
| 2 | [02-helm-monitoring-stack.png](02-helm-monitoring-stack.png) | `helm list` showing kube-prometheus-stack 93.11.0 deployed; all monitoring pods Running; ServiceMonitor and PrometheusRule CRDs | **8 – Helm: Automating the Monitoring Stack** | Monitoring stack installed by Helm and managed by the Prometheus Operator |
| 3 | [03-prometheus-targets.png](03-prometheus-targets.png) | Prometheus *Target health*: `serviceMonitor/kubewatch/kubewatch-app-monitor` with **2/2 UP**, scraping `/actuator/prometheus` on each pod | **9 – Prometheus: Metrics & Service Discovery** | Pods discovered automatically through the ServiceMonitor and scraped every 15 s |
| 4 | [04-grafana-kubewatch-dashboard.png](04-grafana-kubewatch-dashboard.png) | Grafana *KubeWatch Application Dashboard*: app status, running pods, restarts, error rate, request rate, p95 latency, 5xx responses, custom metrics, JVM memory | **10 – Grafana & Live Dashboards** | Grafana dashboard fed by Prometheus (auto-provisioned from a ConfigMap) |
| 5 | [05-kubewatch-dashboard.png](05-kubewatch-dashboard.png) | KubeWatch web dashboard (`localhost:8080`) in live cluster mode: health banner, KPI tiles, traffic / CPU / memory charts, pod table, alerts, demo controls | **10 – Grafana & Live Dashboards** | Custom real-time dashboard built on the Prometheus API |
| 6 | [06-prometheus-alert-firing.png](06-prometheus-alert-firing.png) | Prometheus *Alerts*: `KubeWatchAppHighErrorRate` **FIRING** after 5xx errors were injected | **11 – PromQL & Alerting** | Alert rule firing after error injection |
| 7 | [07-alertmanager.png](07-alertmanager.png) | Alertmanager: the same alert routed to the `kubewatch-app` webhook receiver (Watchdog routed to `null`) | **11 – PromQL & Alerting** | Alertmanager receiving and routing the alert |
| 8 | [08-promql-request-rate-per-pod.png](08-promql-request-rate-per-pod.png) | PromQL graph `sum by (pod)(rate(http_server_requests_seconds_count[1m]))`: traffic split across both pods | **11 – PromQL & Alerting** (or **7 – load balancing**) | PromQL: request rate per pod, showing Service load balancing |

### Live scenarios (captured on 3 Dec 2026 by actually running each one)

| # | File | What it shows | Use on slide | Caption for the slide |
|---|------|---------------|--------------|-----------------------|
| 9 | [09-grafana-node-metrics.png](09-grafana-node-metrics.png) | Grafana *Node Exporter / Nodes*: node CPU, load, memory, disk I/O and disk space from node-exporter | **10 – Grafana** (node metrics) | Node-level metrics collected by node-exporter |
| 10 | [10-load-balancing-activity.png](10-load-balancing-activity.png) | Dashboard after "Send traffic": 100 requests split **47 / 53** across the two pods | **7 – Networking & Scaling** | ClusterIP Service load-balancing requests across pods |
| 11 | [11-hpa-autoscaling.png](11-hpa-autoscaling.png) | CPU load on one pod (500m) → HPA at **101 % / 70 %** → **3 replicas**, with the `SuccessfulRescale` event | **7 – Networking & Scaling** | Horizontal Pod Autoscaler scaling out under CPU load |
| 12 | [12-self-healing.png](12-self-healing.png) | Pod deleted → `Terminating` while replacement starts → back to 2/2 Running in ~20 s | **12 – Live Demo Results** | Self-healing: the ReplicaSet replaces a deleted pod |
| 13 | [13-liveness-restart.png](13-liveness-restart.png) | Liveness probe returns 503 → "failed liveness probe, will be restarted" → restart count 2 → 3 | **12 – Live Demo Results** (or 6 – probes) | Liveness probe failure restarts the container |
| 14 | [14-rolling-update.png](14-rolling-update.png) | `kubectl set image` → rollout → both pods on `kubewatch-app:1.0.1`, app reports version 1.0.1 | **7 – Rolling Updates** / **12** | Zero-downtime rolling update 1.0.0 → 1.0.1 |
| 14b | [14b-rollback.png](14b-rollback.png) | `kubectl rollout undo` → back to `kubewatch-app:1.0.0` | **7 – Rolling Updates** / **12** | Rollback to the previous revision |
| 15 | [15-alert-delivered-app-log.png](15-alert-delivered-app-log.png) | App logs: `ALERT FIRING` / `ALERT RESOLVED` received from Alertmanager's webhook | **11 – PromQL & Alerting** | Alertmanager notifications delivered to the application |

## Notes
- Terminal screenshots (01, 02, 11–15) are real command output rendered in a terminal window; in 14 repeated "Waiting…" lines and the tail of the JSON were trimmed to fit a slide.
- Slide 11 has three candidates. If space is tight, use **6** (alert firing) and **8** (PromQL graph).
- The gaps in some graphs (around 23:30–23:38 / 18:00–18:09 UTC) are when the PC was restarted, not an app fault.
- Pod restart counts of 2 come from PC restarts, not from application crashes.
- To retake any screenshot: run `scripts\port-forward.bat` and `scripts\generate-traffic.bat`, then open the URL listed in `docs/DEMO_GUIDE.md`.
