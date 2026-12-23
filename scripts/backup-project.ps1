# backup-project.ps1 — 把项目盘增量镜像到本机备份目录，可选再镜像一份到第二目标（移动硬盘/网盘同步目录）
# 用法： pwsh -NoProfile -File .\scripts\backup-project.ps1 [-Destination <dir>] [-SecondaryDestination <dir>] [-SkipSecondary] [-SkipVerify] [-DryRun]
# 默认路径来自 scripts\fde.config.json（backup.dir / backup.secondaryDir），本机可在 config\fde.local.json 覆盖
# 逻辑：互斥锁防并发 + 流水线在跑就跳过；否则 robocopy /MIR，只镜像项目文件，排除 _scratch、archive\logs、Agent 运行期记忆与日志
#       主备份成功后自动做抽样 SHA256 校验（清单全量比 + 200 文件哈希，可用 -SkipVerify 跳过）；
#       若配置了第二目标则再镜像一次（第二目标不可用或失败时记日志并以 3 退出，主备份不受影响）
# 退出码：0 成功；1 主备份失败或校验不一致；2 因流水线在跑/另一备份实例在跑而跳过；3 主备份成功但第二目标失败/不可用

param(
    [string]$Destination = '',
    [string]$SecondaryDestination = '',
    [switch]$SkipSecondary,
    [switch]$SkipVerify,
    [switch]$DryRun
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$root = Split-Path $PSScriptRoot -Parent
$defaultDest = [string]$cfg.backup.dir
if (-not $Destination) { $Destination = $defaultDest }
$log = if ($Destination -eq $defaultDest -and $cfg.backup.log) { $cfg.backup.log } else { Join-Path (Split-Path $Destination -Parent) 'backup.log' }
if (-not $SkipSecondary -and -not $SecondaryDestination) { $SecondaryDestination = [string]$cfg.backup.secondaryDir }
$secLog = if ($cfg.backup.secondaryLog) { [string]$cfg.backup.secondaryLog } elseif ($SecondaryDestination) { Join-Path (Split-Path $SecondaryDestination -Parent) 'backup-secondary.log' } else { 'backup-secondary.log' }

function Write-Log([string]$m, [string]$LogPath = $log) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    $parent = Split-Path $LogPath -Parent
    if ($parent -and -not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory $parent -Force | Out-Null }
    Add-Content -LiteralPath $LogPath -Value $line -Encoding UTF8
    Write-Host $line
}

# 跨进程互斥：即使外部 VBS/手工调用并发触发，同一时刻也只有一个备份在写镜像目录
$script:mutex = Enter-FdeMutex 'Local\FDE.Backup.Mutex'
if ($null -eq $script:mutex) {
    Write-Log 'skip backup: another backup instance is running'
    exit 2
}

