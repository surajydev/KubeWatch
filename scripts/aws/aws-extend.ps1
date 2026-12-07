# Postpone the automatic stop of the KubeWatch EC2 server (default: 30 more minutes from now).
# Usage: powershell -ExecutionPolicy Bypass -File scripts\aws\aws-extend.ps1 [-Minutes 60]
# Without the laptop: AWS Console > EC2 > kubewatch > Connect > EC2 Instance Connect, then run
#   sudo shutdown -c ; sudo shutdown -h +30
param([int]$Minutes = 30, [string]$Region = 'ap-south-1')
$KeyFile = Join-Path $HOME '.ssh\kubewatch-key.pem'
$ip = aws --region $Region ec2 describe-instances --filters "Name=tag:Name,Values=kubewatch" "Name=instance-state-name,Values=running" --query "Reservations[0].Instances[0].PublicIpAddress" --output text
if (-not $ip -or $ip -eq 'None') { Write-Host 'The kubewatch instance is not running.'; exit 1 }
ssh -i $KeyFile -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 "ubuntu@$ip" "sudo shutdown -c 2>/dev/null; sudo shutdown -h +$Minutes 'KubeWatch auto-stop postponed by aws-extend'"
if ($LASTEXITCODE -eq 0) { Write-Host "Auto-stop moved to about $((Get-Date).AddMinutes($Minutes).ToString('HH:mm')) ($Minutes minutes from now)." }
else { Write-Host 'Could not reach the server over SSH (network changed?). Use EC2 Instance Connect in the AWS Console instead.' }
