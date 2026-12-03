# Permanently delete everything aws-up.ps1 created (instance + its disk, security group, key pair).
# After this, nothing for KubeWatch is billed. Usage:
#   powershell -ExecutionPolicy Bypass -File scripts\aws\aws-destroy.ps1
param([string]$Region = 'ap-south-1')
$ans = Read-Host 'This deletes the kubewatch EC2 server and its data. Type DELETE to continue'
if ($ans -ne 'DELETE') { Write-Host 'Cancelled.'; exit 0 }
$ids = aws --region $Region ec2 describe-instances --filters "Name=tag:Name,Values=kubewatch" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[].Instances[].InstanceId" --output text
if ($ids -and $ids -ne 'None') {
  $idList = $ids -split '\s+'
  aws --region $Region ec2 terminate-instances --instance-ids @idList --output text | Out-Null
  aws --region $Region ec2 wait instance-terminated --instance-ids @idList
  Write-Host "Terminated $ids (disk deleted with it)"
}
$sg = aws --region $Region ec2 describe-security-groups --filters "Name=group-name,Values=kubewatch-sg" --query "SecurityGroups[0].GroupId" --output text
if ($sg -and $sg -ne 'None') { aws --region $Region ec2 delete-security-group --group-id $sg; Write-Host "Deleted security group $sg" }
aws --region $Region ec2 delete-key-pair --key-name kubewatch-key | Out-Null
$key = Join-Path $HOME '.ssh\kubewatch-key.pem'
if (Test-Path $key) { Remove-Item $key -Force }
Write-Host 'Deleted key pair. Nothing for KubeWatch remains in this region.'