try {
# --- 原备份主体（在 try 内，确保 finally 释放互斥锁；try 内 exit 也会先执行 finally） ---

function Test-PipelineBusy {
    $procs = Get-CimInstance Win32_Process -Filter "Name='pwsh.exe'" -ErrorAction SilentlyContinue
    return [bool]($procs | Where-Object { $_.CommandLine -and $_.CommandLine -match 'run-task\.ps1' })
}

if (Test-PipelineBusy) {
    Write-Log 'skip backup: pipeline busy'
    exit 2
}

try {
    $drive = (Split-Path -Qualifier $root) -replace ':',''
    $vol = Get-Volume -DriveLetter $drive -ErrorAction Stop
    if ($vol.HealthStatus -ne 'Healthy') {
        Write-Log ("warn: {0} health={1}, free={2:N1} GB" -f $drive, $vol.HealthStatus, ($vol.SizeRemaining / 1GB))
    }
} catch {
    Write-Log "warn: cannot query project volume: $($_.Exception.Message)"
}

if ($DryRun) {
    Write-Log ("dry-run: robocopy {0} -> {1} /MIR" -f $root, $Destination)
    if ($SkipSecondary) { Write-Log 'dry-run: secondary disabled (-SkipSecondary)' }
    elseif ($SecondaryDestination) { Write-Log ("dry-run: robocopy {0} -> {1} /MIR (secondary)" -f $root, $SecondaryDestination) }
    else { Write-Log 'dry-run: secondary not configured (backup.secondaryDir 为空)' }
    exit 0
}

if (-not (Test-Path $Destination)) { New-Item -ItemType Directory $Destination -Force | Out-Null }

$excludeDirs = @('_scratch', (Join-Path $root 'archive\logs'))
# Agent 运行期记忆（memory/、DREAMS.md）由 Gateway 持续写入，备份时排除，避免边写边复制造成“源/备份不一致”
Get-ChildItem $root -Directory -Filter 'workspace-*' -ErrorAction SilentlyContinue | ForEach-Object {
    $mem = Join-Path $_.FullName 'memory'
    if (Test-Path $mem) { $excludeDirs += $mem }
}
$rcArgs = @(
    $root, $Destination, '/MIR', '/COPY:DAT', '/DCOPY:T', '/R:1', '/W:2',
    '/XD'
) + $excludeDirs + @(
    '/XF', '*.log', 'DREAMS.md', '*.tmp', '~*',
    '/NFL', '/NDL', '/NP'
)

$sw = [Diagnostics.Stopwatch]::StartNew()
$robocopy = $null
$rcCmd = Get-Command robocopy -ErrorAction SilentlyContinue
if ($rcCmd) { $robocopy = $rcCmd.Source }
if (-not $robocopy) {
    $candidate = Join-Path $env:SystemRoot 'System32\robocopy.exe'
    if (Test-Path -LiteralPath $candidate) { $robocopy = $candidate }
}
if (-not $robocopy) {
    Write-Log ("FAILED: robocopy not found (PATH 缺少 System32，且 {0} 不存在)" -f (Join-Path $env:SystemRoot 'System32\robocopy.exe'))
    exit 1
}
$LASTEXITCODE = 0
& $robocopy @rcArgs *> $null
$code = $LASTEXITCODE
$sw.Stop()

if ($null -eq $code -or $code -ge 8) {
    Write-Log ("FAILED: robocopy exit={0}, elapsed={1:N1}s" -f $code, $sw.Elapsed.TotalSeconds)
    exit 1
}

$srcCount = (Get-ChildItem $root -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '\\_scratch\\' -and $_.FullName -notmatch '\\archive\\logs\\' -and $_.FullName -notmatch '\\workspace-[^\\]+\\memory\\' -and $_.Name -ne 'DREAMS.md' -and $_.Extension -notin @('.log', '.tmp') }).Count
$dstCount = (Get-ChildItem $Destination -Recurse -File -ErrorAction SilentlyContinue).Count
$dstSize = [math]::Round(((Get-ChildItem $Destination -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB), 1)

Write-Log ("ok: source={0} files, backup={1} files, {2} MB, robocopy={3}, elapsed={4:N1}s" -f $srcCount, $dstCount, $dstSize, $code, $sw.Elapsed.TotalSeconds)

# ---------- 自动抽样校验（清单全量 diff + 200 文件 SHA256） ----------
if (-not $SkipVerify -and $Destination -eq $defaultDest) {
    $verifyScript = Join-Path $PSScriptRoot 'verify-backup.ps1'
    if (Test-Path -LiteralPath $verifyScript) {
        & pwsh -NoProfile -File $verifyScript -Quick -Sample 200 *> $null
        if ($LASTEXITCODE -ne 0) {
            Write-Log "FAILED: post-backup sample verify returned exit=$LASTEXITCODE (see $cfg.backup.verifyLog)"
            exit 1
        }
        Write-Log 'verify-ok: post-backup quick(200) sample + manifest check passed'
    }
}

# ---------- 第二目标（离盘/异地） ----------
if ($SkipSecondary -or -not $SecondaryDestination) {
    if (-not $SkipSecondary) { Write-Host '（未配置第二备份目标：在 config\fde.local.json 设置 backup.secondaryDir 即可启用离盘备份）' }
    exit 0
}
$secParent = Split-Path $SecondaryDestination -Parent
if (-not (Test-Path -LiteralPath $secParent)) {
    Write-Log ("warn: secondary backup target unavailable: {0}" -f $SecondaryDestination) $secLog
    exit 3
}
if (-not (Test-Path -LiteralPath $SecondaryDestination)) { New-Item -ItemType Directory $SecondaryDestination -Force | Out-Null }
$secArgs = @($root, $SecondaryDestination) + $rcArgs[2..($rcArgs.Count - 1)]
$sw2 = [Diagnostics.Stopwatch]::StartNew()
$LASTEXITCODE = 0
& $robocopy @secArgs *> $null
$code2 = $LASTEXITCODE
$sw2.Stop()
if ($null -eq $code2 -or $code2 -ge 8) {
    Write-Log ("FAILED: secondary robocopy exit={0}, elapsed={1:N1}s, target={2}" -f $code2, $sw2.Elapsed.TotalSeconds, $SecondaryDestination) $secLog
    exit 3
}
$dst2Count = (Get-ChildItem -LiteralPath $SecondaryDestination -Recurse -File -ErrorAction SilentlyContinue).Count
$dst2Size = [math]::Round(((Get-ChildItem -LiteralPath $SecondaryDestination -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB), 1)
Write-Log ("ok-secondary: source={0} files, backup={1} files, {2} MB, robocopy={3}, elapsed={4:N1}s, target={5}" -f $srcCount, $dst2Count, $dst2Size, $code2, $sw2.Elapsed.TotalSeconds, $SecondaryDestination) $secLog
exit 0
} finally {
    if ($script:mutex) { Exit-FdeMutex $script:mutex }
}