package com.kubewatch.controller;

import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.client.TestRestTemplate;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.test.web.servlet.MockMvc;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.forwardedUrl;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

// Point Prometheus at an unreachable address so the dashboard is deterministic (standalone mode)
// even if a real Prometheus happens to be port-forwarded on localhost:9090.
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT,
        properties = "kubewatch.prometheus-url=http://127.0.0.1:1")
@AutoConfigureMockMvc
class HomeControllerTest {

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private TestRestTemplate restTemplate;

    @Test
    void root_servesDashboard() throws Exception {
        mockMvc.perform(get("/"))
                .andExpect(status().isOk())
                .andExpect(forwardedUrl("index.html"));
    }

    @Test
    void infoEndpoint_returnsWelcome() throws Exception {
        mockMvc.perform(get("/api/info"))
                .andExpect(status().isOk())
                .andExpect(content().contentType(MediaType.APPLICATION_JSON))
                .andExpect(jsonPath("$.application").value("KubeWatch"))
                .andExpect(jsonPath("$.version").isNotEmpty())
                .andExpect(jsonPath("$.message").exists());
    }

    @Test
    void healthEndpoint_returnsUp() throws Exception {
        mockMvc.perform(get("/api/health"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"))
                .andExpect(jsonPath("$.application").value("kubewatch-app"))
                .andExpect(jsonPath("$.jvm").exists());
    }

    @Test
    void metricsDemoEndpoint_returnsProcessed() throws Exception {
        mockMvc.perform(get("/api/metrics-demo"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("processed"))
                .andExpect(jsonPath("$.application").value("kubewatch-app"));
    }

    @Test
    void errorDemoEndpoint_returns500() throws Exception {
        mockMvc.perform(get("/api/error-demo"))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.status").value("error"))
                .andExpect(jsonPath("$.code").value(500));
    }

    @Test
    void dashboard_fallsBackToStandaloneWithoutPrometheus() throws Exception {
        mockMvc.perform(get("/api/dashboard"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.mode").value("standalone"))
                .andExpect(jsonPath("$.app.version").isNotEmpty())
                .andExpect(jsonPath("$.local.heapUsedBytes").isNumber())
                .andExpect(jsonPath("$.alerts").isArray());
    }

    @Test
    void alertWebhook_acceptsAlertmanagerPayload() throws Exception {
        String payload = """
                {"receiver":"kubewatch-app","status":"firing","alerts":[
                  {"status":"firing","labels":{"alertname":"KubeWatchAppHighErrorRate","severity":"warning"},
                   "annotations":{"summary":"High HTTP 5xx error rate"},"startsAt":"2026-01-01T00:00:00Z"}]}
                """;
        mockMvc.perform(post("/api/alerts/webhook").contentType(MediaType.APPLICATION_JSON).content(payload))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.received").value(1));
        mockMvc.perform(get("/api/alerts/received"))
                .andExpect(jsonPath("$.notifications[0].alertname").value("KubeWatchAppHighErrorRate"));
    }

    @Test
    void cpuLoad_isAccepted() throws Exception {
        mockMvc.perform(post("/api/load").param("seconds", "1").param("threads", "1"))
                .andExpect(status().isAccepted())
                .andExpect(jsonPath("$.action").value("cpu-load"));
    }

    @Test
    void actuatorHealth_exposesProbeGroups() throws Exception {
        mockMvc.perform(get("/actuator/health")).andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
        mockMvc.perform(get("/actuator/health/liveness")).andExpect(status().isOk());
        mockMvc.perform(get("/actuator/health/readiness")).andExpect(status().isOk());
    }

    @Test
    void actuatorPrometheus_exportsAppAndLatencyHistogram() throws Exception {
        mockMvc.perform(get("/api/metrics-demo")).andExpect(status().isOk());

        ResponseEntity<String> response = restTemplate.getForEntity("/actuator/prometheus", String.class);
        assertThat(response.getStatusCode()).isEqualTo(HttpStatus.OK);
        assertThat(response.getBody())
                .contains("jvm_memory_used_bytes")
                .contains("kubewatch_requests_total")
                .contains("kubewatch_errors_total")
                // Required by the p95 latency panel and alert queries
                .contains("http_server_requests_seconds_bucket");
    }
}
