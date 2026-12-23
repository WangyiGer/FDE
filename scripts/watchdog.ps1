# watchdog.ps1 — 守护 Ollama 与 OpenClaw Gateway（由 FDE Watchdog 计划任务每 5 分钟调用）
# 用法： pwsh -NoProfile -File .\scripts\watchdog.ps1 [-DryRun]
# 退出码：0 健康或已成功拉起 / 另一个看门狗正在运行（或 DryRun）；1 重启后仍未恢复；2 流水线运行中跳过
# 稳定性设计（0.6.8）：
#   1) 进程级互斥锁 Local\FDE.Watchdog.Mutex：任何情况下同一时刻最多一个看门狗在执行重启动作。
#   2) 双探测健康检查：第一次 /health 失败时隔 4 秒再探一次，避免瞬时 GC/模型繁忙导致误杀活进程。
#   3) 优先交由 OpenClaw Gateway 计划任务托管（Task Scheduler 持有 --task-supervisor 进程树，IgnoreNew 原生防并发）。
#   4) 清理进程树只用 TerminateProcess / schtasks /end，不发 Ctrl+C，杜绝 cmd 卡在“终止批处理操作吗(Y/N)?”成为孤儿壳。
#   5) 冷启动保护窗口 240s（实测慢启动可达 130s 以上），健康轮询预算 240s。
#   6) 巡检间隔由 15 分钟缩短到 5 分钟（健康时 1~3s 静默退出、零日志），任一偶发死亡或任务假 Running 最多 5 分钟内被发现并自愈；
#      看门狗任务自身 ExecutionTimeLimit=10min，即使脚本意外卡死也不会永久占住任务槽阻塞后续触发。

param([switch]$DryRun)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$root = Split-Path $PSScriptRoot -Parent
$ollamaExe = [string]$cfg.tools.ollama
$gatewayTaskName = Get-FdeGatewayTaskName

