# 一键打开 FDE 工作台：确保 Ollama / Gateway 在线，然后打开线上看板。
# 用法：pwsh -File .\scripts\open-workbench.ps1 [-NoOpen]
param(
    [switch]$NoOpen
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$dashboardUrl = 'https://vcnzq5h60hsw.doubao.link/app/app_17kt2p02fb3'
$healthUrl = 'http://127.0.0.1:18789/health'
$ollamaUrl = 'http://127.0.0.1:11434/api/tags'

function Test-Url([string]$Url, [int]$TimeoutSec = 3) {
    try {
        $r = Invoke-RestMethod -Uri $Url -TimeoutSec $TimeoutSec -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

# 1. Ollama
if (-not (Test-Url $ollamaUrl 3)) {
    $ollama = 'C:\Users\WYG\AppData\Local\Programs\Ollama\ollama.exe'
    if (Test-Path -LiteralPath $ollama) {
        Start-Process -FilePath $ollama -ArgumentList 'serve' -WindowStyle Hidden
        for ($i = 0; $i -lt 15; $i++) { Start-Sleep -Seconds 1; if (Test-Url $ollamaUrl 2) { break } }
    }
}

# 2. Gateway
if (-not (Test-Url $healthUrl 3)) {
    $vbs = 'D:\develop\fde-gateway.vbs'
    if (Test-Path -LiteralPath $vbs) {
        Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', "`"$vbs`"" -WindowStyle Hidden
    }
    for ($i = 0; $i -lt 20; $i++) { Start-Sleep -Seconds 1; if (Test-Url $healthUrl 2) { break } }
}

$gatewayOk = Test-Url $healthUrl 3
$ollamaOk = Test-Url $ollamaUrl 3
Write-Host ("Gateway: {0}   Ollama: {1}" -f $(if ($gatewayOk) { 'live' } else { 'down' }), $(if ($ollamaOk) { 'ready' } else { 'down' }))

if (-not $NoOpen) {
    Start-Process $dashboardUrl
}