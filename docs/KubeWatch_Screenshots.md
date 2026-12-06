# KubeWatch — Live AWS Execution Screenshots

> **Environment:** AWS EC2 (`i-04c5bee552494cf07`, `65.0.6.17`, `ap-south-1b`) · Minikube Kubernetes · Spring Boot 3.2.5 · Prometheus · Grafana · Alertmanager  
> **Live Web Dashboard:** http://65.0.6.17:8080/  
> **Live Grafana:** http://65.0.6.17:3000/d/kubewatch-app-dashboard/kubewatch-application-dashboard  
> **Live Prometheus:** http://65.0.6.17:9090/  
> **Live Alertmanager:** http://65.0.6.17:9093/  

---

## 1. Live KubeWatch Web Dashboard (`http://65.0.6.17:8080/`)
Custom real-time dashboard served by Spring Boot in **Live · cluster** mode, displaying cluster health, availability (`2/2 up`), request rate, latency (`p95`), HTTP traffic, CPU/memory usage, and live pod table.

![Live KubeWatch Web Dashboard](../screenshots/11-frontend-dashboard.png)

---

## 2. Spring Boot Application Health API (`http://65.0.6.17:8080/api/health`)
JSON health response reporting `status: UP`, pod hostname, uptime, and JVM memory/CPU stats.

![App Health API](../screenshots/01-app-health-api.png)

---

## 3. Actuator Prometheus Metrics (`http://65.0.6.17:8080/actuator/prometheus`)
Micrometer metrics exposed at `/actuator/prometheus`, including custom `kubewatch_requests_total`, `kubewatch_errors_total`, HTTP metrics, and JVM telemetry.

![Actuator Prometheus Metrics](../screenshots/02-actuator-prometheus.png)

---

## 4. Kubernetes Cluster Status (`kubectl`)
All pods in `kubewatch` (`2/2 Running`) and `monitoring` namespaces, ClusterIP service, HPA (`2–5` replicas, `70%` CPU target), `ServiceMonitor`, and `PrometheusRule`.

![Kubernetes Cluster Status](../screenshots/09-kubectl-cluster-status.png)

---

## 5. Pod Self-Healing & Scaling (`kubectl`)
Live demonstration of Kubernetes ReplicaSet self-healing after deleting a pod (`Terminating` → new pod `Running` in 21s) and manual scaling (`replicas=4` → `replicas=2`).

![Pod Self-Healing and Scaling](../screenshots/10-kubectl-self-healing-scaling.png)

---

## 6. Prometheus Service Discovery & Targets (`http://65.0.6.17:9090/targets`)
`serviceMonitor/kubewatch/kubewatch-app-monitor/0` showing **2 / 2 UP** for both `kubewatch-app` pods alongside Grafana and Alertmanager targets.

![Prometheus Targets](../screenshots/03-prometheus-targets.png)

---

## 7. PromQL Request Rate Graph (`http://65.0.6.17:9090/query`)
Live PromQL graph (`sum by (pod)(rate(http_server_requests_seconds_count{application="kubewatch-app"}[1m]))`) showing load-balanced request rate across both pods and the generated traffic spike.

![Prometheus Query Graph](../screenshots/04-prometheus-graph.png)

---

## 8. Grafana — Application Health & HTTP Metrics (`http://65.0.6.17:3000`)
KubeWatch Application Dashboard (top panels): Pod status (`UP`), Running Pods (`2`), Pod Restarts (`0`), HTTP Request Rate, Latency (`p95`), 4xx/5xx error spike, and custom demo counters.

![Grafana Dashboard Top](../screenshots/07-grafana-dashboard-top.png)

---

## 9. Grafana — JVM & Kubernetes Resource Metrics (`http://65.0.6.17:3000`)
KubeWatch Application Dashboard (bottom panels): JVM Heap & Non-Heap memory, Pod CPU Usage, and Pod Memory Usage per replica.

![Grafana Dashboard Bottom](../screenshots/08-grafana-dashboard-bottom.png)

---

## 10. Prometheus Alert Rules (`http://65.0.6.17:9090/alerts`)
Custom `kubewatch-alerts` rule groups configured in Prometheus (`kubewatch-app-availability`, `kubewatch-pod-alerts`, `kubewatch-resource-alerts`).

![Prometheus Alerts](../screenshots/05-prometheus-alerts.png)

---

## 11. Alertmanager UI (`http://65.0.6.17:9093`)
Alertmanager receiving and grouping active alerts from Prometheus.

![Alertmanager UI](../screenshots/06-alertmanager.png)
