package com.kubewatch.service;

import com.fasterxml.jackson.databind.JsonNode;
import com.kubewatch.config.KubeWatchProperties;
import org.springframework.http.MediaType;
import org.springframework.http.client.SimpleClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

/**
 * Minimal client for the Prometheus HTTP API (/api/v1/query, /api/v1/query_range, /api/v1/alerts).
 * Timeouts are short so the dashboard degrades quickly to standalone mode when Prometheus is absent.
 */
@Component
public class PrometheusClient {

    /** One instant-vector element: its labels and value (NaN when Prometheus returns NaN). */
    public record Sample(Map<String, String> labels, double value) {
        public String label(String name) {
            return labels.getOrDefault(name, "");
        }
    }

    /** One range-vector series: labels plus [epochSeconds, value] points. */
    public record Series(Map<String, String> labels, List<double[]> points) {
    }

    private final RestClient rest;

    public PrometheusClient(KubeWatchProperties props) {
        SimpleClientHttpRequestFactory factory = new SimpleClientHttpRequestFactory();
        factory.setConnectTimeout(1000);
        factory.setReadTimeout(3000);
        this.rest = RestClient.builder()
                .baseUrl(props.prometheusUrl())
                .requestFactory(factory)
                .build();
    }

    public List<Sample> query(String promql) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("query", promql);
        JsonNode result = post("/api/v1/query", form).path("data").path("result");
        List<Sample> samples = new ArrayList<>();
        for (JsonNode node : result) {
            samples.add(new Sample(labels(node), parse(node.path("value").path(1).asText())));
        }
        return samples;
    }

    /** Convenience: the value of a query expected to return a single element, or NaN. */
    public double scalar(String promql) {
        List<Sample> samples = query(promql);
        return samples.isEmpty() ? Double.NaN : samples.get(0).value();
    }

    public List<Series> queryRange(String promql, Duration window, Duration step) {
        Instant end = Instant.now();
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("query", promql);
        form.add("start", String.valueOf(end.minus(window).getEpochSecond()));
        form.add("end", String.valueOf(end.getEpochSecond()));
        form.add("step", step.toSeconds() + "s");
        JsonNode result = post("/api/v1/query_range", form).path("data").path("result");
        List<Series> series = new ArrayList<>();
        for (JsonNode node : result) {
            List<double[]> points = new ArrayList<>();
            for (JsonNode p : node.path("values")) {
                points.add(new double[]{p.path(0).asDouble(), parse(p.path(1).asText())});
            }
            series.add(new Series(labels(node), points));
        }
        return series;
    }

    /** Raw alerts array from /api/v1/alerts (pending and firing). */
    public JsonNode alerts() {
        JsonNode body = rest.get().uri("/api/v1/alerts").retrieve().body(JsonNode.class);
        return body == null ? null : body.path("data").path("alerts");
    }

    private JsonNode post(String path, MultiValueMap<String, String> form) {
        JsonNode body = rest.post()
                .uri(path)
                .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                .body(form)
                .retrieve()
                .body(JsonNode.class);
        if (body == null || !"success".equals(body.path("status").asText())) {
            throw new IllegalStateException("Prometheus query failed: " + (body == null ? "empty response" : body));
        }
        return body;
    }

    private static Map<String, String> labels(JsonNode node) {
        Map<String, String> labels = new HashMap<>();
        node.path("metric").fields().forEachRemaining(e -> labels.put(e.getKey(), e.getValue().asText()));
        return labels;
    }

    private static double parse(String s) {
        try {
            return Double.parseDouble(s);
        } catch (NumberFormatException e) {
            return Double.NaN;
        }
    }
}
