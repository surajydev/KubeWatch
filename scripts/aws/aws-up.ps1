# ============================================================
# KubeWatch on AWS EC2 - create (or reuse) the server and deploy the project.
# Usage:  powershell -ExecutionPolicy Bypass -File scripts\aws\aws-up.ps1
# Requires: AWS CLI v2 logged in (aws configure), OpenSSH client (built into Windows), tar.
# Creates in the current AWS account/region:
#   key pair "kubewatch-key" (private key saved to %USERPROFILE%\.ssh\kubewatch-key.pem)
#   security group "kubewatch-sg" (SSH only from your IP, dashboard port 8080 public)
#   EC2 instance "kubewatch" (m7i-flex.large, Ubuntu 24.04, 30 GB gp3)
# Cost: ~USD 0.10/hour while running (free-tier credits on new accounts). Stop with aws-stop.ps1.
# ============================================================
param(
  [string]$Region = 'ap-south-1',
  [string]$InstanceType = 'm7i-flex.large'
)
# 'Continue': in Windows PowerShell 5 a redirected native stderr line would otherwise abort the script.
# Failures are detected through exit codes instead (see the Invoke-AwsCli function).
$ErrorActionPreference = 'Continue'
$Root    = (Resolve-Path "$PSScriptRoot\..\..").Path
$Name    = 'kubewatch'
$KeyName = 'kubewatch-key'
$KeyFile = Join-Path $HOME '.ssh\kubewatch-key.pem'
$SgName  = 'kubewatch-sg'
function Invoke-AwsCli { & aws.exe --region $Region --output text @args; if ($LASTEXITCODE -ne 0) { throw "aws $($args -join ' ') failed" } }
function Step($m) { Write-Host "`n== $m" -ForegroundColor Cyan }

Step "Account check"
$acct = Invoke-AwsCli sts get-caller-identity --query Account
Write-Host "AWS account $acct, region $Region"

Step "SSH key pair"
New-Item -ItemType Directory -Force (Split-Path $KeyFile) | Out-Null
$haveKey = & aws --region $Region ec2 describe-key-pairs --key-names $KeyName --output text 2>$null
if (-not $haveKey -or -not (Test-Path $KeyFile)) {
  if ($haveKey) { Invoke-AwsCli ec2 delete-key-pair --key-name $KeyName | Out-Null }
  $pem = Invoke-AwsCli ec2 create-key-pair --key-name $KeyName --key-type ed25519 --query KeyMaterial
  [IO.File]::WriteAllText($KeyFile, (($pem -join "`n").Trim() + "`n"))
  icacls $KeyFile /inheritance:r /grant:r "$($env:USERNAME):R" | Out-Null   # ssh refuses keys others can read
  Write-Host "Created key pair; private key saved to $KeyFile"
} else { Write-Host "Using existing key $KeyFile" }

