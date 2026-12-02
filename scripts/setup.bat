@echo off
setlocal EnableExtensions
REM ============================================================
REM KubeWatch - complete setup for Windows 11 (Docker Desktop + Minikube)
REM Safe to re-run: every step is idempotent.
REM ============================================================
set "ROOT=%~dp0.."
set "CHART_VERSION=93.11.0"
set "CHART_TGZ=%ROOT%\kube-prometheus-stack-%CHART_VERSION%.tgz"

echo.
echo ============================================================
echo   KubeWatch - Setup
echo ============================================================

REM --- Step 0: Prerequisites -----------------------------------
echo.
echo [0/8] Checking prerequisites...
for %%T in (docker minikube kubectl helm) do (
    where %%T >nul 2>&1 || (echo   MISSING: %%T is not installed or not on PATH & goto :fail)
)
docker info >nul 2>&1 || (echo   Docker Desktop is not running. Start it and re-run this script. & goto :fail)
echo   OK: docker, minikube, kubectl, helm

REM --- Step 1: Minikube ----------------------------------------
echo.
echo [1/8] Starting Minikube...
minikube status >nul 2>&1
if errorlevel 1 (
    minikube start --driver=docker --cpus=4 --memory=6144
    if errorlevel 1 goto :fail
) else (
    echo   Minikube is already running.
)
kubectl config use-context minikube >nul

REM --- Step 2: metrics-server (needed by the HPA) --------------
echo.
echo [2/8] Enabling metrics-server addon...
minikube addons enable metrics-server
if errorlevel 1 goto :fail

REM --- Step 3: Images ---------------------------------------
echo.
echo [3/8] Pre-loading monitoring images into Minikube (first run downloads ~1 GB)...
call "%~dp0preload-images.bat"
if errorlevel 1 goto :fail
echo.
echo   Building kubewatch-app:1.0.0 inside Minikube...
@FOR /f "tokens=*" %%i IN ('minikube docker-env --shell cmd') DO @%%i
docker build --build-arg APP_VERSION=1.0.0 -t kubewatch-app:1.0.0 "%ROOT%\app"
if errorlevel 1 goto :fail

REM --- Step 4: Deploy the application -------------------------
echo.
echo [4/8] Deploying the application...
kubectl apply -f "%ROOT%\k8s\namespace.yaml" || goto :fail
kubectl apply -f "%ROOT%\k8s\configmap.yaml" -f "%ROOT%\k8s\deployment.yaml" -f "%ROOT%\k8s\service.yaml" -f "%ROOT%\k8s\hpa.yaml" || goto :fail
REM The tag stays 1.0.0 across rebuilds, so restart the pods to pick up a freshly built image.
kubectl rollout restart deployment/kubewatch-app -n kubewatch >nul

REM --- Step 5: Monitoring stack -------------------------------
echo.
echo [5/8] Installing kube-prometheus-stack %CHART_VERSION% (3-6 minutes)...
REM A crashed or interrupted install leaves the release "failed" or stuck "pending-*"; remove it first.
helm status monitoring -n monitoring 2>nul | findstr /c:"STATUS: failed" /c:"STATUS: pending" >nul
if not errorlevel 1 (
    echo   Previous install did not finish - removing it first.
    helm uninstall monitoring -n monitoring --wait
)
set "VERSION_FLAG="
if exist "%CHART_TGZ%" (
    set "CHART_SRC=%CHART_TGZ%"
    echo   Using local chart archive.
) else (
    helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >nul 2>&1
    helm repo update prometheus-community || goto :fail
    set "CHART_SRC=prometheus-community/kube-prometheus-stack"
    set "VERSION_FLAG=--version %CHART_VERSION%"
)
helm upgrade --install monitoring "%CHART_SRC%" %VERSION_FLAG% ^
    --namespace monitoring --create-namespace ^
    -f "%ROOT%\monitoring\values.yaml" ^
    --wait --timeout 15m
if errorlevel 1 goto :fail

REM --- Step 6: Scrape config, alert rules, Grafana dashboard --
echo.
echo [6/8] Applying ServiceMonitor, alert rules and Grafana dashboard...
kubectl apply -f "%ROOT%\monitoring\servicemonitor.yaml" || goto :fail
kubectl apply -f "%ROOT%\monitoring\prometheus-rules.yaml" || goto :fail
REM Generate the dashboard ConfigMap straight from the JSON file (single source of truth).
REM Grafana's sidecar picks up any ConfigMap labelled grafana_dashboard=1.
kubectl create configmap kubewatch-grafana-dashboard -n monitoring ^
    --from-file=kubewatch-dashboard.json="%ROOT%\monitoring\grafana-dashboards\kubewatch-dashboard.json" ^
    --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -
if errorlevel 1 goto :fail

REM --- Step 7: Wait for the app -------------------------------
echo.
echo [7/8] Waiting for the application rollout...
kubectl rollout status deployment/kubewatch-app -n kubewatch --timeout=180s || goto :fail

REM --- Step 8: Summary ----------------------------------------
echo.
echo [8/8] Current state:
kubectl get pods,svc,hpa -n kubewatch
echo.
echo ============================================================
echo   Setup complete
echo ============================================================
echo   Next:  scripts\port-forward.bat   (opens the 4 UIs)
echo          http://localhost:8080      KubeWatch dashboard
echo          http://localhost:3000      Grafana  (admin / kubewatch-admin)
echo          http://localhost:9090      Prometheus
echo          http://localhost:9093      Alertmanager
echo   Demo:  scripts\demo.bat
echo.
endlocal
exit /b 0

:fail
echo.
echo ************************************************************
echo   SETUP FAILED at the step above. Fix the error and re-run.
echo   Tips: is Docker Desktop running?  Try: minikube delete
echo ************************************************************
endlocal
exit /b 1
