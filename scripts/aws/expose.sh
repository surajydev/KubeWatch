#!/usr/bin/env bash
# ============================================================
# KubeWatch on EC2: make the dashboard public on port 8080 and keep it running.
# Run once with sudo after scripts/setup.sh. Creates three systemd services:
#   kubewatch-minikube   starts Minikube when the VM boots (after aws-start)
#   kubewatch-forward    exposes the app Service on 0.0.0.0:8080 (restarts automatically)
#   kubewatch-traffic    light background traffic so the graphs are always live
# ============================================================
set -euo pipefail

cat > /etc/systemd/system/kubewatch-minikube.service <<'EOF'
[Unit]
Description=Start Minikube for KubeWatch
After=docker.service network-online.target
Wants=network-online.target
[Service]
Type=oneshot
RemainAfterExit=yes
User=ubuntu
ExecStart=/usr/local/bin/minikube start
TimeoutStartSec=600
[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/kubewatch-forward.service <<'EOF'
[Unit]
Description=Expose the KubeWatch dashboard on port 8080
After=kubewatch-minikube.service
[Service]
User=ubuntu
ExecStart=/usr/local/bin/kubectl port-forward --address 0.0.0.0 svc/kubewatch-app 8080:8080 -n kubewatch
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/kubewatch-grafana.service <<'EOF'
[Unit]
Description=Expose Grafana on port 3000 (anonymous read-only viewing)
After=kubewatch-minikube.service
[Service]
User=ubuntu
ExecStart=/usr/local/bin/kubectl port-forward --address 0.0.0.0 svc/monitoring-grafana 3000:80 -n monitoring
Restart=always
RestartSec=3
[Install]
WantedBy=multi-user.target
EOF

cat > /etc/systemd/system/kubewatch-traffic.service <<'EOF'
[Unit]
Description=Background traffic for the KubeWatch graphs
After=kubewatch-forward.service
[Service]
User=ubuntu
ExecStart=/bin/bash -c 'while true; do curl -s -o /dev/null -X POST "http://localhost:8080/api/traffic?count=60&kind=ok&seconds=60"; sleep 60; done'
Restart=always
RestartSec=10
[Install]
WantedBy=multi-user.target
EOF

# Auto-stop: every boot schedules a shutdown after AUTOSTOP_MINUTES. EC2 treats a shutdown
# from inside the instance as STOP (the instance is launched with
# --instance-initiated-shutdown-behavior stop), so disk and data are kept.
# Cancel for the current session:  sudo shutdown -c     Change the delay: edit /etc/default/kubewatch-autostop
if [ ! -f /etc/default/kubewatch-autostop ]; then
  echo "AUTOSTOP_MINUTES=30" > /etc/default/kubewatch-autostop
fi
cat > /etc/systemd/system/kubewatch-autostop.service <<'EOF'
[Unit]
Description=Stop this EC2 instance automatically some minutes after boot (cost safety)
After=network-online.target
[Service]
Type=oneshot
RemainAfterExit=yes
EnvironmentFile=/etc/default/kubewatch-autostop
ExecStart=/bin/sh -c '/sbin/shutdown -h +${AUTOSTOP_MINUTES} "KubeWatch auto-stop: this server stops ${AUTOSTOP_MINUTES} min after boot (cancel: sudo shutdown -c)"'
[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable kubewatch-minikube kubewatch-forward kubewatch-grafana kubewatch-traffic kubewatch-autostop
systemctl restart kubewatch-forward kubewatch-grafana
sleep 5
systemctl restart kubewatch-traffic
PUBLIC_IP="$(curl -fsS http://checkip.amazonaws.com)"
echo "Public dashboard: http://$PUBLIC_IP:8080"
echo "Public Grafana:   http://$PUBLIC_IP:3000  (view without login)"
# Start the auto-stop timer now as well (it then runs again on every boot)
systemctl restart kubewatch-autostop
. /etc/default/kubewatch-autostop
echo "Auto-stop: this server stops itself ${AUTOSTOP_MINUTES} minutes after each start (cancel once: sudo shutdown -c)"
