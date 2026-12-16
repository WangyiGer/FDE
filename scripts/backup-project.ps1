# backup-project.ps1 — 把项目盘（当前 D:\WangyiGer\FDE）增量镜像到 D 盘，防项目盘突然读不出来
# 用法： pwsh -NoProfile -File .\scripts\backup-project.ps1 [-Destination D:\FDE-data\backup-current] [-DryRun]
# 逻辑：流水线在跑就跳过；否则 robocopy /MIR，只镜像项目文件，排除 _scratch、archive\logs 和日志
# 退出码：0 成功；1 复制失败；2 因流水线在跑跳过

param(
    [string]$Destination = 'D:\FDE-data\backup-current',
    [switch]$DryRun
)

$root = Split-Path $PSScriptRoot -Parent
$parent = Split-Path $Destination -Parent
$log = Join-Path $parent 'backup.log'

function Write-Log([string]$m) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    if (-not (Test-Path $parent)) { New-Item -ItemType Directory $parent -Force | Out-Null }
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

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
& robocopy @rcArgs *> $null
$code = $LASTEXITCODE
$sw.Stop()

if ($code -ge 8) {
    Write-Log ("FAILED: robocopy exit={0}, elapsed={1:N1}s" -f $code, $sw.Elapsed.TotalSeconds)
    exit 1
}

$srcCount = (Get-ChildItem $root -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch '\\_scratch\\' -and $_.FullName -notmatch '\\archive\\logs\\' -and $_.FullName -notmatch '\\workspace-[^\\]+\\memory\\' -and $_.Name -ne 'DREAMS.md' -and $_.Extension -notin @('.log', '.tmp') }).Count
$dstCount = (Get-ChildItem $Destination -Recurse -File -ErrorAction SilentlyContinue).Count
$dstSize = [math]::Round(((Get-ChildItem $Destination -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum / 1MB), 1)

Write-Log ("ok: source={0} files, backup={1} files, {2} MB, robocopy={3}, elapsed={4:N1}s" -f $srcCount, $dstCount, $dstSize, $code, $sw.Elapsed.TotalSeconds)
exit 0
