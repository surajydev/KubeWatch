@echo off
setlocal EnableExtensions EnableDelayedExpansion
REM ============================================================
REM KubeWatch - live demo menu
REM Requires: setup.bat done, port-forward.bat running (app on :8080)
REM ============================================================
set "ROOT=%~dp0.."
set "NS=-n kubewatch"
set "APP=http://localhost:8080"

:menu
echo.
echo ============================================================
echo   KubeWatch demo scenarios
echo ============================================================
echo    1  Show cluster state        (pods, service, HPA, endpoints)
echo    2  Load-balanced traffic     (200 requests through the Service)
echo    3  Inject 5xx errors         (fires KubeWatchAppHighErrorRate)
echo    4  CPU load -^> autoscaling   (HPA scales 2 -^> up to 5 pods)
echo    5  Self-healing              (delete one pod, watch it come back)
echo    6  Liveness failure          (container restart, fires KubeWatchPodRestarted)
echo    7  Rolling update to 1.0.1   (zero-downtime rollout)
echo    8  Rollback                  (back to the previous revision)
echo    9  Total outage              (scale to 0, fires KubeWatchAppDown)
echo   10  Restore                   (scale back to 2)
echo   11  Application logs          (incl. alert notifications from Alertmanager)
echo    0  Exit
echo.
set "choice="
set /p "choice=Select: "
if "%choice%"=="1"  goto :state
if "%choice%"=="2"  goto :traffic
if "%choice%"=="3"  goto :errors
if "%choice%"=="4"  goto :load
if "%choice%"=="5"  goto :selfheal
if "%choice%"=="6"  goto :liveness
if "%choice%"=="7"  goto :rolling
if "%choice%"=="8"  goto :rollback
if "%choice%"=="9"  goto :outage
if "%choice%"=="10" goto :restore
if "%choice%"=="11" goto :logs
if "%choice%"=="0"  goto :eof
goto :menu

:state
kubectl get deploy,pods,svc,hpa %NS% -o wide
echo.
echo Service endpoints (pod IPs currently receiving traffic):
kubectl get endpointslices %NS% -l kubernetes.io/service-name=kubewatch-app
goto :menu

:traffic
echo Sending 200 requests from inside the cluster through the kubewatch-app Service...
curl -s -X POST "%APP%/api/traffic?count=200&kind=ok"
echo.
echo ^> "servedByPod" shows kube-proxy spreading requests over the replicas.
curl -s -o nul -X POST "%APP%/api/traffic?count=300&kind=ok&seconds=150"
echo ^> Plus 300 requests spread over 2.5 min in the background so the graphs show a steady rate.
goto :menu

:errors
echo Injecting 90 HTTP 500 responses spread over 90 seconds...
curl -s -X POST "%APP%/api/traffic?count=90&kind=error&seconds=90"
echo.
echo ^> Error rate climbs above 10%%. Alert goes PENDING within ~30s and FIRING ~2 min later:
echo   http://localhost:9090/alerts   and   http://localhost:9093
echo   (Spread, not a burst: Prometheus rate^(^) only sees a counter that keeps rising across scrapes.)
goto :menu

:load
echo Burning CPU on one pod for 4 minutes...
curl -s -X POST "%APP%/api/load?seconds=240&threads=2"
echo.
echo ^> Watching the HPA (Ctrl+C to return). Expect TARGETS above 70%% within ~1 min and
echo   REPLICAS 2 -^> 3 after ~2 min (metrics-server delay + 60s scale-up stabilisation)...
kubectl get hpa %NS% -w
goto :menu

:selfheal
set "VICTIM="
for /f "delims=" %%p in ('kubectl get pods %NS% -l app=kubewatch-app -o name') do if not defined VICTIM set "VICTIM=%%p"
if not defined VICTIM (echo No pods found. & goto :menu)
echo Deleting !VICTIM! - the ReplicaSet immediately creates a replacement.
kubectl delete !VICTIM! %NS% --wait=false
echo ^> Watching pods (Ctrl+C to return)...
kubectl get pods %NS% -l app=kubewatch-app -w
goto :menu

:liveness
echo Breaking the liveness probe of the pod behind port-forward...
curl -s -X POST "%APP%/api/chaos/liveness"
echo.
echo ^> In ~30s the RESTARTS column increases (same pod name, new container).
echo   The port-forward window reconnects by itself.
kubectl get pods %NS% -l app=kubewatch-app -w
goto :menu

:rolling
echo Building kubewatch-app:1.0.1 inside Minikube...
@FOR /f "tokens=*" %%i IN ('minikube docker-env --shell cmd') DO @%%i
docker build -q --build-arg APP_VERSION=1.0.1 -t kubewatch-app:1.0.1 "%ROOT%\app" || goto :menu
kubectl set image deployment/kubewatch-app kubewatch-app=kubewatch-app:1.0.1 %NS%
kubectl annotate deployment/kubewatch-app %NS% kubernetes.io/change-cause="Rolling update to kubewatch-app:1.0.1" --overwrite >nul
echo ^> maxSurge=1, maxUnavailable=0: a new pod must be READY before an old one is removed.
kubectl rollout status deployment/kubewatch-app %NS%
kubectl rollout history deployment/kubewatch-app %NS%
echo ^> Refresh http://localhost:8080 - the version badge now shows v1.0.1.
goto :menu

:rollback
kubectl rollout undo deployment/kubewatch-app %NS%
kubectl rollout status deployment/kubewatch-app %NS%
kubectl rollout history deployment/kubewatch-app %NS%
goto :menu

:outage
echo Scaling to 0 replicas (the HPA does not act on a deployment scaled to 0)...
kubectl scale deployment/kubewatch-app --replicas=0 %NS%
echo ^> KubeWatchAppDown fires after ~1 minute:  http://localhost:9090/alerts
echo   The dashboard on :8080 is down too - that is the outage. Use option 10 to restore.
goto :menu

:restore
kubectl scale deployment/kubewatch-app --replicas=2 %NS%
kubectl rollout status deployment/kubewatch-app %NS% --timeout=180s
goto :menu

:logs
kubectl logs -l app=kubewatch-app %NS% --tail=30 --prefix
goto :menu
