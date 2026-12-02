<#
.SYNOPSIS
  NodeKing Vault (Windows) —— 解密并展开本地密钥备份。

.EXAMPLE
  .\tools\vault-open.ps1 -File "$env:USERPROFILE\nodeking-vault\1.2.3.4-20260101-120000.nkenc"
#>
param(
    [Parameter(Mandatory=$true)][string]$File,
    [string]$Dir = '',
    [string]$Passphrase = ''
)

$ErrorActionPreference = 'Stop'

if (-not (Test-Path $File)) { throw "文件不存在: $File" }
if (-not $Dir) { $Dir = Join-Path (Split-Path $File -Parent) ((Split-Path $File -Leaf) -replace '\.nkenc$', '.open') }

if (-not $Passphrase) {
    $sec = Read-Host '解密口令' -AsSecureString
    $Passphrase = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
        [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec))
}

$all = [IO.File]::ReadAllBytes($File)
if ($all.Length -lt 36) { throw '文件太小，不是合法备份' }
if ([Text.Encoding]::ASCII.GetString($all, 0, 4) -ne 'NKV1') { throw '文件头不对，不是 NodeKing 备份' }

$salt   = New-Object byte[] 16
$iv     = New-Object byte[] 16
[Array]::Copy($all, 4,  $salt, 0, 16)
[Array]::Copy($all, 20, $iv,   0, 16)
$cipher = New-Object byte[] ($all.Length - 36)
[Array]::Copy($all, 36, $cipher, 0, $cipher.Length)

$k = New-Object System.Security.Cryptography.Rfc2898DeriveBytes(
    $Passphrase, $salt, 200000, [System.Security.Cryptography.HashAlgorithmName]::SHA256)
[byte[]]$key = $k.GetBytes(32)   # 显式 byte[]，否则会被展开成字符串
$k.Dispose()

$aes = [System.Security.Cryptography.Aes]::Create()
$aes.KeySize = 256
$aes.Mode = 'CBC'
$aes.Padding = 'PKCS7'
$aes.Key = $key
$aes.IV = $iv

try {
    $dec = $aes.CreateDecryptor()
    $plain = $dec.TransformFinalBlock($cipher, 0, $cipher.Length)
} catch {
    $aes.Dispose()
    throw '解密失败：口令错误或文件损坏'
}
$aes.Dispose()

$zip = Join-Path $env:TEMP ("nkvopen-" + [guid]::NewGuid().ToString('N') + '.zip')
[IO.File]::WriteAllBytes($zip, $plain)

New-Item -ItemType Directory -Path $Dir -Force | Out-Null
Expand-Archive -Path $zip -DestinationPath $Dir -Force
Remove-Item $zip -Force

Write-Host "已解密到: $Dir" -ForegroundColor Green
Get-ChildItem $Dir | Format-Table Name, Length -AutoSize
$meta = Join-Path $Dir 'META.txt'
if (Test-Path $meta) { Write-Host '--- 元信息 ---'; Get-Content $meta }
