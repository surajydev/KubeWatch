#!/usr/bin/env bash
# ============================================================
# KubeWatch - complete setup for Linux / macOS (same steps as setup.bat)
# Safe to re-run. Optional environment variables:
#   MK_CPUS=4  MK_MEMORY=6144   Minikube size
#   EXTRA_VALUES=monitoring/values-aws.yaml   extra Helm values (e.g. on a small cloud VM)
# ============================================================
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
CHART_VERSION=93.11.0
MK_CPUS="${MK_CPUS:-4}"
MK_MEMORY="${MK_MEMORY:-6144}"

fail() { echo; echo "SETUP FAILED: $*"; exit 1; }

echo "[0/7] Checking prerequisites..."
for t in docker minikube kubectl helm; do command -v "$t" >/dev/null || fail "$t is not installed"; done
docker info >/dev/null 2>&1 || fail "Docker is not running (or your user is not in the docker group)"

echo "[1/7] Starting Minikube..."
if ! minikube status >/dev/null 2>&1; then
  minikube start --driver=docker --cpus="$MK_CPUS" --memory="$MK_MEMORY"
fi
kubectl config use-context minikube >/dev/null
minikube addons enable metrics-server

echo "[2/7] Building kubewatch-app:1.0.0 inside Minikube..."
eval "$(minikube docker-env)"
docker build --build-arg APP_VERSION=1.0.0 -t kubewatch-app:1.0.0 "$ROOT/app"
eval "$(minikube docker-env -u)"

echo "[3/7] Deploying the application..."
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml -f k8s/deployment.yaml -f k8s/service.yaml -f k8s/hpa.yaml
kubectl rollout restart deployment/kubewatch-app -n kubewatch >/dev/null

echo "[4/7] Installing kube-prometheus-stack $CHART_VERSION (3-6 minutes)..."
if helm status monitoring -n monitoring 2>/dev/null | grep -Eq 'STATUS: (failed|pending)'; then
  echo "  Previous install did not finish - removing it first."
  helm uninstall monitoring -n monitoring --wait
fi
if [ -f "$ROOT/kube-prometheus-stack-$CHART_VERSION.tgz" ]; then
  CHART_SRC="$ROOT/kube-prometheus-stack-$CHART_VERSION.tgz"; VERSION_FLAG=()
else
  helm repo add prometheus-community https://prometheus-community.github.io/helm-charts >/dev/null 2>&1 || true
  helm repo update prometheus-community
  CHART_SRC=prometheus-community/kube-prometheus-stack; VERSION_FLAG=(--version "$CHART_VERSION")
fi
VALUES=(-f monitoring/values.yaml)
[ -n "${EXTRA_VALUES:-}" ] && VALUES+=(-f "$EXTRA_VALUES")
# Optional: override the demo Grafana admin password (used by the public AWS deployment)
[ -n "${GRAFANA_ADMIN_PASSWORD:-}" ] && VALUES+=(--set "grafana.adminPassword=$GRAFANA_ADMIN_PASSWORD")
helm upgrade --install monitoring "$CHART_SRC" "${VERSION_FLAG[@]}" \
  --namespace monitoring --create-namespace "${VALUES[@]}" --wait --timeout 15m

echo "[5/7] Applying ServiceMonitor, alert rules and Grafana dashboard..."
kubectl apply -f monitoring/servicemonitor.yaml
kubectl apply -f monitoring/prometheus-rules.yaml
kubectl create configmap kubewatch-grafana-dashboard -n monitoring \
  --from-file=kubewatch-dashboard.json=monitoring/grafana-dashboards/kubewatch-dashboard.json \
  --dry-run=client -o yaml | kubectl label --local -f - grafana_dashboard=1 -o yaml | kubectl apply -f -

echo "[6/7] Waiting for the application rollout..."
kubectl rollout status deployment/kubewatch-app -n kubewatch --timeout=300s

echo "[7/7] Current state:"
kubectl get pods,svc,hpa -n kubewatch
echo
echo "Setup complete. Access with port-forwards, e.g.:"
echo "  kubectl port-forward svc/kubewatch-app 8080:8080 -n kubewatch                     -> http://localhost:8080"
echo "  kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring                 -> http://localhost:3000"
echo "  kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 -n monitoring"
