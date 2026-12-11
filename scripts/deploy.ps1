# =============================================================================
# EcoBuild — the ONE command that builds everything, from Windows PowerShell.
#
#   powershell -ExecutionPolicy Bypass -File scripts\deploy.ps1
#
# Installs Terraform + AWS CLI if missing (winget), asks for AWS keys once,
# then Terraform creates both EC2s. The master configures itself and the tools
# server with Ansible on first boot, and Jenkins runs the pipeline on its own.
# =============================================================================
$ErrorActionPreference = 'Continue'   # native tools: we check $LASTEXITCODE ourselves
$Root  = Split-Path -Parent $PSScriptRoot
$TfDir = Join-Path $Root 'terraform'

function Update-Path {
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' +
                [Environment]::GetEnvironmentVariable('Path', 'User')
}

function Install-IfMissing($Command, $WingetId) {
    if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
        Write-Host "==> Installing $WingetId" -ForegroundColor Cyan
        winget install --id $WingetId -e --silent --accept-source-agreements --accept-package-agreements | Out-Null
        Update-Path
        if (-not (Get-Command $Command -ErrorAction SilentlyContinue)) {
            throw "$Command installed but not found on PATH. Close PowerShell, open a new one, and run this script again."
        }
    }
}

# ------------------------------------------------------------- tools --------
Install-IfMissing 'terraform' 'Hashicorp.Terraform'
Install-IfMissing 'aws'       'Amazon.AWSCLI'
terraform version | Select-Object -First 1

# ----------------------------------------------------- AWS credentials ------
aws sts get-caller-identity --output text *> $null
if ($LASTEXITCODE -ne 0) {
    Write-Host ""
    Write-Host "AWS credentials needed (one time). Create an access key in the AWS console:" -ForegroundColor Yellow
    Write-Host "  IAM -> Users -> your user -> Security credentials -> Create access key (CLI)"
    Write-Host "Default region: e.g. ap-south-1 (Mumbai) or eu-north-1 (Stockholm). Output format: json"
    aws configure
    aws sts get-caller-identity --output text *> $null
    if ($LASTEXITCODE -ne 0) { throw "AWS credentials still not working. Check the access key and try again." }
}
$Region = (aws configure get region) 2>$null
if (-not $Region) { $Region = 'ap-south-1' }
$Arn = aws sts get-caller-identity --query Arn --output text
Write-Host "==> Deploying to $Region as $Arn" -ForegroundColor Cyan

# --------------------------------------------------------------- apply ------
terraform "-chdir=$TfDir" init -input=false -upgrade | Out-Null
if ($LASTEXITCODE -ne 0) { throw "terraform init failed" }
terraform "-chdir=$TfDir" apply -input=false -auto-approve "-var=aws_region=$Region"
if ($LASTEXITCODE -ne 0) { throw "terraform apply failed" }

# ------------------------------------------------------------- summary ------
$CredFile = Join-Path $HOME 'ecobuild-credentials.txt'
$out   = (terraform "-chdir=$TfDir" output -json | Out-String) | ConvertFrom-Json
$creds = $out.credentials.value
$lines = @(
    "EcoBuild - $(Get-Date)",
    "App        : $($out.app_url.value)",
    "Jenkins    : $($out.jenkins_url.value)     user admin  password $($creds.jenkins.password)",
    "SonarQube  : $($out.sonarqube_url.value)   user admin  password $($creds.sonarqube.password)",
    "Grafana    : $($out.grafana_url.value)     user admin  password $($creds.grafana.password)",
    "Prometheus : $($out.prometheus_url.value)"
)
$lines | Set-Content -Path $CredFile -Encoding UTF8
$lines | ForEach-Object { Write-Host $_ }

Write-Host ""
Write-Host "Infrastructure created. The servers are configuring themselves (about 25 minutes)." -ForegroundColor Green
Write-Host "Nothing else to do - Jenkins builds and deploys the app automatically when setup finishes."
Write-Host ""
Write-Host "  Watch progress : powershell -ExecutionPolicy Bypass -File scripts\status.ps1"
Write-Host "  Credentials    : $CredFile"
Write-Host "  Tear down      : powershell -ExecutionPolicy Bypass -File scripts\destroy.ps1"
