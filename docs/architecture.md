# KubeWatch – Architecture

## Components

| Component | Where | Role |
|-----------|-------|------|
| `kubewatch-app` Deployment | ns `kubewatch` | Spring Boot 3.2 service, 2–5 replicas, probes, ConfigMap env |
| `kubewatch-app` Service | ns `kubewatch` | ClusterIP :8080, load-balances across ready pods |
| HPA | ns `kubewatch` | scales 2–5 on CPU (70 % of request) |
| ServiceMonitor | ns `kubewatch` | scrape config for Prometheus (`/actuator/prometheus`, 15 s) |
| PrometheusRule | ns `kubewatch` | 10 alert rules |
| kube-prometheus-stack | ns `monitoring` | Prometheus Operator, Prometheus, Alertmanager, Grafana, kube-state-metrics, node-exporter |
| metrics-server | ns `kube-system` | resource metrics for the HPA and `kubectl top` |

## Inside the application

```mermaid
graph TB
    subgraph app["kubewatch-app (one pod)"]
        HC["HomeController<br/>/api/info · /api/health<br/>/api/metrics-demo · /api/error-demo"]
        DC["DashboardController<br/>/api/dashboard"]
        DS["DashboardService<br/>(3 s cache)"]
        PC["PrometheusClient"]
        LM["LocalMetrics"]
        WH["AlertWebhookController<br/>/api/alerts/webhook"]
        TC["TrafficController<br/>/api/traffic"]
        CC["ChaosController<br/>/api/load · /api/chaos/*"]
        MM["Micrometer registry<br/>/actuator/prometheus"]
        UI["static/index.html<br/>(dashboard UI)"]
    end
    UI -- "fetch every 5 s" --> DC --> DS
    DS --> PC -- "PromQL over HTTP" --> PROM[("Prometheus")]
    DS -. "fallback when Prometheus is down" .-> LM --> MM
    HC --> MM
    WH --> MM
    TC -- "via Service DNS" --> SVC[("kubewatch-app Service")]
    CC -- "AvailabilityChangeEvent" --> PROBES["liveness / readiness state"]
    AM[("Alertmanager")] --> WH
```

### Dashboard modes
| Mode | When | Data |
|------|------|------|
| **Live · cluster** | app can reach `PROMETHEUS_URL` | all replicas, pods table, 30-min series, HPA, alerts |
| **Live · this instance** | running locally without Prometheus | this JVM's Micrometer meters; charts built in the browser |
| **Demo · simulated** | page opened with no backend (file / Vercel) | generated sample data, labelled in the UI |
| **Connection lost** | backend was reachable, then failed | last data kept; retries every 5 s |

## Request and data flows

1. **Scraping** – the Prometheus Operator turns the ServiceMonitor into scrape config. Prometheus scrapes every pod endpoint behind the Service and adds `namespace`, `pod`, `service` labels.
2. **Dashboards** – Grafana and `/api/dashboard` run PromQL against Prometheus. Health-probe and scrape requests (`uri=/actuator/**`) are excluded from traffic, error and latency figures.
3. **Alerting** – Prometheus evaluates rules every 15 s → Alertmanager (grouping by `alertname, namespace`; critical inhibits matching warnings; `Watchdog` routed to a null receiver) → webhook `kubewatch-app.kubewatch.svc:8080/api/alerts/webhook` → logged + `kubewatch_alert_notifications_total`.
4. **Autoscaling** – metrics-server → HPA (CPU only; scale-down stabilisation 60 s).
5. **Rollouts** – RollingUpdate with `maxSurge 1`, `maxUnavailable 0`; readiness gates traffic; `preStop` sleep + Spring graceful shutdown drain in-flight requests.

## Key design decisions

| Decision | Why |
|----------|-----|
| Latency histogram enabled (`percentiles-histogram`) | p95/p99 must be computed in Prometheus to aggregate across pods; client-side percentiles can't be summed |
| HPA on CPU only | JVM heap does not shrink after load, so a memory target scales out and never back in |
| `JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=60` | heap follows the container limit; leaves room for non-heap memory under 512Mi |
| `AppDown` uses `or vector(0)` | with 0 replicas there are no targets and `up == 0` would return nothing |
| Traffic generator calls the Service, not localhost | `kubectl port-forward svc/...` pins to one pod; going through the Service shows real load balancing |
| Webhook receiver in the app | closes the alert loop without extra infrastructure; real receivers (email/Slack) slot into the same route |
| Minikube control-plane scrapes disabled | those components bind to localhost in Minikube and would raise permanent false "down" alerts |
| Monitoring chart pinned (93.11.0) | reproducible installs; values keys change between major chart versions |
