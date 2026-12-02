@echo off
REM ============================================================
REM KubeWatch - remove everything this project installed
REM (Leaves Minikube and other namespaces untouched.)
REM ============================================================
set "ROOT=%~dp0.."
echo.
echo [1/4] Removing monitoring config...
kubectl delete -f "%ROOT%\monitoring\prometheus-rules.yaml" --ignore-not-found
kubectl delete -f "%ROOT%\monitoring\servicemonitor.yaml" --ignore-not-found
kubectl delete configmap kubewatch-grafana-dashboard -n monitoring --ignore-not-found

echo [2/4] Uninstalling Helm releases...
helm uninstall monitoring -n monitoring 2>nul
helm uninstall kubewatch-app -n kubewatch 2>nul

echo [3/4] Deleting namespaces (kubewatch, monitoring)...
kubectl delete namespace kubewatch --ignore-not-found
kubectl delete namespace monitoring --ignore-not-found

echo [4/4] Done. Minikube is still running.
echo   Stop it:    minikube stop
echo   Delete it:  minikube delete
