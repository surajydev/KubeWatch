package com.kubewatch.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.kubewatch.service.PrometheusClient.Sample;
import com.kubewatch.service.PrometheusClient.Series;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Builds the payload behind /api/dashboard.
 * <ul>
 *   <li><b>cluster mode</b> – Prometheus is reachable: cluster-wide numbers for every replica, pod table,
 *       time series, HPA state and active alerts.</li>
 *   <li><b>standalone mode</b> – Prometheus is unreachable: only this instance's own Micrometer metrics.</li>
 * </ul>
 * Results are cached briefly so several open browser tabs don't multiply the load on Prometheus.
 */
@Service
public class DashboardService {

    private static final Logger log = LoggerFactory.getLogger(DashboardService.class);

    private static final String NS = "namespace=\"kubewatch\"";
    /** kube-state-metrics series (limits, container info) carry the container name. */
    private static final String CONTAINER = NS + ", container=\"kubewatch-app\"";
    /**
     * cAdvisor CPU/memory: use the pod-level cgroup series (container=""). They exist on every runtime,
     * whereas per-container series are missing on Minikube's Docker driver.
     */
    private static final String CADVISOR = NS + ", pod=~\"kubewatch-app-.*\", container=\"\"";
    /** Business traffic only: probes and Prometheus scrapes are excluded. */
    private static final String HTTP = "application=\"kubewatch-app\", uri!~\"/actuator.*\"";
    private static final Duration CACHE_TTL = Duration.ofSeconds(3);
    private static final Duration WINDOW = Duration.ofMinutes(30);
    private static final Duration STEP = Duration.ofSeconds(30);

    private final PrometheusClient prometheus;
    private final LocalMetrics localMetrics;
    private final AppInfo appInfo;

    private Map<String, Object> cached;
    private Instant cachedAt = Instant.EPOCH;

    public DashboardService(PrometheusClient prometheus, LocalMetrics localMetrics, AppInfo appInfo) {
        this.prometheus = prometheus;
        this.localMetrics = localMetrics;
        this.appInfo = appInfo;
    }

    public synchronized Map<String, Object> dashboard() {
        if (cached != null && Instant.now().isBefore(cachedAt.plus(CACHE_TTL))) {
            return cached;
        }
        Map<String, Object> out = new LinkedHashMap<>();
        out.put("generatedAt", Instant.now().toString());
        out.put("app", appInfo.asMap());
        out.put("local", localMetrics.snapshot());
        try {
            out.put("cluster", cluster());
            out.put("alerts", alerts());
            out.put("mode", "cluster");
        } catch (Exception e) {
            log.debug("Prometheus unavailable, serving standalone dashboard: {}", e.getMessage());
            out.put("mode", "standalone");
            out.put("cluster", null);
            out.put("alerts", List.of());
            out.put("prometheusError", e.getClass().getSimpleName() + ": " + e.getMessage());
        }
        cached = out;
        cachedAt = Instant.now();
        return out;
    }

    private Map<String, Object> cluster() {
        Map<String, Object> c = new LinkedHashMap<>();
        c.put("targetsUp", num(prometheus.scalar("sum(up{job=\"kubewatch-app\"})")));
        c.put("targetsTotal", num(prometheus.scalar("count(up{job=\"kubewatch-app\"})")));
        c.put("requestRate", num(prometheus.scalar(
                "sum(rate(http_server_requests_seconds_count{" + HTTP + "}[1m]))")));
        c.put("errorRate", num(prometheus.scalar(
                "sum(rate(http_server_requests_seconds_count{" + HTTP + ", status=~\"5..\"}[1m]))"
                        + " / sum(rate(http_server_requests_seconds_count{" + HTTP + "}[1m]))")));
        c.put("p95LatencySeconds", num(prometheus.scalar(
                "histogram_quantile(0.95, sum by (le) (rate(http_server_requests_seconds_bucket{" + HTTP + "}[5m])))")));
        c.put("cpuCores", num(prometheus.scalar(
                "sum(rate(container_cpu_usage_seconds_total{" + CADVISOR + "}[2m]))")));
        c.put("cpuLimitCores", num(prometheus.scalar(
                "sum(kube_pod_container_resource_limits{" + CONTAINER + ", resource=\"cpu\"})")));
        c.put("memoryBytes", num(prometheus.scalar(
                "sum(container_memory_working_set_bytes{" + CADVISOR + "})")));
        c.put("memoryLimitBytes", num(prometheus.scalar(
                "sum(kube_pod_container_resource_limits{" + CONTAINER + ", resource=\"memory\"})")));
        c.put("alertNotifications", num(prometheus.scalar(
                "sum(kubewatch_alert_notifications_total)")));
        c.put("hpa", hpa());
        c.put("pods", pods());
        c.put("series", series());
        return c;
    }

    private Map<String, Object> hpa() {
        Map<String, Object> h = new LinkedHashMap<>();
        h.put("current", num(prometheus.scalar("sum(kube_horizontalpodautoscaler_status_current_replicas{" + NS + "})")));
        h.put("desired", num(prometheus.scalar("sum(kube_horizontalpodautoscaler_status_desired_replicas{" + NS + "})")));
        h.put("min", num(prometheus.scalar("sum(kube_horizontalpodautoscaler_spec_min_replicas{" + NS + "})")));
        h.put("max", num(prometheus.scalar("sum(kube_horizontalpodautoscaler_spec_max_replicas{" + NS + "})")));
        return h;
    }

