# build-dashboard.ps1 — 把运行记录和产出正文灌进模板，生成单文件看板
# 用法： pwsh -File ".\scripts\build-dashboard.ps1"
# 产物： .\dashboard\index.html（file:// 直接双击可用，不依赖 fetch）

param(
    [string]$Root = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$tmpl = Join-Path $Root 'dashboard\template.html'
$outFile = Join-Path $Root 'dashboard\index.html'
$runsFile = Join-Path $Root 'data\runs.jsonl'

if (-not (Test-Path $tmpl)) { throw "模板不存在：$tmpl" }

# ---------- 运行记录 ----------
$runs = @()
if (Test-Path $runsFile) {
    foreach ($line in Get-Content $runsFile) {
        if (-not $line.Trim()) { continue }
        try { $runs += ($line | ConvertFrom-Json) } catch { }
    }
}

# ---------- 标记每个（任务,阶段）的最终版 ----------
# 同一阶段可能因重跑留下多条记录，只有最后一条（且备注未被“被 #N 取代”）算最终版。
$finalIds = @{}
foreach ($r in $runs) {
    if ($r.note -match '被 #\d+ 取代') { continue }
    $key = "$($r.taskId)|$($r.stage)"
    if (-not $finalIds.ContainsKey($key) -or [int]$r.id -gt [int]$finalIds[$key]) { $finalIds[$key] = [int]$r.id }
}
foreach ($r in $runs) {
    $isFinal = ($finalIds["$($r.taskId)|$($r.stage)"] -eq [int]$r.id)
    $r | Add-Member -NotePropertyName isFinal -NotePropertyValue $isFinal -Force
}

$runsJson = ConvertTo-Json -InputObject @($runs) -Depth 6 -Compress
if ($runsJson -eq 'null') { $runsJson = '[]' }

# ---------- 产出正文（只嵌有记录的文件，单份截断到 6000 字防止看板过大） ----------
$artifacts = [ordered]@{}
foreach ($r in $runs) {
    $p = $r.path
    if (-not $p -or $artifacts.Contains($p)) { continue }
    $fullP = Resolve-FdeRunPath $p
    if ($fullP -and (Test-Path -LiteralPath $fullP)) {
        $raw = Get-Content -LiteralPath $fullP -Raw -ErrorAction SilentlyContinue
        if ($null -eq $raw) { continue }
        if ($raw.Length -gt 6000) { $raw = $raw.Substring(0, 6000) + "`n…（已截断）" }
        $artifacts[$p] = $raw
    }
}
$artJson = ConvertTo-Json -InputObject $artifacts -Depth 4 -Compress
if ($artJson -eq 'null') { $artJson = '{}' }

# ---------- 元信息 ----------
# 运行环境快照：项目盘健康、D 盘备份时效、ffmpeg、Git 远端；只做展示，不影响看板数据。
# 盘符不写死，跟着脚本所在位置走（E → K 迁移后无需再改脚本）。
$rootDrive = (Split-Path -Qualifier $Root) -replace ':',''
$projVol = Get-Volume -DriveLetter $rootDrive -ErrorAction SilentlyContinue
$driveHealth = if ($projVol) { [string]$projVol.HealthStatus } else { '未知' }
$driveFreeGB = if ($projVol) { [math]::Round($projVol.SizeRemaining / 1GB, 1) } else { $null }

$backupLog = [string]$cfg.backup.log
$backupAt = ''
$backupAgeHours = $null
if (Test-Path -LiteralPath $backupLog) {
    $fi = Get-Item -LiteralPath $backupLog
    $backupAt = $fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
    $backupAgeHours = [math]::Round(((Get-Date) - $fi.LastWriteTime).TotalHours, 1)
}

# 离盘 / 第二备份目标：已配置且当前盘在线才算可用；日志时间用于判断是否超过阈值
$secondaryDir = [string]$cfg.backup.secondaryDir
$secondaryLog = [string]$cfg.backup.secondaryLog
$secondaryMaxAgeHours = if ($cfg.backup.secondaryMaxAgeHours) { [double]$cfg.backup.secondaryMaxAgeHours } else { 24 }
$secondaryAvailable = [bool]($secondaryDir -and (Test-Path -LiteralPath $secondaryDir))
$secondaryAt = ''
$secondaryAgeHours = $null
if ($secondaryDir -and $secondaryLog -and (Test-Path -LiteralPath $secondaryLog)) {
    $fi = Get-Item -LiteralPath $secondaryLog
    $secondaryAt = $fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
    $secondaryAgeHours = [math]::Round(((Get-Date) - $fi.LastWriteTime).TotalHours, 1)
}

$ffmpegExe = Resolve-FdeTool ffmpeg
$ffmpegExists = [bool]($ffmpegExe -and (Test-Path -LiteralPath $ffmpegExe))

# Gateway 计划任务托管与健康状态（构建时只读快照）
$gwTaskState = '未安装'
try { $gt = Get-FdeGatewayTask; if ($gt) { $gwTaskState = [string]$gt.State } } catch { }
$gwLive = $false
try { $hr = Invoke-RestMethod ([string]$cfg.urls.gatewayHealth) -TimeoutSec 5 -ErrorAction Stop; $gwLive = [bool]$hr.ok } catch { }

# 最近一次备份哈希校验结果
$verifyOk = $false
$verifyAt = ''
$verifySummary = '尚无校验记录'
$vfLog = [string]$cfg.backup.verifyLog
if ($vfLog -and (Test-Path -LiteralPath $vfLog)) {
    $vTail = Get-Content -LiteralPath $vfLog -Tail 1 -Encoding UTF8
    if ($vTail -match '^(\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2})\s+(ok|FAILED):\s*(.*)$') {
        $verifyAt = $Matches[1].Substring(5, 11)
        $verifyOk = ($Matches[2] -eq 'ok')
        $rest = $Matches[3]
        $modeName = ''
        if ($rest -match 'mode=([^,]+)') { $modeName = $Matches[1] }
        $verifySummary = if ($verifyOk) { "diff=0 · $modeName" } else { '存在差异/缺失' }
    } else { $verifySummary = '校验日志格式异常' }
}
$gitCommit = ''
$gitRemote = ''
$gitExe = Resolve-FdeTool git -PreferPath
if ($gitExe) {
    try { $gitCommit = (& $gitExe -C $Root rev-parse --short HEAD 2>$null).Trim() } catch { }
    try { $gitRemote = (& $gitExe -C $Root remote get-url origin 2>$null).Trim() } catch { }
}

function Get-MediaInfo([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return $null }
    $err = (& $ffmpegExe -hide_banner -i $path 2>&1 | Out-String)
    $sec = 0.0
    $fps = ''
    $m = [regex]::Match($err, 'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)')
    if ($m.Success) { $sec = [double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value }
    $m = [regex]::Match($err, '(\d+(?:\.\d+)?) fps')
    if ($m.Success) { $fps = $m.Groups[1].Value }
    return [pscustomobject]@{ Seconds = [math]::Round($sec, 1); Fps = $fps; MB = [math]::Round((Get-Item -LiteralPath $path).Length / 1MB, 1) }
}

$media = $null
$tasksRoot = Join-Path $Root 'tasks'
if (Test-Path -LiteralPath $tasksRoot) {
    $mediaTask = Get-ChildItem -LiteralPath $tasksRoot -Directory |
        Where-Object { (Test-Path (Join-Path $_.FullName '06-storyboard-voice.mp4')) -or (Test-Path (Join-Path $_.FullName '06-storyboard.mp4')) } |
        Sort-Object LastWriteTime -Descending | Select-Object -First 1
    if ($mediaTask) {
        $taskPath = $mediaTask.FullName
        $voicePath = Join-Path $taskPath '06-storyboard-voice.mp4'
        $silentPath = Join-Path $taskPath '06-storyboard.mp4'
        $coverPath = Join-Path $taskPath '05-cover.png'
        $srtPath = Join-Path $taskPath '06-storyboard-voice.srt'
        $zipPath = Join-Path $taskPath ("FDE_{0}_publish.zip" -f $mediaTask.Name)
        $voiceInfo = Get-MediaInfo $voicePath
        $silentInfo = Get-MediaInfo $silentPath
        $media = [ordered]@{
            taskId        = $mediaTask.Name
            updatedAt     = $mediaTask.LastWriteTime.ToString('yyyy-MM-dd HH:mm')
            voiceSeconds  = if ($voiceInfo) { $voiceInfo.Seconds } else { 0 }
            voiceFps      = if ($voiceInfo) { $voiceInfo.Fps } else { '' }
            voiceMB       = if ($voiceInfo) { $voiceInfo.MB } else { 0 }
            silentSeconds = if ($silentInfo) { $silentInfo.Seconds } else { 0 }
            silentFps     = if ($silentInfo) { $silentInfo.Fps } else { '' }
            silentMB      = if ($silentInfo) { $silentInfo.MB } else { 0 }
            coverKB       = if (Test-Path -LiteralPath $coverPath) { [math]::Round((Get-Item $coverPath).Length / 1KB, 1) } else { 0 }
            srtKB         = if (Test-Path -LiteralPath $srtPath) { [math]::Round((Get-Item $srtPath).Length / 1KB, 1) } else { 0 }
            packageMB     = if (Test-Path -LiteralPath $zipPath) { [math]::Round((Get-Item $zipPath).Length / 1MB, 1) } else { 0 }
        }
    }
}

$meta = [ordered]@{
    generatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm')
    footnote    = '数据来自 data/runs.jsonl；评分请用 scripts/rate-run.ps1，改完记录后重跑 scripts/build-dashboard.ps1 刷新本页。'
    team        = @(
        @{ id = 'main';       role = 'AI 运营总监' },
        @{ id = 'ai-caiji';   role = '爆款采集员' },
        @{ id = 'ai-wenan';   role = '文案分析师' },
        @{ id = 'ai-cehua';   role = '内容策划师' },
        @{ id = 'ai-jiaoben'; role = '脚本设计师' },
        @{ id = 'ai-fengmain';role = '封面设计师' },
        @{ id = 'ai-jianji';  role = '视频剪辑师' },
        @{ id = 'ai-fabu';    role = '发布专员' },
        @{ id = 'ai-baobiao'; role = '数据分析师' }
    )
    system      = [ordered]@{
        drive          = $rootDrive
        driveHealth    = $driveHealth
        driveFreeGB    = $driveFreeGB
        backupAt       = $backupAt
        backupAgeHours = $backupAgeHours
        gatewayTaskState      = $gwTaskState
        gatewayLive           = $gwLive
        verifyOk              = $verifyOk
        verifyAt              = $verifyAt
        verifySummary         = $verifySummary
        secondaryDir          = $secondaryDir
        secondaryAvailable    = $secondaryAvailable
        secondaryAt           = $secondaryAt
        secondaryAgeHours     = $secondaryAgeHours
        secondaryMaxAgeHours  = $secondaryMaxAgeHours
        ffmpeg         = $ffmpegExists
        ffmpegPath     = $ffmpegExe
        gitCommit      = $gitCommit
        gitRemote      = $gitRemote
    }
    media       = $media
}
$metaJson = ConvertTo-Json -InputObject $meta -Depth 6 -Compress

# ---------- 注入 ----------
$html = Get-Content -LiteralPath $tmpl -Raw
$html = $html.Replace('__RUNS_JSON__', $runsJson).Replace('__ARTIFACTS_JSON__', $artJson).Replace('__META_JSON__', $metaJson)

[IO.File]::WriteAllText($outFile, $html, (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("看板已生成：{0}（{1} 条记录，{2} 份产出，{3} KB）" -f $outFile, $runs.Count, $artifacts.Count, [math]::Round((Get-Item $outFile).Length / 1KB, 1))
