# =============================================================================
#  NodeKing - batch deploy (Windows PowerShell)
#
#  Requires: passwordless SSH to every target (ssh-copy-id / manual key install)
#
#  servers.txt, one per line:  host[:port] [user]
#    203.0.113.10
#    203.0.113.11:2222 root
#
#  Usage:
#     .\tools\batch-deploy.ps1
#     .\tools\batch-deploy.ps1 --proto hy2,reality
# =============================================================================
$ErrorActionPreference = 'Stop'

$here    = Split-Path -Parent $MyInvocation.MyCommand.Path
$root    = Split-Path -Parent $here
$list    = Join-Path $root 'servers.txt'
$install = Join-Path $root 'install.sh'
$remote  = '/root/nodeking-install.sh'

$installArgs = if ($args.Count -gt 0) { $args -join ' ' } else { '--all' }

if (-not (Test-Path $list))    { throw "missing $list (copy servers.txt.example)" }
if (-not (Test-Path $install)) { throw "missing $install" }

$lines = Get-Content $list | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
$total = 0; $okc = 0; $failc = 0; $failed = @()

foreach ($raw in $lines) {
    $line = ($raw -split '#')[0].Trim()
    if (-not $line) { continue }

    $parts  = $line -split '\s+'
    $target = $parts[0]
    $user   = if ($parts.Count -gt 1) { $parts[1] } else { 'root' }

    $hostName = $target; $port = '22'
    if ($target -match ':') { $hostName = ($target -split ':')[0]; $port = ($target -split ':')[1] }

    $total++
    Write-Host ""
    Write-Host ("=== [{0}] {1}:{2} ({3}) ===" -f $total, $hostName, $port, $user) -ForegroundColor Cyan

    try {
        scp -P $port -o BatchMode=yes -o StrictHostKeyChecking=accept-new `
            $install ("{0}@{1}:{2}" -f $user, $hostName, $remote) 2>&1 | Out-Null

        $log = Join-Path $env:TEMP ("nodeking-{0}.log" -f $hostName)
        ssh -p $port -o BatchMode=yes -o StrictHostKeyChecking=accept-new `
            ("{0}@{1}" -f $user, $hostName) ("bash {0} {1}" -f $remote, $installArgs) 2>&1 |
            Tee-Object -FilePath $log

        if ($LASTEXITCODE -ne 0) { throw "remote exit=$LASTEXITCODE" }

        $okc++
        Write-Host ("  OK   {0} done (log {1})" -f $hostName, $log) -ForegroundColor Green
    }
    catch {
        $failc++
        $failed += $hostName
        Write-Host ("  FAIL {0} : {1}" -f $hostName, $_.Exception.Message) -ForegroundColor Red
    }
}

Write-Host ""
Write-Host "================================" -ForegroundColor Yellow
Write-Host (" total {0}  ok {1}  fail {2}" -f $total, $okc, $failc)
if ($failed.Count -gt 0) { Write-Host (" failed: " + ($failed -join ', ')) -ForegroundColor Red }
Write-Host "================================" -ForegroundColor Yellow