    private List<Map<String, Object>> pods() {
        Map<String, Map<String, Object>> pods = new TreeMap<>();
        for (Sample s : prometheus.query("kube_pod_status_phase{" + NS + "} == 1")) {
            Map<String, Object> p = pods.computeIfAbsent(s.label("pod"), DashboardService::newPod);
            p.put("phase", s.label("phase"));
        }
        // Only pods that kube-state-metrics currently reports are listed; the rest just enrich them.
        for (Sample s : prometheus.query("kube_pod_status_ready{" + NS + ", condition=\"true\"}")) {
            Map<String, Object> p = pods.get(s.label("pod"));
            if (p != null) p.put("ready", s.value() == 1);
        }
        enrich(pods, "sum by (pod) (rate(container_cpu_usage_seconds_total{" + CADVISOR + "}[2m]))", "cpuCores");
        enrich(pods, "sum by (pod) (container_memory_working_set_bytes{" + CADVISOR + "})", "memoryBytes");
        enrich(pods, "sum by (pod) (kube_pod_container_status_restarts_total{" + NS + "})", "restarts");
        enrich(pods, "sum by (pod) (rate(http_server_requests_seconds_count{" + HTTP + "}[1m]))", "requestRate");
        for (Sample s : prometheus.query("kube_pod_container_info{" + CONTAINER + "}")) {
            Map<String, Object> p = pods.get(s.label("pod"));
            if (p != null) p.put("image", s.label("image"));
        }
        for (Sample s : prometheus.query("kube_pod_created{" + NS + "}")) {
            Map<String, Object> p = pods.get(s.label("pod"));
            if (p != null) p.put("createdAt", Instant.ofEpochSecond((long) s.value()).toString());
        }
        return new ArrayList<>(pods.values());
    }

    private static Map<String, Object> newPod(String name) {
        Map<String, Object> p = new LinkedHashMap<>();
        p.put("name", name);
        p.put("phase", "Unknown");
        p.put("ready", false);
        return p;
    }

    private void enrich(Map<String, Map<String, Object>> pods, String promql, String key) {
        for (Sample s : prometheus.query(promql)) {
            Map<String, Object> p = pods.get(s.label("pod"));
            if (p != null) p.put(key, num(s.value()));
        }
    }

    private Map<String, Object> series() {
        Map<String, Object> s = new LinkedHashMap<>();
        s.put("cpuCores", range("sum(rate(container_cpu_usage_seconds_total{" + CADVISOR + "}[2m]))"));
        s.put("memoryBytes", range("sum(container_memory_working_set_bytes{" + CADVISOR + "})"));
        s.put("requestRate", range("sum(rate(http_server_requests_seconds_count{" + HTTP + "}[1m]))"));
        s.put("errorRate", range("sum(rate(http_server_requests_seconds_count{" + HTTP + ", status=~\"5..\"}[1m]))"));
        s.put("readyPods", range("sum(kube_pod_status_ready{" + NS + ", condition=\"true\"})"));
        return s;
    }

    private List<double[]> range(String promql) {
        List<Series> result = prometheus.queryRange(promql, WINDOW, STEP);
        if (result.isEmpty()) {
            return List.of();
        }
        return result.get(0).points().stream()
                .filter(p -> !Double.isNaN(p[1]) && !Double.isInfinite(p[1]))
                .toList();
    }

    private List<Map<String, Object>> alerts() {
        JsonNode alerts = prometheus.alerts();
        List<Map<String, Object>> out = new ArrayList<>();
        if (alerts == null) {
            return out;
        }
        for (JsonNode a : alerts) {
            String name = a.path("labels").path("alertname").asText();
            if (name.equals("Watchdog") || name.equals("InfoInhibitor")) {
                continue; // always-on heartbeat alerts from kube-prometheus-stack
            }
            Map<String, Object> m = new LinkedHashMap<>();
            m.put("name", name);
            m.put("state", a.path("state").asText());
            m.put("severity", a.path("labels").path("severity").asText("none"));
            m.put("namespace", a.path("labels").path("namespace").asText(""));
            m.put("pod", a.path("labels").path("pod").asText(""));
            m.put("summary", a.path("annotations").path("summary").asText(""));
            m.put("description", a.path("annotations").path("description").asText(""));
            m.put("activeAt", a.path("activeAt").asText(""));
            m.put("kubewatch", name.startsWith("KubeWatch"));
            out.add(m);
        }
        out.sort(Comparator
                .comparing((Map<String, Object> m) -> !(Boolean) m.get("kubewatch"))
                .thenComparing(m -> !"firing".equals(m.get("state")))
                .thenComparing(m -> (String) m.get("name")));
        return out;
    }

    /** JSON has no NaN/Infinity, so non-finite values become null. */
    private static Double num(double v) {
        return Double.isNaN(v) || Double.isInfinite(v) ? null : v;
    }
}
