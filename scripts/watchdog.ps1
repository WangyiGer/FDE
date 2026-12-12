# watchdog.ps1 — 运行时守护（Gateway / Ollama）
# 用法： pwsh -NoProfile -File .\scripts\watchdog.ps1 [-DryRun]
# 逻辑：健康就静默；不健康且没有流水线在跑，才重启；重启结果写 data\watchdog.log
# 退出码：0 健康或已处理；1 仍不健康；2 因流水线在跑跳过重启

param([switch]$DryRun)

$root = Split-Path $PSScriptRoot -Parent
$log = Join-Path $root 'data\watchdog.log'

function Write-Log([string]$m) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    if (-not (Test-Path (Split-Path $log -Parent))) { New-Item -ItemType Directory (Split-Path $log -Parent) -Force | Out-Null }
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

function Test-Gw {
    try { return [bool](Invoke-RestMethod 'http://127.0.0.1:18789/health' -TimeoutSec 6).ok } catch { return $false }
}
function Test-Ollama {
    try { [void](Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 6); return $true } catch { return $false }
}
function Test-PipelineBusy {
    $procs = Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" -ErrorAction SilentlyContinue
    return [bool]($procs | Where-Object { $_.CommandLine -and $_.CommandLine -match 'run-task\.ps1' })
}

$gw = Test-Gw
$ol = Test-Ollama
if ($gw -and $ol) { exit 0 }   # 健康时不写日志，避免每 15 分钟刷一条

if (Test-PipelineBusy) { Write-Log ("skip restart: pipeline busy (gateway={0} ollama={1})" -f $gw, $ol); exit 2 }

if (-not $ol) {
    if ($DryRun) { Write-Log 'dry-run: would start ollama serve' }
    else {
        Start-Process 'C:\Users\WYG\AppData\Local\Programs\Ollama\ollama.exe' -ArgumentList 'serve' -WindowStyle Hidden -ErrorAction SilentlyContinue
        Write-Log 'started ollama serve'
    }
}

if (-not $gw) {
    if ($DryRun) { Write-Log 'dry-run: would restart OpenClaw Gateway' }
    else {
        & schtasks /end /tn 'OpenClaw Gateway' *> $null
        Start-Sleep -Seconds 3
        & schtasks /run /tn 'OpenClaw Gateway' *> $null
        Write-Log 'restart issued: OpenClaw Gateway'
    }
}

if ($DryRun) { exit 0 }

$deadline = (Get-Date).AddSeconds(90)
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 10
    if ((Test-Gw) -and (Test-Ollama)) { Write-Log 'recovered'; exit 0 }
}
Write-Log ("still unhealthy: gateway={0} ollama={1}" -f (Test-Gw), (Test-Ollama))
exit 1
