package com.kubewatch.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.kubewatch.service.AppInfo;
import io.micrometer.core.instrument.MeterRegistry;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.ArrayDeque;
import java.util.ArrayList;
import java.util.Deque;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * Receiver for Alertmanager's webhook notifications (configured in monitoring/values.yaml).
 * Closes the alerting loop: Prometheus rule -> Alertmanager -> this endpoint.
 * <p>
 * Every notification is logged (visible with {@code kubectl logs}) and counted in
 * {@code kubewatch_alert_notifications_total}, which Prometheus aggregates across all replicas.
 * The in-memory list at GET /api/alerts/received is per pod, because each notification reaches one replica.
 */
@RestController
public class AlertWebhookController {

    private static final Logger log = LoggerFactory.getLogger(AlertWebhookController.class);
    private static final int MAX_RECENT = 50;

    private final MeterRegistry registry;
    private final AppInfo appInfo;
    private final Deque<Map<String, Object>> recent = new ArrayDeque<>();

    public AlertWebhookController(MeterRegistry registry, AppInfo appInfo) {
        this.registry = registry;
        this.appInfo = appInfo;
    }

    @PostMapping("/api/alerts/webhook")
    public Map<String, Object> receive(@RequestBody JsonNode payload) {
        int count = 0;
        for (JsonNode alert : payload.path("alerts")) {
            String name = alert.path("labels").path("alertname").asText("unknown");
            String status = alert.path("status").asText("unknown");
            String severity = alert.path("labels").path("severity").asText("none");
            String summary = alert.path("annotations").path("summary").asText("");

            registry.counter("kubewatch_alert_notifications_total",
                    "alertname", name, "status", status, "severity", severity).increment();
            if ("firing".equals(status)) {
                log.warn("ALERT FIRING   [{}] {} - {}", severity, name, summary);
            } else {
                log.info("ALERT RESOLVED [{}] {} - {}", severity, name, summary);
            }

            Map<String, Object> entry = new LinkedHashMap<>();
            entry.put("receivedAt", Instant.now().toString());
            entry.put("alertname", name);
            entry.put("status", status);
            entry.put("severity", severity);
            entry.put("summary", summary);
            entry.put("startsAt", alert.path("startsAt").asText(""));
            synchronized (recent) {
                recent.addFirst(entry);
                while (recent.size() > MAX_RECENT) {
                    recent.removeLast();
                }
            }
            count++;
        }
        return Map.of("received", count, "pod", appInfo.hostname());
    }

    @GetMapping("/api/alerts/received")
    public Map<String, Object> received() {
        List<Map<String, Object>> copy;
        synchronized (recent) {
            copy = new ArrayList<>(recent);
        }
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("pod", appInfo.hostname());
        m.put("note", "Notifications received by this replica only");
        m.put("notifications", copy);
        return m;
    }
}
