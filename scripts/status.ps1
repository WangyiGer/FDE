# status.ps1 — FDE 运行状态总览（只读，不改任何东西）
# 用法： pwsh -NoProfile -File .\scripts\status.ps1
# 退出码：0 = 关键项全部正常；1 = 有异常（Gateway/Ollama 掉线、项目盘不健康、备份超过 8 小时）

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
$issues = New-Object System.Collections.Generic.List[string]
$warn = 0

function Line([string]$name, [string]$text) { "  {0,-10} {1}" -f $name, $text }

"FDE 状态总览  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
"────────────────────────────────────────────────────────────"

# 1. 项目根与卷
try {
    $drv = (Split-Path -Qualifier $root) -replace ':', ''
    $vol = Get-Volume -DriveLetter $drv -ErrorAction Stop
    $freeGB = [math]::Round($vol.SizeRemaining / 1GB, 1)
    Line '项目根' ("{0}  ({1} 盘 {2}，可用 {3} GB)" -f $root, $drv, $vol.HealthStatus, $freeGB)
    if ($vol.HealthStatus -ne 'Healthy') { $issues.Add("项目盘 $drv 状态 $($vol.HealthStatus)") }
} catch {
    Line '项目根' ("{0}  (读不到卷信息：{1})" -f $root, $_.Exception.Message)
    $issues.Add('读不到项目盘状态')
}

# 2. Git
$git = $null
$cmd = Get-Command git -ErrorAction SilentlyContinue
if ($cmd) { $git = $cmd.Source } elseif (Test-Path -LiteralPath 'D:\develop\Git\cmd\git.exe') { $git = 'D:\develop\Git\cmd\git.exe' }
if ($git) {
    $branch = (& $git -C $root rev-parse --abbrev-ref HEAD 2>$null | Select-Object -First 1)
    $head = (& $git -C $root log -1 --format='%h %s' 2>$null | Select-Object -First 1)
    $dirty = @(& $git -C $root status --porcelain 2>$null).Count
    $ab = (& $git -C $root rev-list --left-right --count "HEAD...origin/$branch" 2>$null | Select-Object -First 1)
    $state = if ($dirty -eq 0) { '工作区干净' } else { "工作区有 $dirty 处未提交改动" }
    $sync = ''
    if ($ab -match '^(\d+)\s+(\d+)$') {
        if ([int]$Matches[1] -eq 0 -and [int]$Matches[2] -eq 0) { $sync = '与 origin 同步' }
        else { $sync = "领先 origin $($Matches[1]) / 落后 $($Matches[2])" }
    }
    Line 'Git' ("{0} @ {1}  [{2}，{3}]" -f $branch, $head, $state, $sync)
    if ($dirty -gt 0) { $warn++ }
} else {
    Line 'Git' '未找到 git 可执行文件'
    $warn++
}

# 3. 运行时
$gwOk = $false
try { $r = Invoke-RestMethod 'http://127.0.0.1:18789/health' -TimeoutSec 4 -ErrorAction Stop; $gwOk = [bool]$r.ok } catch { }
if ($gwOk) { Line 'Gateway' 'live  (http://127.0.0.1:18789/health)' }
else { Line 'Gateway' 'DOWN  (先跑 scripts\open-workbench.ps1 或 scripts\start-team.ps1)'; $issues.Add('Gateway 未响应') }

$olOk = $false; $models = 0
try { $t = Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 4 -ErrorAction Stop; $olOk = $true; $models = @($t.models).Count } catch { }
if ($olOk) { Line 'Ollama' ("ready ({0} 个模型)" -f $models) }
else { Line 'Ollama' 'DOWN  (ollama serve 未运行)'; $issues.Add('Ollama 未响应') }

