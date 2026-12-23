# 一键打开 FDE 工作台：确保 Ollama / Gateway 在线，然后打开线上看板。
# 用法：pwsh -File .\scripts\open-workbench.ps1 [-NoOpen] [-WaitSeconds 240]
# 说明：Gateway 冷启动（--task-supervisor 派生监听进程）实测约 15-130 秒；等待期间若计划任务或进程已在跑只等待，
#       不重复拉起第二个实例，避免两个 gateway 抢 18789。退出码 0=两者都在线，1=有未就绪项。
#       路径与服务地址统一来自 scripts\fde.config.json（本机可用 config\fde.local.json 覆盖）。
param(
    [switch]$NoOpen,
    [int]$WaitSeconds = 240
)

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$dashboardUrl = [string]$cfg.urls.dashboard
$healthUrl = [string]$cfg.urls.gatewayHealth
$ollamaUrl = [string]$cfg.urls.ollamaTags
$ollamaExe = [string]$cfg.tools.ollama
$gatewayVbs = [string]$cfg.launchers.gatewayVbs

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

# 1. Ollama（启动前带上显存优化参数：flash attention + q8_0 KV cache，让 32k 上下文全量进 GPU）
if (-not (Test-Url $ollamaUrl 3)) {
    $hasOllama = [bool](Get-Process -Name 'ollama' -ErrorAction SilentlyContinue)
    if (-not $hasOllama -and $ollamaExe -and (Test-Path -LiteralPath $ollamaExe)) {
        Set-FdeOllamaEnv
        Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
    }
    for ($i = 0; $i -lt 30; $i++) { Start-Sleep -Seconds 1; if (Test-Url $ollamaUrl 2) { break } }
}

# 2. Gateway
if (-not (Test-Url $healthUrl 3)) {
    $mode = Start-FdeGatewayManaged
    Write-Host ("Gateway 拉起方式: {0}" -f $mode)
    $deadline = (Get-Date).AddSeconds($WaitSeconds)
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 2
        if (Test-Url $healthUrl 3) { break }
    }
}

$gatewayOk = Test-Url $healthUrl 3
$ollamaOk = Test-Url $ollamaUrl 3
Write-Host ("Gateway: {0}   Ollama: {1}" -f $(if ($gatewayOk) { 'live' } else { 'down' }), $(if ($ollamaOk) { 'ready' } else { 'down' }))

if (-not $NoOpen) {
    if (-not [string]::IsNullOrWhiteSpace($dashboardUrl)) {
        Start-Process $dashboardUrl
    } else {
        Write-Host 'urls.dashboard 未配置：可在不入库的 config/fde.local.json 中设置看板 URL，或直接打开 dashboard\index.html'
    }
}
if ($gatewayOk -and $ollamaOk) { exit 0 } else { exit 1 }