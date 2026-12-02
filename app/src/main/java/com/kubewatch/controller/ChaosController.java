package com.kubewatch.controller;

import com.kubewatch.config.KubeWatchProperties;
import com.kubewatch.service.AppInfo;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.availability.AvailabilityChangeEvent;
import org.springframework.boot.availability.LivenessState;
import org.springframework.boot.availability.ReadinessState;
import org.springframework.context.ApplicationContext;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;
import java.util.concurrent.Executors;
import java.util.concurrent.ScheduledExecutorService;
import java.util.concurrent.TimeUnit;

/**
 * Fault-injection endpoints for the live demo. Each one acts on the single replica that receives the request.
 * <ul>
 *   <li>POST /api/load – burns CPU so the HorizontalPodAutoscaler scales the deployment out.</li>
 *   <li>POST /api/chaos/liveness – marks the app BROKEN; the liveness probe fails and kubelet restarts the container.</li>
 *   <li>POST /api/chaos/readiness – refuses traffic for N seconds; the pod is removed from the Service endpoints.</li>
 * </ul>
 * Disable with CHAOS_ENABLED=false.
 */
@RestController
@RequestMapping("/api")
public class ChaosController {

    private static final Logger log = LoggerFactory.getLogger(ChaosController.class);
    private static final int MAX_LOAD_SECONDS = 300;
    private static final int MAX_LOAD_THREADS = 4;

    private final ApplicationContext context;
    private final KubeWatchProperties props;
    private final AppInfo appInfo;
    private final ScheduledExecutorService scheduler = Executors.newSingleThreadScheduledExecutor(r -> {
        Thread t = new Thread(r, "chaos-scheduler");
        t.setDaemon(true);
        return t;
    });
    private volatile Instant loadUntil = Instant.EPOCH;

    public ChaosController(ApplicationContext context, KubeWatchProperties props, AppInfo appInfo) {
        this.context = context;
        this.props = props;
        this.appInfo = appInfo;
    }

    @PostMapping("/load")
    public ResponseEntity<Map<String, Object>> load(@RequestParam(defaultValue = "60") int seconds,
                                                    @RequestParam(defaultValue = "2") int threads) {
        if (!props.chaosEnabled()) {
            return disabled();
        }
        int secs = Math.max(1, Math.min(seconds, MAX_LOAD_SECONDS));
        int n = Math.max(1, Math.min(threads, MAX_LOAD_THREADS));
        Instant until = Instant.now().plusSeconds(secs);
        loadUntil = until;
        for (int i = 0; i < n; i++) {
            Thread t = new Thread(() -> burnCpu(until), "cpu-load-" + i);
            t.setDaemon(true);
            t.start();
        }
        log.warn("CHAOS: generating CPU load on {} thread(s) for {}s", n, secs);
        return ResponseEntity.accepted().body(result("cpu-load",
                "Burning CPU on " + n + " thread(s) for " + secs + "s. Watch: kubectl get hpa -n kubewatch -w"));
    }

    @GetMapping("/load")
    public Map<String, Object> loadStatus() {
        Map<String, Object> m = result("cpu-load", "status");
        m.put("active", Instant.now().isBefore(loadUntil));
        m.put("until", loadUntil.toString());
        return m;
    }

    @PostMapping("/chaos/liveness")
    public ResponseEntity<Map<String, Object>> breakLiveness() {
        if (!props.chaosEnabled()) {
            return disabled();
        }
        log.error("CHAOS: liveness set to BROKEN - kubelet will restart this container");
        AvailabilityChangeEvent.publish(context, LivenessState.BROKEN);
        return ResponseEntity.accepted().body(result("liveness-broken",
                "/actuator/health/liveness now returns 503. After 3 failed probes (~30s) kubelet restarts the container."));
    }

    @PostMapping("/chaos/readiness")
    public ResponseEntity<Map<String, Object>> refuseTraffic(@RequestParam(defaultValue = "60") int seconds) {
        if (!props.chaosEnabled()) {
            return disabled();
        }
        int secs = Math.max(5, Math.min(seconds, MAX_LOAD_SECONDS));
        log.warn("CHAOS: refusing traffic for {}s", secs);
        AvailabilityChangeEvent.publish(context, ReadinessState.REFUSING_TRAFFIC);
        scheduler.schedule(() -> {
            AvailabilityChangeEvent.publish(context, ReadinessState.ACCEPTING_TRAFFIC);
            log.info("CHAOS: accepting traffic again");
        }, secs, TimeUnit.SECONDS);
        return ResponseEntity.accepted().body(result("readiness-refusing",
                "Pod marked NOT READY for " + secs + "s; the Service stops routing to it, then it recovers automatically."));
    }

    private static void burnCpu(Instant until) {
        double x = 0;
        while (Instant.now().isBefore(until)) {
            for (int i = 0; i < 100_000; i++) {
                x += Math.sqrt(i) * Math.sin(i);
            }
        }
        if (x == 42) { // keep the JIT from removing the loop
            log.trace("unlikely");
        }
    }

    private Map<String, Object> result(String action, String message) {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("action", action);
        m.put("pod", appInfo.hostname());
        m.put("message", message);
        m.put("timestamp", Instant.now().toString());
        return m;
    }

    private ResponseEntity<Map<String, Object>> disabled() {
        return ResponseEntity.status(HttpStatus.FORBIDDEN)
                .body(result("disabled", "Chaos endpoints are disabled (CHAOS_ENABLED=false)"));
    }
}
