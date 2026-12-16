# 启动团队（FDE AI 短视频获客数字员工团队）
# 一键把运行前置条件拉齐：Ollama -> OpenClaw Gateway -> 健康检查 -> 列出 9 个 Agent
# 用法： pwsh -File "D:\WangyiGer\FDE\scripts\start-team.ps1"
# 可重复执行，已经在跑的不会重复拉起。

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$root = Split-Path $PSScriptRoot -Parent
$ollamaExe  = [string]$cfg.tools.ollama
$ollamaApp  = [string]$cfg.tools.ollamaApp
$gatewayTask = 'OpenClaw Gateway'
$healthUrl  = [string]$cfg.urls.gatewayHealth
$ollamaUrl  = [string]$cfg.urls.ollamaTags
$gatewayVbs = [string]$cfg.launchers.gatewayVbs
$gatewayCmd = [string]$cfg.launchers.gatewayCmd
$env:OPENCLAW_NO_UPDATE_CHECK = '1'

function Test-Http([string]$Url, [int]$TimeoutSec = 4) {
    try {
        $r = Invoke-WebRequest -Uri $Url -TimeoutSec $TimeoutSec -UseBasicParsing
        return ($r.StatusCode -eq 200)
    } catch {
        return $false
    }
}

# ---------- 0. 存储与备份 ----------
Write-Host '[0/4] 存储与备份...'
try {
    $rootDrive = (Split-Path -Qualifier (Split-Path $PSScriptRoot -Parent)) -replace ':',''
    $vol = Get-Volume -DriveLetter $rootDrive -ErrorAction Stop
    $freeGB = [math]::Round($vol.SizeRemaining / 1GB, 1)
    if ($vol.HealthStatus -eq 'Healthy') {
        Write-Host "  $rootDrive 盘正常（$($vol.HealthStatus)），剩余 ${freeGB} GB"
    } else {
        Write-Host "  [警告] $rootDrive 盘状态 $($vol.HealthStatus)，剩余 ${freeGB} GB"
    }
} catch {
    Write-Host "  [警告] 读不到项目盘状态：$($_.Exception.Message)"
}

$backupDir = [string]$cfg.backup.dir
$backupLog = [string]$cfg.backup.log
if (Test-Path $backupDir) {
    $lastBackup = $null
    if (Test-Path $backupLog) {
        $tail = Get-Content $backupLog -Tail 1 -Encoding UTF8
        if ($tail -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') {
            $lastBackup = [datetime]::ParseExact($matches[1], 'yyyy-MM-dd HH:mm:ss', $null)
        }
    }
    if ($lastBackup) {
        $ageH = [math]::Round(((Get-Date) - $lastBackup).TotalHours, 1)
        if ($ageH -gt 8) { Write-Host "  [警告] 最近备份在 ${ageH} 小时前（计划任务 FDE Backup 可能没跑）" }
        else { Write-Host "  最近备份在 ${ageH} 小时前" }
    } else {
        Write-Host ("  [警告] 读不到备份日志，检查 {0}" -f $backupLog)
    }
    $vb = Join-Path $PSScriptRoot 'verify-backup.ps1'
    if (Test-Path $vb) {
        & pwsh -NoProfile -File $vb -Quick -Sample 100 *> $null
        if ($LASTEXITCODE -eq 0) { Write-Host '  备份抽查 100 个文件：通过' }
        else { Write-Host '  [警告] 备份抽查未通过，跑 scripts\verify-backup.ps1 看详情' }
    }
} else {
    Write-Host ("  [警告] 备份目录不存在（{0}），先跑 scripts\backup-project.ps1" -f $backupDir)
}

