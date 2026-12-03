# Pause the KubeWatch EC2 server (stops compute billing; the 30 GB disk is kept, ~USD 0.10/day).
# Usage: powershell -ExecutionPolicy Bypass -File scripts\aws\aws-stop.ps1
param([string]$Region = 'ap-south-1')
$id = aws --region $Region ec2 describe-instances --filters "Name=tag:Name,Values=kubewatch" "Name=instance-state-name,Values=pending,running" --query "Reservations[0].Instances[0].InstanceId" --output text
if (-not $id -or $id -eq 'None') { Write-Host 'No running kubewatch instance.'; exit 0 }
aws --region $Region ec2 stop-instances --instance-ids $id --output text | Out-Null
aws --region $Region ec2 wait instance-stopped --instance-ids $id
Write-Host "Stopped $id. Start again with scripts\aws\aws-start.ps1 (the public IP will change)."
