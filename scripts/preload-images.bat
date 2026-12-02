@echo off
setlocal EnableExtensions EnableDelayedExpansion
REM ============================================================
REM KubeWatch - pre-load the monitoring stack's images into Minikube
REM
REM Pulling large images from inside Minikube is unreliable on some
REM networks (DNS failures, downloads cut off). This pulls each image
REM with Docker Desktop on Windows (3 attempts) and copies it into
REM Minikube with "minikube image load". Images already in Minikube are
REM skipped, so after one successful run the demo needs no downloads.
REM
REM Image list = kube-prometheus-stack 93.11.0 with monitoring\values.yaml
REM (helm template ... | findstr image:). Update it if the chart version changes.
REM ============================================================

REM Make sure "docker" talks to Docker Desktop, not to Minikube's daemon.
set "DOCKER_HOST=" & set "DOCKER_TLS_VERIFY=" & set "DOCKER_CERT_PATH=" & set "MINIKUBE_ACTIVE_DOCKERD="

set IMAGES=^
 quay.io/prometheus-operator/prometheus-operator:v0.95.2^
 quay.io/prometheus-operator/prometheus-config-reloader:v0.95.2^
 quay.io/prometheus/prometheus:v3.15.1-distroless^
 quay.io/prometheus/alertmanager:v0.34.1^
 quay.io/prometheus/node-exporter:v1.13.1-distroless^
 registry.k8s.io/kube-state-metrics/kube-state-metrics:v2.20.0^
 docker.io/grafana/grafana:13.3.2-distroless^
 quay.io/kiwigrid/k8s-sidecar:2.14.3^
 ghcr.io/jkroepke/kube-webhook-certgen:1.11.1

minikube image ls > "%TEMP%\kw-minikube-images.txt" 2>nul
set /a FAILED=0
for %%I in (%IMAGES%) do (
    findstr /x /c:"%%I" "%TEMP%\kw-minikube-images.txt" >nul
    if not errorlevel 1 (
        echo   cached   %%I
    ) else (
        set "OK="
        for /l %%A in (1,1,3) do if not defined OK (
            echo   pulling  %%I  [attempt %%A/3]
            docker pull -q %%I >nul 2>&1 && set "OK=1"
        )
        if defined OK (
            minikube image load %%I >nul 2>&1 && (echo   loaded   %%I) || (echo   FAILED to load %%I into Minikube & set /a FAILED+=1)
        ) else (
            echo   FAILED to pull %%I - check the internet connection
            set /a FAILED+=1
        )
    )
)
del "%TEMP%\kw-minikube-images.txt" >nul 2>&1

if %FAILED% gtr 0 (
    echo   %FAILED% image^(s^) could not be pre-loaded. Kubernetes will try to pull them itself.
    endlocal & exit /b 1
)
endlocal & exit /b 0
