# Deletes BOTH EC2 instances and everything else Terraform created (stops billing).
#   powershell -ExecutionPolicy Bypass -File scripts\destroy.ps1
$ErrorActionPreference = 'Continue'   # native tools: we check $LASTEXITCODE ourselves
$Root  = Split-Path -Parent $PSScriptRoot
$TfDir = Join-Path $Root 'terraform'

$Region = (aws configure get region) 2>$null
if (-not $Region) { $Region = 'ap-south-1' }

terraform "-chdir=$TfDir" init -input=false | Out-Null
terraform "-chdir=$TfDir" destroy -input=false -auto-approve "-var=aws_region=$Region"
if ($LASTEXITCODE -ne 0) { throw "terraform destroy failed" }

Remove-Item (Join-Path $HOME 'ecobuild-credentials.txt') -ErrorAction SilentlyContinue
Write-Host "Everything removed." -ForegroundColor Green
