# watchdog.ps1 — 运行时守护（Gateway / Ollama）
# 用法： pwsh -NoProfile -File .\scripts\watchdog.ps1 [-DryRun]
# 逻辑：健康就静默；不健康且没有流水线在跑，才重启；重启结果写 data\watchdog.log
# 退出码：0 健康或已处理；1 仍不健康；2 因流水线在跑跳过重启

param([switch]$DryRun)

$root = Split-Path $PSScriptRoot -Parent
$log = Join-Path $root 'data\watchdog.log'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$healthUrl = [string]$cfg.urls.gatewayHealth
$ollamaUrl = [string]$cfg.urls.ollamaTags
$ollamaExe = [string]$cfg.tools.ollama
$gatewayVbs = [string]$cfg.launchers.gatewayVbs
$gatewayCmd = [string]$cfg.launchers.gatewayCmd

function Write-Log([string]$m) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    if (-not (Test-Path (Split-Path $log -Parent))) { New-Item -ItemType Directory (Split-Path $log -Parent) -Force | Out-Null }
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

function Test-Gw {
    try { return [bool](Invoke-RestMethod $healthUrl -TimeoutSec 12).ok } catch { return $false }
}
function Test-Ollama {
    try { [void](Invoke-RestMethod $ollamaUrl -TimeoutSec 12); return $true } catch { return $false }
}
function Test-PipelineBusy {
    $procs = Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" -ErrorAction SilentlyContinue
    return [bool]($procs | Where-Object { $_.CommandLine -and $_.CommandLine -match 'run-task\.ps1' })
}
function Get-GwProcs {
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -and $_.CommandLine -match 'gateway\s+--port\s+18789' })
    } catch { return @() }
}

$gw = Test-Gw
$ol = Test-Ollama
if ($gw -and $ol) { exit 0 }   # 健康时不写日志，避免每 15 分钟刷一条

if (Test-PipelineBusy) { Write-Log ("skip restart: pipeline busy (gateway={0} ollama={1})" -f $gw, $ol); exit 2 }

if (-not $ol) {
    if ($DryRun) { Write-Log 'dry-run: would start ollama serve' }
    elseif (-not $ollamaExe -or -not (Test-Path -LiteralPath $ollamaExe)) { Write-Log "cannot start ollama serve: exe not found ($ollamaExe)" }
    else {
        Set-FdeOllamaEnv
        Start-Process $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden -ErrorAction SilentlyContinue
        Write-Log 'started ollama serve'
    }
}

if (-not $gw) {
    if ($DryRun) { Write-Log 'dry-run: would restart OpenClaw Gateway' }
    else {
        # 计划任务 'OpenClaw Gateway' 可能因权限不在（当前用户无法注册），此时退回 VBS 隐藏启动。
        $taskName = 'OpenClaw Gateway'
        $hasTask = $false
        try { $hasTask = [bool](Get-ScheduledTask -TaskName $taskName -ErrorAction Stop) } catch { $hasTask = $false }

        if ($hasTask) {
            & schtasks /end /tn $taskName *> $null
            Start-Sleep -Seconds 3
            if (@(Get-GwProcs).Count -eq 0) {
                $cleared = Clear-FdeGatewayLockArtifacts
                if ($cleared.Count -gt 0) { Write-Log ("cleared stale gateway lock artifacts: {0}" -f ($cleared -join ', ')) }
            }
            & schtasks /run /tn $taskName *> $null
            Write-Log 'restart issued: OpenClaw Gateway (task)'
        } else {
            $gwProcs = Get-GwProcs
            $starting = $false
            foreach ($p in $gwProcs) {
                if ($p.CreationDate -and ((Get-Date) - $p.CreationDate).TotalSeconds -lt 150) { $starting = $true }
            }
            if ($starting) {
                # 冷启动要 1-2 分钟：进程是新的就别杀，交给下面轮询等它监听
                Write-Log 'gateway process is starting, wait instead of restart'
            } else {
                # 先清掉僵死的 gateway 进程与残留 cmd 包装，避免两个实例互相抢 18789
                $gwProcs | ForEach-Object { try { Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop } catch { } }
                $stoppedCmds = Stop-FdeStaleGatewayWrappers
                if ($stoppedCmds.Count -gt 0) { Write-Log ("stopped stale gateway wrapper cmd: {0}" -f ($stoppedCmds -join ', ')) }
                Start-Sleep -Seconds 2
                # 强杀进程会在 tmp\openclaw 留下 .reclaim 守卫目录，不清理则后续 gateway 永远等锁超时
                $cleared = Clear-FdeGatewayLockArtifacts
                if ($cleared.Count -gt 0) { Write-Log ("cleared stale gateway lock artifacts: {0}" -f ($cleared -join ', ')) }
                if ($gatewayVbs -and (Test-Path -LiteralPath $gatewayVbs)) {
                    & wscript.exe //B $gatewayVbs
                    Write-Log 'restart issued: gateway via fde-gateway.vbs'
                } elseif ($gatewayCmd -and (Test-Path -LiteralPath $gatewayCmd)) {
                    Start-Process -FilePath 'C:\Windows\System32\cmd.exe' -ArgumentList '/c',"`"$gatewayCmd`"" -WindowStyle Hidden
                    Write-Log 'restart issued: gateway.cmd'
                } else {
                    Write-Log "cannot restart gateway: launcher not found ($gatewayVbs / $gatewayCmd)"
                }
            }
        }
    }
}

if ($DryRun) { exit 0 }

$deadline = (Get-Date).AddSeconds(180)
while ((Get-Date) -lt $deadline) {
    Start-Sleep -Seconds 10
    if ((Test-Gw) -and (Test-Ollama)) { Write-Log 'recovered'; exit 0 }
}
Write-Log ("still unhealthy: gateway={0} ollama={1}" -f (Test-Gw), (Test-Ollama))
exit 1
