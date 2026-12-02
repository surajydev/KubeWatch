package com.kubewatch.controller;

import com.fasterxml.jackson.databind.JsonNode;
import com.kubewatch.config.KubeWatchProperties;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.atomic.AtomicInteger;

/**
 * In-cluster traffic generator. Requests go to the app's Kubernetes Service (not to localhost), so
 * kube-proxy load-balances them across every ready replica.
 * <ul>
 *   <li><b>burst</b> ({@code seconds=0}): sends all requests now and returns how many each pod served.</li>
 *   <li><b>spread</b> ({@code seconds>0}): sends them evenly over that many seconds in the background and
 *       returns immediately. Use this for anything Prometheus should see as a <i>rate</i>: a counter series
 *       is created on its first request, and {@code rate()} ignores the jump from "no series" to its first
 *       value, so a single burst right after a pod starts is invisible to graphs and alerts.</li>
 * </ul>
 */
@RestController
public class TrafficController {

    private static final Logger log = LoggerFactory.getLogger(TrafficController.class);
    private static final int MAX_REQUESTS = 1000;
    private static final int MAX_SECONDS = 600;
    private static final int CONCURRENCY = 8;

    private final KubeWatchProperties props;
    private final RestClient client;
    // Several spread jobs may run at once (e.g. background traffic plus an error injection).
    private final ExecutorService background = Executors.newCachedThreadPool(r -> {
        Thread t = new Thread(r, "traffic-spread");
        t.setDaemon(true);
        return t;
    });

    public TrafficController(KubeWatchProperties props) {
        this.props = props;
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(2000);
        factory.setReadTimeout(5000);
        this.client = RestClient.builder().baseUrl(props.serviceUrl()).requestFactory(factory).build();
    }

    @PostMapping("/api/traffic")
    public ResponseEntity<Map<String, Object>> traffic(@RequestParam(defaultValue = "50") int count,
                                                       @RequestParam(defaultValue = "ok") String kind,
                                                       @RequestParam(defaultValue = "0") int seconds) {
        if (!props.chaosEnabled()) {
            return ResponseEntity.status(HttpStatus.FORBIDDEN).body(Map.of("message", "Demo endpoints disabled"));
        }
        int n = Math.max(1, Math.min(count, MAX_REQUESTS));
        String path = "error".equals(kind) ? "/api/error-demo" : "/api/metrics-demo";
        return seconds > 0 ? spread(n, path, Math.min(seconds, MAX_SECONDS)) : burst(n, path);
    }

    private ResponseEntity<Map<String, Object>> burst(int n, String path) {
        Tally tally = new Tally();
        Instant start = Instant.now();
        ExecutorService pool = Executors.newFixedThreadPool(CONCURRENCY);
        try {
            List<Future<?>> futures = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                futures.add(pool.submit(() -> sendOne(path, tally)));
            }
            for (Future<?> f : futures) {
                try {
                    f.get();
                } catch (Exception ignored) {
                    // counted in sendOne
                }
            }
        } finally {
            pool.shutdown();
        }
        Map<String, Object> result = base(path, n);
        result.put("mode", "burst");
        result.put("succeeded", tally.ok.get());
        result.put("http5xx", tally.errors.get());
        result.put("failed", tally.failed.get());
        result.put("durationMs", Duration.between(start, Instant.now()).toMillis());
        result.put("servedByPod", tally.distribution());
        return ResponseEntity.ok(result);
    }

    private ResponseEntity<Map<String, Object>> spread(int n, String path, int seconds) {
        long gapMs = Math.max(1, seconds * 1000L / n);
        background.submit(() -> {
            Tally tally = new Tally();
            for (int i = 0; i < n && !Thread.currentThread().isInterrupted(); i++) {
                sendOne(path, tally);
                try {
                    Thread.sleep(gapMs);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                }
            }
            log.info("Traffic finished: {} x {} -> ok={} 5xx={} failed={} servedByPod={}",
                    n, path, tally.ok.get(), tally.errors.get(), tally.failed.get(), tally.distribution());
        });
        Map<String, Object> result = base(path, n);
        result.put("mode", "spread");
        result.put("overSeconds", seconds);
        result.put("message", "Sending " + n + " requests over " + seconds + "s in the background");
        return ResponseEntity.accepted().body(result);
    }

    private Map<String, Object> base(String path, int n) {
        Map<String, Object> result = new LinkedHashMap<>();
        result.put("action", "traffic");
        result.put("target", props.serviceUrl() + path);
        result.put("requests", n);
        return result;
    }

    private void sendOne(String path, Tally tally) {
        try {
            // "Connection: close" forces a new TCP connection per request, so kube-proxy
            // picks a backend pod each time instead of reusing one keep-alive connection.
            JsonNode body = client.get().uri(path).header("Connection", "close").retrieve().body(JsonNode.class);
            tally.ok.incrementAndGet();
            tally.count(body);
        } catch (RestClientResponseException e) {
            tally.errors.incrementAndGet();
            tally.count(e.getResponseBodyAs(JsonNode.class));
        } catch (Exception e) {
            tally.failed.incrementAndGet();
        }
    }

    private static final class Tally {
        final AtomicInteger ok = new AtomicInteger();
        final AtomicInteger errors = new AtomicInteger();
        final AtomicInteger failed = new AtomicInteger();
        final Map<String, AtomicInteger> byPod = new ConcurrentHashMap<>();

        void count(JsonNode body) {
            String pod = body == null ? "unknown" : body.path("hostname").asText("unknown");
            byPod.computeIfAbsent(pod, k -> new AtomicInteger()).incrementAndGet();
        }

        Map<String, Integer> distribution() {
            Map<String, Integer> d = new TreeMap<>();
            byPod.forEach((pod, c) -> d.put(pod, c.get()));
            return d;
        }
    }
}
