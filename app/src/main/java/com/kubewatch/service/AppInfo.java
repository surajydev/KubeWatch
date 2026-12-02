package com.kubewatch.service;

import com.kubewatch.config.KubeWatchProperties;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.boot.SpringBootVersion;
import org.springframework.boot.info.BuildProperties;
import org.springframework.stereotype.Component;

import java.net.InetAddress;
import java.time.Duration;
import java.time.Instant;
import java.util.LinkedHashMap;
import java.util.Map;

/** Identity of this running instance: version, pod name, namespace and uptime. */
@Component
public class AppInfo {

    private final String version;
    private final String hostname;
    private final String namespace;
    private final Instant startedAt = Instant.now();

    public AppInfo(KubeWatchProperties props, ObjectProvider<BuildProperties> buildProperties) {
        String v = props.version();
        if (v == null || v.isBlank()) {
            BuildProperties build = buildProperties.getIfAvailable();
            v = build != null ? build.getVersion() : "dev";
        }
        this.version = v;
        this.hostname = resolveHostname();
        String ns = System.getenv("POD_NAMESPACE");
        this.namespace = (ns == null || ns.isBlank()) ? "local" : ns;
    }

    private static String resolveHostname() {
        String env = System.getenv("HOSTNAME"); // equals the pod name inside Kubernetes
        if (env != null && !env.isBlank()) {
            return env;
        }
        try {
            return InetAddress.getLocalHost().getHostName();
        } catch (Exception e) {
            return "unknown";
        }
    }

    public String version() {
        return version;
    }

    public String hostname() {
        return hostname;
    }

    public String namespace() {
        return namespace;
    }

    public long uptimeSeconds() {
        return Duration.between(startedAt, Instant.now()).toSeconds();
    }

    public Map<String, Object> asMap() {
        Map<String, Object> m = new LinkedHashMap<>();
        m.put("name", "kubewatch-app");
        m.put("version", version);
        m.put("hostname", hostname);
        m.put("namespace", namespace);
        m.put("startedAt", startedAt.toString());
        m.put("uptimeSeconds", uptimeSeconds());
        m.put("springBootVersion", SpringBootVersion.getVersion());
        m.put("javaVersion", System.getProperty("java.version"));
        return m;
    }
}