# ---------- 1. Ollama ----------
if (-not (Test-Http $ollamaUrl)) {
    Write-Host '[1/4] Ollama 未响应，正在拉起...'
    # 实测：ollama app.exe 经常拉不起服务端，serve 更可靠，先 serve 再回退到 app
    if ($ollamaExe -and (Test-Path -LiteralPath $ollamaExe)) {
        Set-FdeOllamaEnv
        Start-Process $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
        for ($i = 0; $i -lt 15; $i++) {
            Start-Sleep -Seconds 2
            if (Test-Http $ollamaUrl) { break }
        }
    }
    if (-not (Test-Http $ollamaUrl) -and $ollamaApp -and (Test-Path -LiteralPath $ollamaApp)) {
        Start-Process $ollamaApp
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Seconds 3
            if (Test-Http $ollamaUrl) { break }
        }
    }
}
if (Test-Http $ollamaUrl) {
    Write-Host '[1/4] Ollama 正常'
} else {
    Write-Host '[1/4] Ollama 仍未起来，请手动打开 Ollama 客户端'
}

# ---------- 2. Gateway ----------
if (-not (Test-Http $healthUrl)) {
    $hasGwTask = $false
    try { $hasGwTask = [bool](Get-ScheduledTask -TaskName $gatewayTask -ErrorAction Stop) } catch { $hasGwTask = $false }
    $gwProcs = @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -and $_.CommandLine -match 'gateway\s+--port\s+18789' })
    if ($gwProcs.Count -gt 0) {
        Write-Host '[2/4] Gateway 进程已存在但尚未监听，等待冷启动完成（不重复拉起）...'
    } elseif ($hasGwTask) {
        Write-Host '[2/4] Gateway 未监听 18789，正在通过计划任务拉起...'
        schtasks /run /tn $gatewayTask | Out-Null
    } elseif ($gatewayVbs -and (Test-Path -LiteralPath $gatewayVbs)) {
        Write-Host '[2/4] Gateway 未监听 18789，正在通过 VBS 隐藏拉起（冷启动约 1-2 分钟）...'
        Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', "`"$gatewayVbs`"" -WindowStyle Hidden
    } elseif ($gatewayCmd -and (Test-Path -LiteralPath $gatewayCmd)) {
        Write-Host '[2/4] Gateway 未监听 18789，直接启动 gateway.cmd...'
        Start-Process -FilePath 'C:\Windows\System32\cmd.exe' -ArgumentList '/c',"`"$gatewayCmd`"" -WindowStyle Hidden
    } else {
        Write-Host '[2/4] Gateway 启动脚本缺失：检查 scripts\fde.config.json 的 launchers'
    }
    for ($i = 0; $i -lt 45; $i++) {
        Start-Sleep -Seconds 4
        if (Test-Http $healthUrl) { break }
    }
}
if (Test-Http $healthUrl) {
    Write-Host '[2/4] Gateway 正常 (127.0.0.1:18789)'
} else {
    Write-Host ("[2/4] Gateway 未起来，排查日志：{0}\openclaw\openclaw-<日期>.log" -f (Join-Path $env:TEMP ''))
    Write-Host '      也可以跑：openclaw doctor'
}

# ---------- 3. 配置校验 ----------
Write-Host '[3/4] 校验配置...'
openclaw config validate 2>&1 | Select-Object -Last 1

# ---------- 4. 团队清单 ----------
Write-Host '[4/4] 团队清单：'
openclaw agents list 2>&1 | Select-String -Pattern '^- |Identity|Workspace|Agent dir|Model' | ForEach-Object { $_.Line }

Write-Host ''
Write-Host '就绪。发任务示例：'
Write-Host '  openclaw agent --agent main --thinking off --session-id task-001 --timeout 600 --message "新任务：..."'
Write-Host ''
Write-Host '注意：'
Write-Host '  - 不要用 openclaw gateway stop --force（会连带杀掉沙箱 Node，导致整台设备离线）'
Write-Host '  - 设备重连后 Ollama 经常一起掉，重跑本脚本即可'
Write-Host ("  - 运行目录在 {0}，备份目录见 scripts\fde.config.json 的 backup.dir" -f $root)