function Write-Log([string]$m) {
    $logDir = Join-Path $root 'data'
    if (-not (Test-Path $logDir)) { New-Item -ItemType Directory $logDir -Force | Out-Null }
    Add-Content -LiteralPath (Join-Path $logDir 'watchdog.log') -Value ("{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m) -Encoding UTF8
    Write-Host $m
}

function Test-GwOnce {
    try {
        $r = Invoke-RestMethod ([string]$cfg.urls.gatewayHealth) -TimeoutSec 12 -ErrorAction Stop
        return [bool]$r.ok
    } catch { return $false }
}

function Test-Gw {
    if (Test-GwOnce) { return $true }
    Start-Sleep -Seconds 4
    return (Test-GwOnce)
}

function Test-Ol {
    try {
        $null = Invoke-RestMethod ([string]$cfg.urls.ollamaTags) -TimeoutSec 8 -ErrorAction Stop
        return $true
    } catch { return $false }
}

function Test-PipelineBusy {
    $procs = Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" -ErrorAction SilentlyContinue
    return [bool]($procs | Where-Object { $_.CommandLine -and $_.CommandLine -match 'run-task\.ps1' -and $_.CommandLine -notmatch 'run-task-stress' })
}

if ($DryRun) {
    $dryGw = Test-GwOnce
    $dryOl = Test-Ol
    $t = Get-FdeGatewayTask
    $gwProcs = @(Get-FdeGatewayProcesses)
    Write-Host ("DryRun: gateway={0} (node procs={1}), ollama={2}, pipelineBusy={3}, task={4}({5})" -f $dryGw, $gwProcs.Count, $dryOl, (Test-PipelineBusy), $(if ($t) { $t.TaskName } else { 'MISSING' }), $(if ($t) { $t.State } else { '-' }))
    if ($dryGw -and $dryOl) { Write-Host 'DryRun: healthy, nothing to do' }
    elseif (Test-PipelineBusy) { Write-Host 'DryRun: pipeline busy, would skip' }
    else { Write-Host ("DryRun: would heal via task '{0}' if unhealthy (no process touched)" -f $gatewayTaskName) }
    exit 0
}

$mutex = Enter-FdeMutex 'Local\FDE.Watchdog.Mutex'
if ($null -eq $mutex) {
    Write-Log 'skip: another watchdog instance is running'
    exit 0
}

try {
    $gwOk = Test-Gw
    $olOk = Test-Ol
    if ($gwOk -and $olOk) { exit 0 }

    if (Test-PipelineBusy) {
        Write-Log 'skip restart: pipeline busy'
        exit 2
    }

    # Ollama 恢复
    if (-not $olOk) {
        Set-FdeOllamaEnv
        if ($ollamaExe -and (Test-Path -LiteralPath $ollamaExe)) {
            $running = @(Get-Process -Name 'ollama' -ErrorAction SilentlyContinue)
            if (-not $running) {
                Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
                Write-Log 'started ollama serve'
            } else {
                Write-Log 'ollama process exists but API not ready, waiting'
            }
            $swOl = [Diagnostics.Stopwatch]::StartNew()
            while ($swOl.Elapsed.TotalSeconds -lt 45) {
                Start-Sleep -Seconds 3
                if (Test-Ol) { break }
            }
        } else {
            Write-Log "ollama executable not found: $ollamaExe"
        }
    }

    if (Test-Gw) { exit 0 }

    # Gateway 恢复：先看是否已有正在冷启动的实例（保护窗口内不杀）
    $t = Get-FdeGatewayTask
    $gwProcs = @(Get-FdeGatewayProcesses)
    if ($gwProcs.Count -gt 0) {
        $minAge = ($gwProcs | ForEach-Object { ((Get-Date) - $_.CreationDate).TotalSeconds } | Measure-Object -Minimum).Minimum
        if (($t -and $t.State -eq 'Running' -and $minAge -lt 240) -or ($minAge -lt 90)) {
            Write-Log ("gateway process starting (minAge={0:N0}s, task={1}), wait instead of restart" -f $minAge, $(if ($t) { $t.State } else { 'missing' }))
            $swW = [Diagnostics.Stopwatch]::StartNew()
            while ($swW.Elapsed.TotalSeconds -lt 120) {
                Start-Sleep -Seconds 5
                if (Test-GwOnce) {
                    Write-Log ("recovered after cold-start wait ({0:N0}s)" -f $swW.Elapsed.TotalSeconds)
                    exit 0
                }
            }
            Write-Log 'cold-start wait timed out (120s), performing clean restart'
        }
    }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $killed = @(Stop-FdeGatewayProcesses)
    if ($killed.Count -gt 0) { Write-Log ("stopped stale gateway processes: {0}" -f ($killed -join ', ')) }
    $locks = @(Clear-FdeGatewayLockArtifacts)
    if ($locks.Count -gt 0) { Write-Log ("cleared stale locks: {0}" -f ($locks -join ', ')) }

    if (-not $t) {
        Write-Log "WARN: scheduled task '$gatewayTaskName' missing, using fallback launcher (run scripts\install-scheduled-tasks.ps1 to restore)"
    }
    $mode = Start-FdeGatewayManaged -ForceRestart
    Write-Log ("restart issued: {0} ({1})" -f $mode, $gatewayTaskName)

    for ($i = 0; $i -lt 48; $i++) {
        Start-Sleep -Seconds 5
        if (Test-GwOnce) {
            Write-Log ("recovered ({0:N0}s)" -f $sw.Elapsed.TotalSeconds)
            exit 0
        }
        # 若拉起后 60s 仍无任何 gateway node 进程（如触发被 IgnoreNew/调度器瞬态拒绝吞掉），补发一次启动
        if ($i -eq 11 -and -not (Get-FdeGatewayProcesses)) {
            $mode2 = Start-FdeGatewayManaged -ForceRestart
            Write-Log "no gateway process after 60s, re-issued start: $mode2"
        }
    }
    Write-Log ("still unhealthy: gateway={0} ollama={1}" -f (Test-GwOnce), (Test-Ol))
    exit 1
} finally {
    Exit-FdeMutex $mutex
}
