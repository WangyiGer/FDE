# 一键打开 FDE 工作台：确保 Ollama / Gateway 在线，然后打开线上看板。
# 用法：pwsh -File .\scripts\open-workbench.ps1 [-NoOpen] [-WaitSeconds 150]
# 说明：Gateway 冷启动（--task-supervisor 派生监听进程）要 1-2 分钟；等待期间若进程已在只等待，
#       不重复拉起第二个实例，避免两个 gateway 抢 18789。退出码 0=两者都在线，1=有未就绪项。
param(
    [switch]$NoOpen,
    [int]$WaitSeconds = 150
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
$dashboardUrl = 'https://vcnzq5h60hsw.doubao.link/app/app_17kt2p02fb3'
$healthUrl = 'http://127.0.0.1:18789/health'
$ollamaUrl = 'http://127.0.0.1:11434/api/tags'
$ollamaExe = 'C:\Users\WYG\AppData\Local\Programs\Ollama\ollama.exe'
$gatewayVbs = 'D:\develop\fde-gateway.vbs'

function Test-Url([string]$Url, [int]$TimeoutSec = 3) {
    try {
        $r = Invoke-RestMethod -Uri $Url -TimeoutSec $TimeoutSec -ErrorAction Stop
        return $true
    } catch {
        return $false
    }
}

function Test-GatewayProcess {
    try {
        return [bool](Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and $_.CommandLine -match 'gateway\s+--port\s+18789' })
    } catch {
        return $false
    }
}

# 1. Ollama
if (-not (Test-Url $ollamaUrl 3)) {
    $hasOllama = [bool](Get-Process -Name 'ollama' -ErrorAction SilentlyContinue)
    if (-not $hasOllama -and (Test-Path -LiteralPath $ollamaExe)) {
        Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
    }
    for ($i = 0; $i -lt 30; $i++) { Start-Sleep -Seconds 1; if (Test-Url $ollamaUrl 2) { break } }
}

# 2. Gateway
if (-not (Test-Url $healthUrl 3)) {
    if (-not (Test-GatewayProcess)) {
        if (Test-Path -LiteralPath $gatewayVbs) {
            Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', "`"$gatewayVbs`"" -WindowStyle Hidden
        }
    }
    for ($i = 0; $i -lt $WaitSeconds; $i++) {
        Start-Sleep -Seconds 1
        if (Test-Url $healthUrl 2) { break }
    }
}

$gatewayOk = Test-Url $healthUrl 3
$ollamaOk = Test-Url $ollamaUrl 3
Write-Host ("Gateway: {0}   Ollama: {1}" -f $(if ($gatewayOk) { 'live' } else { 'down' }), $(if ($ollamaOk) { 'ready' } else { 'down' }))

if (-not $NoOpen) {
    Start-Process $dashboardUrl
}
if ($gatewayOk -and $ollamaOk) { exit 0 } else { exit 1 }