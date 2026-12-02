<#
.SYNOPSIS
  NodeKing Vault (Windows) —— 把服务器上的节点密钥拉回本地并加密保存。

.DESCRIPTION
  零外部依赖：用 .NET AES-256-CBC + PBKDF2-SHA256(200k) 加密。
  产物格式: NKV1 | salt(16) | iv(16) | ciphertext

.EXAMPLE
  .\tools\vault.ps1 -Server 1.2.3.4
  .\tools\vault.ps1 -Server 1.2.3.4 -Key "$env:USERPROFILE\.ssh\id_ed25519" -IncludeSshKey
#>
param(
    [Parameter(Mandatory=$true)][string]$Server,
    [string]$User = 'root',
    [int]$Port = 22,
    [string]$Key = '',
    [string]$Out = "$env:USERPROFILE\nodeking-vault",
    [switch]$IncludeSshKey,
    [string]$Passphrase = ''
)

$ErrorActionPreference = 'Stop'

# ---------- 远端文件清单（兼容 v1.1 / v1.0 布局）----------
$remoteFiles = @(
    '/etc/nodeking/credentials.env',
    '/etc/nodeking/nodes.txt',
    '/etc/nodeking/clash.yaml',
    '/etc/nodeking/cert.pem',
    '/etc/nodeking/key.pem',
    '/etc/sing-box/credentials.env',
    '/etc/sing-box/config.json',
    '/usr/local/etc/xray/config.json'
)

$sshOpts = @('-o','StrictHostKeyChecking=accept-new','-o','ConnectTimeout=15')
if ($Key) { $sshOpts += @('-i', $Key, '-o', 'IdentitiesOnly=yes') }

$stage = Join-Path $env:TEMP ("nkvault-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $stage -Force | Out-Null

Write-Host "[vault] 从 $User@$Server 收集文件…" -ForegroundColor Cyan
$got = 0
$prevEAP = $ErrorActionPreference
$ErrorActionPreference = 'Continue'   # 原生命令 stderr 不应终止脚本
foreach ($f in $remoteFiles) {
    $name = ($f -replace '/', '_')
    $dest = Join-Path $stage $name
    & scp -P $Port @sshOpts -q "${User}@${Server}:$f" $dest 2>&1 | Out-Null
    if ($LASTEXITCODE -eq 0 -and (Test-Path $dest)) {
        Write-Host "  OK  $f" -ForegroundColor Green
        $got++
    }
}
$ErrorActionPreference = $prevEAP

if ($got -eq 0) {
    Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
    throw "[vault] 没取到任何文件，检查路径/权限/密钥"
}

if ($IncludeSshKey) {
    $candidates = @("$env:USERPROFILE\.ssh\id_ed25519", "$env:USERPROFILE\.ssh\id_rsa", $Key) |
                  Where-Object { $_ -and (Test-Path $_) } | Select-Object -Unique
    foreach ($k in $candidates) {
        Copy-Item $k (Join-Path $stage ("local_" + (Split-Path $k -Leaf))) -Force
        Write-Host "  OK  $k" -ForegroundColor Green
    }
}

@(
    "host=$Server"
    "user=$User"
    "collected_at=$(Get-Date -Format o)"
    "files=$got"
) | Set-Content (Join-Path $stage 'META.txt') -Encoding UTF8

# ---------- 打包 ----------
$zip = Join-Path $env:TEMP ("nkvault-" + [guid]::NewGuid().ToString('N') + '.zip')
Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -Force
Remove-Item $stage -Recurse -Force

# ---------- 口令 ----------
if (-not $Passphrase) {
    $sec = Read-Host '设置加密口令（解密时要用，丢了就没了）' -AsSecureString
    $Passphrase = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}
if (-not $Passphrase) { throw '口令不能为空' }

# ---------- 加密 ----------
$salt = New-Object byte[] 16
[System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($salt)

$kdf = New-Object System.Security.Cryptography.Rfc2898DeriveBytes(
    $Passphrase, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
[byte[]]$key = $kdf.GetBytes(32)   # 显式 byte[]，否则会被展开成字符串
$kdf.Dispose()

$aes = [System.Security.Cryptography.Aes]::Create()
$aes.KeySize = 256
$aes.Mode = 'CBC'
$aes.Padding = 'PKCS7'
$aes.Key = $key
$aes.GenerateIV()

$plain = [IO.File]::ReadAllBytes($zip)
$enc = $aes.CreateEncryptor()
$cipher = $enc.TransformFinalBlock($plain, 0, $plain.Length)
$iv = $aes.IV          # 必须在 Dispose 之前取出
$aes.Dispose()

New-Item -ItemType Directory -Path $Out -Force | Out-Null
$ts   = Get-Date -Format 'yyyyMMdd-HHmmss'
$safe = ($Server -replace '[:\\/]', '_')
$dst  = Join-Path $Out "$safe-$ts.nkenc"

$magic = [Text.Encoding]::ASCII.GetBytes('NKV1')
$all = New-Object byte[] ($magic.Length + 16 + 16 + $cipher.Length)
[Array]::Copy($magic, 0, $all, 0, 4)
[Array]::Copy($salt, 0, $all, 4, 16)
[Array]::Copy($iv,   0, $all, 20, 16)
[Array]::Copy($cipher, 0, $all, 36, $cipher.Length)
[IO.File]::WriteAllBytes($dst, $all)

Remove-Item $zip -Force
# 明文口令变量清空
$Passphrase = $null

Write-Host ""
Write-Host "[vault] 已加密保存: $dst" -ForegroundColor Yellow
Write-Host "        大小: $((Get-Item $dst).Length) 字节"
Write-Host ('        解密: .\tools\vault-open.ps1 -File "' + $dst + '"')
