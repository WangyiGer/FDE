# restore-project.ps1 — 从 D 盘备份恢复一份项目到指定目录
# 用法： pwsh -NoProfile -File .\scripts\restore-project.ps1 -Target %USERPROFILE%\FDE-data\restore-test
# 选项： -Force 覆盖非空目标；-DryRun 只打印计划；-SkipVerify 跳过恢复前校验；-RunSelftest 恢复后跑一次静态自检
# 注意： 恢复出来的项目只用于验收/回滚演练；正式切回前还要改 openclaw.json 的 workspace 路径

param(
    [Parameter(Mandatory = $true)][string]$Target,
    [switch]$Force,
    [switch]$DryRun,
    [switch]$SkipVerify,
    [switch]$RunSelftest
)

$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$backup = [string]$cfg.backup.dir
$verify = Join-Path $PSScriptRoot 'verify-backup.ps1'

if (-not (Test-Path -LiteralPath $backup)) {
    Write-Host "FAILED: backup not found: $backup"
    exit 2
}

$targetFull = [IO.Path]::GetFullPath($Target)
if ($targetFull -eq [IO.Path]::GetFullPath($root) -or $targetFull -eq [IO.Path]::GetFullPath($backup)) {
    Write-Host 'FAILED: target must not be the live project or the backup directory'
    exit 2
}

if (-not $SkipVerify) {
    & pwsh -NoProfile -File $verify -Quick -Sample 100 *> $null
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'FAILED: backup verification did not pass; run scripts\verify-backup.ps1 for details'
        exit 1
    }
    Write-Host 'backup quick verify: pass'
}

$existing = @()
if (Test-Path -LiteralPath $targetFull) {
    $existing = @(Get-ChildItem $targetFull -Recurse -File -ErrorAction SilentlyContinue)
}
if ($existing.Count -gt 0 -and -not $Force) {
    Write-Host ("FAILED: target is not empty ({0} files); use -Force to overwrite" -f $existing.Count)
    exit 2
}

if ($DryRun) {
    Write-Host ("dry-run: robocopy {0} -> {1} /MIR" -f $backup, $targetFull)
    exit 0
}

if (-not (Test-Path -LiteralPath $targetFull)) { New-Item -ItemType Directory -Path $targetFull -Force | Out-Null }

$sw = [Diagnostics.Stopwatch]::StartNew()
& robocopy $backup $targetFull /MIR /COPY:DAT /DCOPY:T /R:1 /W:2 /NFL /NDL /NP *> $null
$code = $LASTEXITCODE
$sw.Stop()
if ($code -ge 8) {
    Write-Host ("FAILED: robocopy exit={0}, elapsed={1:N1}s" -f $code, $sw.Elapsed.TotalSeconds)
    exit 1
}

$count = @(Get-ChildItem $targetFull -Recurse -File -ErrorAction SilentlyContinue).Count
Write-Host ("restored: {0} files to {1}, robocopy={2}, elapsed={3:N1}s" -f $count, $targetFull, $code, $sw.Elapsed.TotalSeconds)

if ($RunSelftest) {
    & pwsh -NoProfile -File (Join-Path $targetFull 'scripts\selftest.ps1') -SkipRuntime
    exit $LASTEXITCODE
}
exit 0