# 4. 计划任务
foreach ($tn in 'FDE Backup', 'FDE Watchdog', 'FDE Ollama Serve') {
    try {
        $task = Get-ScheduledTask -TaskName $tn -ErrorAction Stop
        $info = $task | Get-ScheduledTaskInfo -ErrorAction Stop
        $last = if ($info.LastRunTime -and $info.LastRunTime.Year -gt 2000) { $info.LastRunTime.ToString('MM-dd HH:mm') } else { '从未' }
        $next = if ($info.NextRunTime) { $info.NextRunTime.ToString('MM-dd HH:mm') } else { '-' }
        $extra = ''
        if ($tn -eq 'FDE Backup') {
            if (-not $info.NextRunTime) { $extra = '  [警告] 无下次运行时间' ; $warn++ }
        }
        Line '计划任务' ("{0}: {1}  last={2} (结果 {3})  next={4}{5}" -f $tn, $task.State, $last, $info.LastTaskResult, $next, $extra)
    } catch {
        Line '计划任务' ("{0}: 不存在" -f $tn)
        $warn++
    }
}

# 5. 备份
$backupDir = 'D:\FDE-data\backup-current'
$backupLog = 'D:\FDE-data\backup.log'
if (Test-Path -LiteralPath $backupDir) {
    $files = @(Get-ChildItem -LiteralPath $backupDir -Recurse -File -Force -ErrorAction SilentlyContinue)
    $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum / 1MB), 1)
    $lastLine = if (Test-Path -LiteralPath $backupLog) { Get-Content -LiteralPath $backupLog -Tail 1 -Encoding UTF8 } else { '' }
    $ageTxt = ''
    $stale = $false
    if ($lastLine -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') {
        $lastAt = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null)
        $ageH = [math]::Round(((Get-Date) - $lastAt).TotalHours, 1)
        $ageTxt = "最后 {0}（{1} 小时前）" -f $lastAt.ToString('MM-dd HH:mm'), $ageH
        if ($ageH -gt 8) { $stale = $true }
    } else { $ageTxt = '读不到 backup.log 时间' ; $stale = $true }
    Line '备份' ("{0}  {1} 个文件 / {2} MB  {3}" -f $backupDir, $files.Count, $mb, $ageTxt)
    if ($stale) { $issues.Add('项目备份超过 8 小时未更新'); }
} else {
    Line '备份' ("{0} 不存在" -f $backupDir)
    $issues.Add('备份目录不存在')
}

# 6. 账本与看板
$ledger = Join-Path $root 'data\runs.jsonl'
if (Test-Path -LiteralPath $ledger) {
    $lines = @(Get-Content -LiteralPath $ledger -Encoding UTF8 | Where-Object { $_.Trim() })
    Line '账本' ("data\runs.jsonl  {0} 条记录" -f $lines.Count)
} else { Line '账本' 'data\runs.jsonl 不存在'; $warn++ }

$dash = Join-Path $root 'dashboard\index.html'
if (Test-Path -LiteralPath $dash) {
    $di = Get-Item -LiteralPath $dash
    Line '看板' ("dashboard\index.html  {0} KB  生成于 {1}" -f [math]::Round($di.Length / 1KB), $di.LastWriteTime.ToString('MM-dd HH:mm'))
} else { Line '看板' 'dashboard\index.html 尚未生成（跑 scripts\build-dashboard.ps1）'; $warn++ }

# 7. 最近任务
$tasksRoot = Join-Path $root 'tasks'
if (Test-Path -LiteralPath $tasksRoot) {
    $recent = Get-ChildItem -LiteralPath $tasksRoot -Directory -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 3
    Line '最近任务' (($recent | ForEach-Object { "{0} ({1})" -f $_.Name, $_.LastWriteTime.ToString('MM-dd HH:mm') }) -join '  |  ')
}

"────────────────────────────────────────────────────────────"
if ($issues.Count -eq 0) {
    "结论：关键项全部正常" + $(if ($warn -gt 0) { "（$warn 项提醒）" } else { '' })
    exit 0
} else {
    "结论：有 $($issues.Count) 项异常 → " + ($issues -join '；')
    exit 1
}