@echo off
setlocal EnableExtensions
REM ============================================================
REM KubeWatch - health check of the whole setup (PASS / FAIL per item)
REM ============================================================
set /a FAILS=0
echo.
echo ============================================================
echo   KubeWatch - Verification
echo ============================================================

echo.
echo --- Tools ---
for %%T in (docker minikube kubectl helm) do (
    where %%T >nul 2>&1 && (echo   PASS  %%T installed) || (echo   FAIL  %%T missing & set /a FAILS+=1)
)
docker info >nul 2>&1 && (echo   PASS  Docker Desktop running) || (echo   FAIL  Docker Desktop not running & set /a FAILS+=1)

echo.
echo --- Cluster ---
kubectl cluster-info >nul 2>&1 && (echo   PASS  Kubernetes API reachable) || (echo   FAIL  Kubernetes API not reachable - run: minikube start & set /a FAILS+=1 & goto :summary)
kubectl rollout status deployment/kubewatch-app -n kubewatch --timeout=5s >nul 2>&1 && (echo   PASS  kubewatch-app deployment available) || (echo   FAIL  kubewatch-app deployment not available & set /a FAILS+=1)
kubectl get hpa kubewatch-app-hpa -n kubewatch >nul 2>&1 && (echo   PASS  HPA exists) || (echo   FAIL  HPA missing & set /a FAILS+=1)
helm status monitoring -n monitoring 2>nul | findstr /c:"STATUS: deployed" >nul && (echo   PASS  monitoring Helm release deployed) || (echo   FAIL  monitoring Helm release not deployed & set /a FAILS+=1)
kubectl get servicemonitor kubewatch-app-monitor -n kubewatch >nul 2>&1 && (echo   PASS  ServiceMonitor exists) || (echo   FAIL  ServiceMonitor missing & set /a FAILS+=1)
kubectl get prometheusrule kubewatch-alerts -n kubewatch >nul 2>&1 && (echo   PASS  PrometheusRule exists) || (echo   FAIL  PrometheusRule missing & set /a FAILS+=1)
kubectl get configmap kubewatch-grafana-dashboard -n monitoring >nul 2>&1 && (echo   PASS  Grafana dashboard ConfigMap exists) || (echo   FAIL  Grafana dashboard ConfigMap missing & set /a FAILS+=1)

echo.
echo --- Endpoints (needs port-forward.bat) ---
call :http "App health        " http://localhost:8080/actuator/health
call :http "App metrics       " http://localhost:8080/actuator/prometheus
call :http "Dashboard API     " http://localhost:8080/api/dashboard
call :http "Prometheus        " http://localhost:9090/-/ready
call :http "Grafana           " http://localhost:3000/api/health
call :http "Alertmanager      " http://localhost:9093/-/ready
REM An empty result (no "value" field) means no UP target.
curl -s -g "http://localhost:9090/api/v1/query?query=sum(up%%7Bjob=%%22kubewatch-app%%22%%7D)%%3E0" 2>nul | findstr /c:"value" >nul &&(echo   PASS  Prometheus is scraping kubewatch-app) || (echo   FAIL  Prometheus has no UP kubewatch-app target yet & set /a FAILS+=1)

:summary
echo.
kubectl get pods -n kubewatch 2>nul
echo.
if %FAILS%==0 (echo   ALL CHECKS PASSED) else (echo   %FAILS% CHECK^(S^) FAILED)
endlocal & exit /b %FAILS%

:http
curl -s -o nul -m 5 -w "%%{http_code}" %2 2>nul | findstr "200" >nul && (echo   PASS  %~1 %2) || (echo   FAIL  %~1 %2 & set /a FAILS+=1)
exit /b 0