Step "Security group"
$vpc = Invoke-AwsCli ec2 describe-vpcs --filters "Name=isDefault,Values=true" --query "Vpcs[0].VpcId"
$sg = Invoke-AwsCli ec2 describe-security-groups --filters "Name=group-name,Values=$SgName" "Name=vpc-id,Values=$vpc" --query "SecurityGroups[0].GroupId"
if ($sg -eq 'None' -or -not $sg) {
  $sg = Invoke-AwsCli ec2 create-security-group --group-name $SgName --description "KubeWatch demo: SSH from owner, dashboard 8080 public" --vpc-id $vpc --query GroupId
  Invoke-AwsCli ec2 authorize-security-group-ingress --group-id $sg --protocol tcp --port 8080 --cidr 0.0.0.0/0 | Out-Null
  Write-Host "Created $sg (8080 open to the internet)"
}
$myIp = (Invoke-RestMethod https://checkip.amazonaws.com).Trim()
& aws --region $Region ec2 authorize-security-group-ingress --group-id $sg --protocol tcp --port 22 --cidr (($myIp -replace '\.\d+$', '.0') + '/24') 2>$null | Out-Null
Write-Host "SSH allowed from $($myIp -replace '\.\d+$', '.0')/24 (mobile networks NAT each connection through a different IP in this range)"
# Grafana: public, anonymous read-only (see monitoring/values-aws.yaml)
& aws --region $Region ec2 authorize-security-group-ingress --group-id $sg --protocol tcp --port 3000 --cidr 0.0.0.0/0 2>$null | Out-Null
# EC2 Instance Connect: lets you open a terminal from the AWS Console in any browser (no key file).
# Only AWS's Instance Connect service IP range for this region may reach port 22 this way.
$eic = ((Invoke-RestMethod https://ip-ranges.amazonaws.com/ip-ranges.json).prefixes |
  Where-Object { $_.service -eq 'EC2_INSTANCE_CONNECT' -and $_.region -eq $Region }).ip_prefix
foreach ($cidr in $eic) { & aws --region $Region ec2 authorize-security-group-ingress --group-id $sg --protocol tcp --port 22 --cidr $cidr 2>$null | Out-Null }
Write-Host "Grafana port 3000 public (read-only); EC2 Instance Connect allowed from $($eic -join ', ')"

# Random Grafana admin password for the public server (the demo one is in the public repo)
$GrafanaPwFile = Join-Path $HOME '.ssh\kubewatch-grafana-admin.txt'
if (-not (Test-Path $GrafanaPwFile)) {
  $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
  -join (1..20 | ForEach-Object { $chars | Get-Random }) | Set-Content $GrafanaPwFile -NoNewline
}
$GrafanaPw = (Get-Content $GrafanaPwFile -Raw).Trim()

Step "EC2 instance"
$inst = Invoke-AwsCli ec2 describe-instances --filters "Name=tag:Name,Values=$Name" "Name=instance-state-name,Values=pending,running,stopping,stopped" --query "Reservations[0].Instances[0].InstanceId"
if ($inst -eq 'None' -or -not $inst) {
  # Newest official Ubuntu 24.04 image (owner 099720109477 = Canonical). Uses EC2 permissions only.
  $ami = Invoke-AwsCli ec2 describe-images --owners 099720109477 `
    --filters "Name=name,Values=ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*" "Name=state,Values=available" `
    --query "sort_by(Images,&CreationDate)[-1].ImageId"
  if (-not $ami -or $ami -eq 'None') { throw 'Could not find an Ubuntu 24.04 AMI in this region' }
  $bdm = Join-Path $env:TEMP 'kw-bdm.json'
  '[{"DeviceName":"/dev/sda1","Ebs":{"VolumeSize":30,"VolumeType":"gp3","DeleteOnTermination":true}}]' | Set-Content $bdm -Encoding ascii
  $inst = Invoke-AwsCli ec2 run-instances --image-id $ami --instance-type $InstanceType --key-name $KeyName `
    --security-group-ids $sg --block-device-mappings "file://$bdm" `
    --instance-initiated-shutdown-behavior stop `
    --user-data "file://$PSScriptRoot\cloud-init.yaml" `
    --tag-specifications "ResourceType=instance,Tags=[{Key=Name,Value=$Name},{Key=Project,Value=KubeWatch}]" `
    --query "Instances[0].InstanceId"
  Write-Host "Launched $inst ($InstanceType, Ubuntu 24.04, AMI $ami)"
} else {
  Write-Host "Reusing $inst"
  Invoke-AwsCli ec2 start-instances --instance-ids $inst | Out-Null
}
Invoke-AwsCli ec2 wait instance-running --instance-ids $inst
$ip = Invoke-AwsCli ec2 describe-instances --instance-ids $inst --query "Reservations[0].Instances[0].PublicIpAddress"
Write-Host "Public IP: $ip"

Step "Waiting for SSH and the tool installation (cloud-init, ~3 min on first boot)"
$ssh = @('-i', $KeyFile, '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=10', '-o', 'ServerAliveInterval=30', "ubuntu@$ip")
for ($i = 0; $i -lt 40; $i++) { & ssh @ssh 'test -f /var/lib/kubewatch-tools-ready' 2>$null; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 15 }
if ($LASTEXITCODE -ne 0) { throw "Server not ready (cloud-init still running or failed). Check: ssh -i $KeyFile ubuntu@$ip 'cloud-init status --long'" }
Write-Host "Docker, Minikube, kubectl and Helm installed."

Step "Copying the project to the server"
$tarball = Join-Path $env:TEMP 'kubewatch-src.tgz'
$list = Join-Path $env:TEMP 'kubewatch-files.txt'
Push-Location $Root
git ls-files -co --exclude-standard | Where-Object { $_ -notmatch '^docs/screenshots/' -and (Test-Path $_) } | Set-Content $list -Encoding ascii
tar -czf $tarball -T $list
Pop-Location
# Retry: mobile/hotspot connections occasionally drop a single SSH connection.
for ($try = 1; $try -le 3; $try++) {
  & scp -i $KeyFile -o StrictHostKeyChecking=accept-new -o ConnectTimeout=15 $tarball "ubuntu@${ip}:/tmp/kubewatch-src.tgz"
  if ($LASTEXITCODE -eq 0) { break }
  Write-Host "Copy attempt $try failed, retrying..."; Start-Sleep 5
}
if ($LASTEXITCODE -ne 0) { throw 'scp failed' }
& ssh @ssh 'rm -rf ~/KubeWatch && mkdir -p ~/KubeWatch && tar -xzf /tmp/kubewatch-src.tgz -C ~/KubeWatch'

Step "Installing KubeWatch on the server (~10 min: Minikube, image build, Helm monitoring stack)"
& ssh @ssh "cd ~/KubeWatch && MK_CPUS=2 MK_MEMORY=6144 EXTRA_VALUES=monitoring/values-aws.yaml GRAFANA_ADMIN_PASSWORD='$GrafanaPw' bash scripts/setup.sh"
if ($LASTEXITCODE -ne 0) { throw 'setup.sh failed on the server' }

Step "Publishing the dashboard on port 8080"
& ssh @ssh 'sudo bash ~/KubeWatch/scripts/aws/expose.sh'
Start-Sleep 5
try { $null = Invoke-WebRequest "http://${ip}:8080/actuator/health" -UseBasicParsing -TimeoutSec 15; $ok = 'reachable' } catch { $ok = 'NOT reachable yet (retry in a minute)' }

Write-Host "`n============================================================" -ForegroundColor Green
Write-Host " KubeWatch is live:  http://${ip}:8080   ($ok)" -ForegroundColor Green
Write-Host " Grafana (public):   http://${ip}:3000   view without login; admin password in $GrafanaPwFile" -ForegroundColor Green
Write-Host " Terminal in browser: AWS Console > EC2 > kubewatch > Connect > EC2 Instance Connect (user: ubuntu)" -ForegroundColor Green
Write-Host " Prometheus/Alertmanager (private): powershell -File scripts\aws\aws-tunnel.ps1" -ForegroundColor Green
Write-Host " Pause billing:      powershell -File scripts\aws\aws-stop.ps1" -ForegroundColor Green
Write-Host " Delete everything:  powershell -File scripts\aws\aws-destroy.ps1" -ForegroundColor Green
Write-Host "============================================================" -ForegroundColor Green
