package com.kubewatch.service;

import io.micrometer.core.instrument.Gauge;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.Timer;
import org.springframework.stereotype.Component;

import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.TimeUnit;

/**
 * Reads this pod's own Micrometer meters. Used when Prometheus is unreachable (standalone mode)
 * and to show per-instance details alongside the cluster view.
 */
@Component
public class LocalMetrics {

    private final MeterRegistry registry;

    public LocalMetrics(MeterRegistry registry) {
        this.registry = registry;
    }

    public Map<String, Object> snapshot() {
        long requests = 0;
        long errors = 0;
        double totalMs = 0;
        for (Timer t : registry.find("http.server.requests").timers()) {
            String uri = t.getId().getTag("uri");
            if (uri != null && uri.startsWith("/actuator")) {
                continue; // ignore probe and scrape traffic
            }
            long count = t.count();
            requests += count;
            totalMs += t.totalTime(TimeUnit.MILLISECONDS);
            String status = t.getId().getTag("status");
            if (status != null && status.startsWith("5")) {
                errors += count;
            }
        }

        double heapUsed = registry.find("jvm.memory.used").tag("area", "heap").gauges()
                .stream().mapToDouble(Gauge::value).sum();
        double heapMax = registry.find("jvm.memory.max").tag("area", "heap").gauges()
                .stream().mapToDouble(Gauge::value).filter(v -> v > 0).sum();
        Gauge cpu = registry.find("process.cpu.usage").gauge();

        Map<String, Object> m = new LinkedHashMap<>();
        m.put("requests", requests);
        m.put("errors", errors);
        m.put("avgLatencyMs", requests == 0 ? null : round(totalMs / requests));
        m.put("heapUsedBytes", (long) heapUsed);
        m.put("heapMaxBytes", (long) heapMax);
        m.put("processCpu", cpu == null || Double.isNaN(cpu.value()) ? null : round(cpu.value()));
        return m;
    }

    private static double round(double v) {
        return Math.round(v * 1000.0) / 1000.0;
    }
}
