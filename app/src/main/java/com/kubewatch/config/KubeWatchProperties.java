package com.kubewatch.config;

import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * Typed view of the {@code kubewatch.*} settings in application.yaml.
 *
 * @param version       version override (APP_VERSION env var); blank means "use build-info"
 * @param prometheusUrl base URL of the Prometheus server queried by the dashboard API
 * @param serviceUrl    URL of the app's own Kubernetes Service, used by the traffic generator so requests
 *                      are load-balanced across replicas (port-forward would pin them to one pod)
 * @param chaosEnabled  whether the load / liveness / readiness / traffic demo endpoints are active
 */
@ConfigurationProperties(prefix = "kubewatch")
public record KubeWatchProperties(String version, String prometheusUrl, String serviceUrl, boolean chaosEnabled) {
}
