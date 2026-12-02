@echo off
REM ============================================================
REM KubeWatch - port forwards with automatic reconnect
REM Each forward runs in its own window and restarts itself if the
REM target pod is replaced (pod deletion, liveness restart, rollout).
REM Close the windows to stop them.
REM ============================================================
REM Close forwards left over from an earlier run, otherwise they keep holding the ports.
REM (Matched by command line: on Windows 11 the windows live inside Windows Terminal, so titles don't work.)
powershell -NoProfile -Command "Get-CimInstance Win32_Process | Where-Object { ($_.Name -eq 'cmd.exe' -and $_.CommandLine -match 'port-forward svc/') -or ($_.Name -eq 'kubectl.exe' -and $_.CommandLine -match 'port-forward') } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }" >nul 2>&1

echo.
echo   KubeWatch dashboard:  http://localhost:8080
echo   Grafana:              http://localhost:3000   (admin / kubewatch-admin)
echo   Prometheus:           http://localhost:9090
echo   Alertmanager:         http://localhost:9093
echo.

start "PF app :8080" cmd /k "for /l %%i in (0,0,1) do @(kubectl port-forward svc/kubewatch-app 8080:8080 -n kubewatch & echo [port-forward] reconnecting in 2s... & timeout /t 2 /nobreak >nul)"
start "PF prometheus :9090" cmd /k "for /l %%i in (0,0,1) do @(kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 -n monitoring & echo [port-forward] reconnecting in 2s... & timeout /t 2 /nobreak >nul)"
start "PF grafana :3000" cmd /k "for /l %%i in (0,0,1) do @(kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring & echo [port-forward] reconnecting in 2s... & timeout /t 2 /nobreak >nul)"
start "PF alertmanager :9093" cmd /k "for /l %%i in (0,0,1) do @(kubectl port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093 -n monitoring & echo [port-forward] reconnecting in 2s... & timeout /t 2 /nobreak >nul)"

echo Port-forwards started in 4 windows. Opening the dashboard in 5 seconds...
timeout /t 5 /nobreak >nul
start "" http://localhost:8080
