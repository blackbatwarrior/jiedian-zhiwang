# =============================================================================
#  批量部署（Windows PowerShell）
#  前置：本机已能免密 SSH 登录目标机（ssh-copy-id / 手动装公钥）
#
#  servers.txt 每行:  host[:port] [user]
#  例:
#     203.0.113.10
#     203.0.113.11:2222 root
#
#  用法:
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

if (-not (Test-Path $list))    { throw "缺少 $list" }
if (-not (Test-Path $install)) { throw "缺少 $install" }

$lines = Get-Content $list | Where-Object { $_.Trim() -and -not $_.Trim().StartsWith('#') }
$total = 0; $okc = 0; $failc = 0; $failed = @()

foreach ($raw in $lines) {
    $line = ($raw -split '#')[0].Trim()
    if (-not $line) { continue }

    $parts  = $line -split '\s+'
    $target = $parts[0]
    $user   = if ($parts.Count -gt 1) { $parts[1] } else { 'root' }

    $host = $target; $port = '22'
    if ($target -match ':') { $host = ($target -split ':')[0]; $port = ($target -split ':')[1] }

    $total++
    Write-Host "`n=== [$total] ${host}:${port} ($user) ===" -ForegroundColor Cyan

    try {
        scp -P $port -o BatchMode=yes -o StrictHostKeyChecking=accept-new `
            $install "${user}@${host}:${remote}" 2>&1 | Out-Null

        $log = Join-Path $env:TEMP "nodeking-$host.log"
        ssh -p $port -o BatchMode=yes -o StrictHostKeyChecking=accept-new `
            "${user}@${host}" "bash ${remote} ${installArgs}" 2>&1 | Tee-Object -FilePath $log

        if ($LASTEXITCODE -ne 0) { throw "远程执行失败 exit=$LASTEXITCODE" }

        $okc++
        Write-Host "  OK  $host 完成（日志 $log）" -ForegroundColor Green
    }
    catch {
        $failc++; $failed += $host
        Write-Host "  FAIL $host : $($_.Exception.Message)" -ForegroundColor Red
    }
}

Write-Host "`n================================" -ForegroundColor Yellow
Write-Host " 总计 $total  成功 $okc  失败 $failc"
if ($failed.Count -gt 0) { Write-Host " 失败: $($failed -join ', ')" -ForegroundColor Red }
Write-Host "================================" -ForegroundColor Yellow
