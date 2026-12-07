# Start the stopped KubeWatch EC2 server again. Minikube, the dashboard port and background
# traffic start automatically (systemd services); allow ~3-4 minutes before the page loads.
# Usage: powershell -ExecutionPolicy Bypass -File scripts\aws\aws-start.ps1
param([string]$Region = 'ap-south-1')
$id = aws --region $Region ec2 describe-instances --filters "Name=tag:Name,Values=kubewatch" "Name=instance-state-name,Values=stopped,stopping,running" --query "Reservations[0].Instances[0].InstanceId" --output text
if (-not $id -or $id -eq 'None') { Write-Host 'No kubewatch instance found - create it with aws-up.ps1.'; exit 1 }
aws --region $Region ec2 start-instances --instance-ids $id --output text | Out-Null
aws --region $Region ec2 wait instance-running --instance-ids $id
$ip = aws --region $Region ec2 describe-instances --instance-ids $id --query "Reservations[0].Instances[0].PublicIpAddress" --output text
# Your home IP may have changed too: allow SSH from the current one.
$sg = aws --region $Region ec2 describe-security-groups --filters "Name=group-name,Values=kubewatch-sg" --query "SecurityGroups[0].GroupId" --output text
$myIp = (Invoke-RestMethod https://checkip.amazonaws.com).Trim()
aws --region $Region ec2 authorize-security-group-ingress --group-id $sg --protocol tcp --port 22 --cidr (($myIp -replace '\.\d+$', '.0') + '/24') 2>$null | Out-Null
$stopAt = (Get-Date).AddMinutes(30).ToString('HH:mm')
Write-Host "Running. In ~3-4 minutes open:"
Write-Host "  Dashboard: http://${ip}:8080"
Write-Host "  Grafana:   http://${ip}:3000"
Write-Host "AUTO-STOP: the server stops itself about 30 minutes after boot (around $stopAt)." -ForegroundColor Yellow
Write-Host "Need more time? powershell -ExecutionPolicy Bypass -File scripts\aws\aws-extend.ps1" -ForegroundColor Yellow
