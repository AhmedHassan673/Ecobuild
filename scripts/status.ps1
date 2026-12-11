# Shows the master's automatic setup progress (Windows PowerShell).
#   powershell -ExecutionPolicy Bypass -File scripts\status.ps1           last log lines
#   powershell -ExecutionPolicy Bypass -File scripts\status.ps1 -Follow   stream the log live
#   powershell -ExecutionPolicy Bypass -File scripts\status.ps1 -Retry    run the setup again
param([switch]$Follow, [switch]$Retry)
$ErrorActionPreference = 'Continue'   # native tools: we check $LASTEXITCODE ourselves

$Root  = Split-Path -Parent $PSScriptRoot
$State = Join-Path $Root 'terraform\terraform.tfstate'
$Key   = Join-Path $Root 'terraform\ecobuild-key.pem'
if (-not (Test-Path $State)) { Write-Host "Nothing deployed yet - run scripts\deploy.ps1"; exit 1 }

# Windows OpenSSH refuses keys that other users can read: lock the key down.
icacls $Key /inheritance:r /grant:r "$($env:USERNAME):(R)" | Out-Null

$Ip = (Get-Content $State -Raw | ConvertFrom-Json).outputs.master_public_ip.value
$SshArgs = @('-i', $Key, '-o', 'StrictHostKeyChecking=no', '-o', 'UserKnownHostsFile=NUL',
             '-o', 'LogLevel=ERROR', '-o', 'ConnectTimeout=10', "ubuntu@$Ip")
function Remote($cmd) { & ssh @SshArgs $cmd }

if ($Follow) { Remote 'sudo tail -n 40 -f /var/log/ecobuild-setup.log'; exit }
if ($Retry) {
    # (no double quotes inside remote commands: Windows PowerShell 5.1 mangles them)
    Remote 'cd ~/Ecobuild/ansible && git -C .. pull --ff-only && nohup ansible-playbook site.yml -e @secrets.yml > ~/ansible-retry.log 2>&1 &'
    Write-Host "Setup restarted on the master. Log: ~/ansible-retry.log on the master." 
    exit
}

Remote 'true' 2>$null
if ($LASTEXITCODE -ne 0) { Write-Host "Master ($Ip) is still booting - try again in a minute."; exit }

Remote 'test -f /var/lib/ecobuild-setup.done'
if ($LASTEXITCODE -eq 0) {
    Write-Host "Setup COMPLETE. Jenkins: http://${Ip}:8080/   App: http://$Ip/" -ForegroundColor Green
    exit
}
Remote 'cloud-init status 2>/dev/null | grep -q running'
if ($LASTEXITCODE -eq 0) {
    Write-Host "Setup IN PROGRESS. Last log lines:" -ForegroundColor Yellow
    Remote 'sudo tail -n 15 /var/log/ecobuild-setup.log 2>/dev/null || echo starting'
} else {
    Write-Host "Setup FAILED. Last log lines:" -ForegroundColor Red
    Remote 'sudo tail -n 30 /var/log/ecobuild-setup.log'
    Write-Host ""
    Write-Host "Fix the cause (or just retry): scripts\status.ps1 -Retry"
}
