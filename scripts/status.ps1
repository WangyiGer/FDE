# status.ps1 — FDE 运行状态总览（只读，不改任何东西）
# 用法： pwsh -NoProfile -File .\scripts\status.ps1
# 退出码：0 = 关键项全部正常（外置第二备份盘未接入/超时只记为提醒 warn，不拉低退出码）；1 = 关键项异常（Gateway/Ollama 掉线、Gateway 托管任务缺失、项目盘不健康、主备份超期）

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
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
$git = Resolve-FdeTool git -PreferPath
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
try { $r = Invoke-RestMethod ([string]$cfg.urls.gatewayHealth) -TimeoutSec 12 -ErrorAction Stop; $gwOk = [bool]$r.ok } catch { }
if ($gwOk) { Line 'Gateway' ("live  ({0})" -f $cfg.urls.gatewayHealth) }
else { Line 'Gateway' 'DOWN  (先跑 scripts\open-workbench.ps1 或 scripts\start-team.ps1)'; $issues.Add('Gateway 未响应') }

$olOk = $false; $models = 0
try { $t = Invoke-RestMethod ([string]$cfg.urls.ollamaTags) -TimeoutSec 12 -ErrorAction Stop; $olOk = $true; $models = @($t.models).Count } catch { }
if ($olOk) { Line 'Ollama' ("ready ({0} 个模型)" -f $models) }
else { Line 'Ollama' 'DOWN  (ollama serve 未运行)'; $issues.Add('Ollama 未响应') }

# 4. 计划任务
foreach ($tn in 'OpenClaw Gateway', 'FDE Watchdog', 'FDE Backup', 'FDE Backup Verify', 'FDE Ollama Serve') {
    try {
        $task = Get-ScheduledTask -TaskName $tn -ErrorAction Stop
        $info = $task | Get-ScheduledTaskInfo -ErrorAction Stop
        $last = if ($info.LastRunTime -and $info.LastRunTime.Year -gt 2000) { $info.LastRunTime.ToString('MM-dd HH:mm') } else { '从未' }
        $next = if ($info.NextRunTime) { $info.NextRunTime.ToString('MM-dd HH:mm') } else { '-' }
        $resTxt = "$($info.LastTaskResult)"
        switch ([int64]$info.LastTaskResult) {
            0        { $resTxt = '0(成功)' }
            267009   { $resTxt = '运行中' }
            267011   { $resTxt = '尚未运行(新任务)' }
            2147750687 { $resTxt = '0x8004131F(上次实例仍在跑,已忽略)' }
            3        { if ($tn -eq 'FDE Backup') { $resTxt = '主备成功(第二目标未接入)' } }
            2        { if ($tn -eq 'FDE Watchdog' -or $tn -eq 'FDE Backup') { $resTxt = '跳过(流水线忙或并发)' } }
            3221225786 { $resTxt = '0xC000013A(上次被控制台关闭)' }
        }
        $extra = ''
        if ($tn -eq 'FDE Backup' -and -not $info.NextRunTime) { $extra = '  [警告] 无下次运行时间' ; $warn++ }
        Line '计划任务' ("{0}: {1}  last={2} ({3})  next={4}{5}" -f $tn, $task.State, $last, $resTxt, $next, $extra)
        if ($tn -eq 'OpenClaw Gateway' -and $task.State -ne 'Running' -and -not $gwOk) {
            $issues.Add('OpenClaw Gateway 任务未运行且 Gateway 不可达')
        }
    } catch {
        Line '计划任务' ("{0}: 不存在" -f $tn)
        if ($tn -eq 'OpenClaw Gateway') {
            $issues.Add('OpenClaw Gateway 计划任务缺失（运行 scripts\install-scheduled-tasks.ps1 恢复托管）')
        } else { $warn++ }
    }
}

