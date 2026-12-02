# =============================================================================
#  NodeKing - one-click SSH deploy (Windows)
#
#  Usage:
#     .\tools\oneclick.ps1 203.0.113.10
#     .\tools\oneclick.ps1 203.0.113.10 --all
#     .\tools\oneclick.ps1 203.0.113.10:2222 -User root -Key C:\Users\me\.ssh\id_ed25519
#     .\tools\oneclick.ps1 203.0.113.10 --proto hy2,reality --harden
#
#  Requires: passwordless SSH to the target (ssh-copy-id or manual key install)
# =============================================================================
param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Target,

    [string]$User = "root",
    [string]$Key  = "",
    [Parameter(ValueFromRemainingArguments=$true)]
    [string[]]$InstallArgs
)

$ErrorActionPreference = 'Stop'

$here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$root    = Split-Path -Parent $here
$install = Join-Path $root 'install.sh'
$remote  = '/root/nodeking-install.sh'

if (-not (Test-Path $install)) { throw "install.sh not found: $install" }

# parse host:port
$hostName = $Target
$port = '22'
if ($Target -match ':') {
    $hostName = ($Target -split ':')[0]
    $port     = ($Target -split ':')[1]
}

if (-not $InstallArgs -or $InstallArgs.Count -eq 0) { $InstallArgs = @('--all') }
$argLine = ($InstallArgs | ForEach-Object { $_.Trim() }) -join ' '

$sshOpts = @('-o','BatchMode=yes','-o','StrictHostKeyChecking=accept-new','-o','ConnectTimeout=15')
if ($Key) { $sshOpts += @('-i', $Key, '-o', 'IdentitiesOnly=yes') }

Write-Host "=== NodeKing one-click deploy ===" -ForegroundColor Cyan
Write-Host (" target : {0}@{1}:{2}" -f $User, $hostName, $port)
Write-Host (" args   : {0}" -f $argLine)
Write-Host ""

# 1) upload
Write-Host "[1/2] upload install.sh ..." -ForegroundColor Yellow
scp -P $port @sshOpts $install ("{0}@{1}:{2}" -f $User, $hostName, $remote)
if ($LASTEXITCODE -ne 0) { throw "upload failed - check passwordless SSH / key path" }

# 2) run
Write-Host "[2/2] run remotely ..." -ForegroundColor Yellow
ssh -p $port @sshOpts ("{0}@{1}" -f $User, $hostName) ("bash {0} {1}" -f $remote, $argLine)
$rc = $LASTEXITCODE

Write-Host ""
if ($rc -eq 0) {
    Write-Host "=== DONE. Copy the node URIs above into your client. ===" -ForegroundColor Green
} else {
    Write-Host ("=== FAILED, exit={0} ===" -f $rc) -ForegroundColor Red
    Write-Host ("debug: ssh -p {0} {1}@{2} 'journalctl -u sing-box -n 50 --no-pager'" -f $port, $User, $hostName)
}
exit $rc
