# Open private SSH tunnels to Grafana, Prometheus and Alertmanager on the EC2 server
# (they are NOT exposed to the internet). Keep this window open while you use them:
#   Grafana http://localhost:3000 (admin / kubewatch-admin) · Prometheus http://localhost:9090 · Alertmanager http://localhost:9093
# Usage: powershell -ExecutionPolicy Bypass -File scripts\aws\aws-tunnel.ps1
param([string]$Region = 'ap-south-1')
$KeyFile = Join-Path $HOME '.ssh\kubewatch-key.pem'
$ip = aws --region $Region ec2 describe-instances --filters "Name=tag:Name,Values=kubewatch" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].PublicIpAddress" --output text
if (-not $ip -or $ip -eq 'None') { Write-Host 'The kubewatch instance is not running.'; exit 1 }
# Stop local port-forwards that would block these ports
Get-CimInstance Win32_Process | Where-Object { $_.Name -eq 'kubectl.exe' -and $_.CommandLine -match 'port-forward' -and $_.CommandLine -match '3000|9090|9093' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }
$remote = 'kubectl port-forward svc/monitoring-grafana 3000:80 -n monitoring >/dev/null & ' +
          'kubectl port-forward svc/monitoring-kube-prometheus-prometheus 9090:9090 -n monitoring >/dev/null & ' +
          'kubectl port-forward svc/monitoring-kube-prometheus-alertmanager 9093:9093 -n monitoring >/dev/null & ' +
          'echo Tunnels ready - press Ctrl+C to close; wait'
Write-Host "Connecting to $ip ..."
ssh -i $KeyFile -o StrictHostKeyChecking=accept-new -L 3000:localhost:3000 -L 9090:localhost:9090 -L 9093:localhost:9093 "ubuntu@$ip" $remote