# 5. 备份（主备份 + 可选的第二目标/离盘备份）
$backupDir = [string]$cfg.backup.dir
$backupLog = [string]$cfg.backup.log
$maxAge = if ($cfg.backup.maxAgeHours) { [double]$cfg.backup.maxAgeHours } else { 8 }
if (Test-Path -LiteralPath $backupDir) {
    # 用与备份相同的过滤口径统计，避免把备份目录中遗留的已排除文件计入总数造成误导
    $files = @(Get-ChildItem -LiteralPath $backupDir -Recurse -File -Force -ErrorAction SilentlyContinue |
        Where-Object {
            $_.FullName -notmatch '\\_scratch\\' -and
            $_.FullName -notmatch '\\archive\\logs\\' -and
            $_.FullName -notmatch '\\workspace-[^\\]+\\memory\\' -and
            $_.Name -ne 'DREAMS.md' -and
            $_.Extension -notin @('.log', '.tmp') -and
            $_.Name -notlike '~*'
        })
    $mb = [math]::Round((($files | Measure-Object Length -Sum).Sum / 1MB), 1)
    $lastLine = if (Test-Path -LiteralPath $backupLog) { Get-Content -LiteralPath $backupLog -Tail 1 -Encoding UTF8 } else { '' }
    $ageTxt = ''
    $stale = $false
    if ($lastLine -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') {
        $lastAt = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null)
        $ageH = [math]::Round(((Get-Date) - $lastAt).TotalHours, 1)
        $ageTxt = "最后 {0}（{1} 小时前）" -f $lastAt.ToString('MM-dd HH:mm'), $ageH
        if ($ageH -gt $maxAge) { $stale = $true }
    } else { $ageTxt = '读不到 backup.log 时间' ; $stale = $true }
    Line '备份' ("{0}  {1} 个文件 / {2} MB  {3}" -f $backupDir, $files.Count, $mb, $ageTxt)
    if ($stale) { $issues.Add("项目备份超过 $maxAge 小时未更新"); }
} else {
    Line '备份' ("{0} 不存在" -f $backupDir)
    $issues.Add('备份目录不存在')
}
$vfLog = [string]$cfg.backup.verifyLog
if ($vfLog -and (Test-Path -LiteralPath $vfLog)) {
    $vTail = Get-Content -LiteralPath $vfLog -Tail 1 -Encoding UTF8
    Line '备份校验' $vTail
    if ($vTail -match 'FAILED') { $issues.Add('最近一次备份哈希校验失败') }
}

$secDir = [string]$cfg.backup.secondaryDir
$secMaxAge = if ($cfg.backup.secondaryMaxAgeHours) { [double]$cfg.backup.secondaryMaxAgeHours } else { 24 }
if (-not $secDir) {
    Line '离盘备份' '未配置第二目标（可选：在 config\fde.local.json 设置 backup.secondaryDir）'
    $warn++
} elseif (-not (Test-Path -LiteralPath $secDir)) {
    Line '离盘备份' ("提醒：第二目标暂未接入 {0}（外置盘未连接；主备份不受影响）" -f $secDir)
    $warn++
} else {
    $secLog = [string]$cfg.backup.secondaryLog
    $secTail = if ($secLog -and (Test-Path -LiteralPath $secLog)) { Get-Content -LiteralPath $secLog -Tail 1 -Encoding UTF8 } else { '' }
    $secTxt = '读不到 backup-secondary.log 时间'
    $secStale = $true
    if ($secTail -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})') {
        $secAt = [datetime]::ParseExact($Matches[1], 'yyyy-MM-dd HH:mm:ss', $null)
        $secH = [math]::Round(((Get-Date) - $secAt).TotalHours, 1)
        $secTxt = "最后 {0}（{1} 小时前）" -f $secAt.ToString('MM-dd HH:mm'), $secH
        $secStale = ($secH -gt $secMaxAge)
    }
    $secCount = @(Get-ChildItem -LiteralPath $secDir -Recurse -File -Force -ErrorAction SilentlyContinue).Count
    Line '离盘备份' ("{0}  {1} 个文件  {2}" -f $secDir, $secCount, $secTxt)
    if ($secStale) { $warn++ }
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