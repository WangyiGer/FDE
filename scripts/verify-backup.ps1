# verify-backup.ps1 — 校验项目备份（默认 %USERPROFILE%\FDE-data\backup-current，见 scripts\fde.config.json）与源文件是否逐字节一致
# 用法： pwsh -NoProfile -File .\scripts\verify-backup.ps1 [-Quick] [-Sample 100] [-Backup <dir>] [-Log <file>]
# 逻辑：先比对文件清单（源有备份无 / 备份有源无），再逐文件 SHA256；不创建临时目录
# 退出码：0 一致；1 有缺失/多余/差异；2 备份目录不存在

param(
    [string]$Source = (Split-Path $PSScriptRoot -Parent),
    [string]$Backup = '',
    [switch]$Quick,
    [int]$Sample = 100,
    [string]$Log = ''
)

. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$defaultBackup = [string]$cfg.backup.dir
if (-not $Backup) { $Backup = $defaultBackup }
$log = if ($Log) { $Log } elseif ($Backup -eq $defaultBackup -and $cfg.backup.verifyLog) { [string]$cfg.backup.verifyLog } else { Join-Path (Split-Path $Backup -Parent) 'backup-verify.log' }
function Write-Log([string]$m) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

if (-not (Test-Path -LiteralPath $Backup)) {
    Write-Log "FAILED: backup not found: $Backup"
    exit 2
}

# 与 backup-project.ps1 的排除规则保持一致
$sourceFiles = Get-ChildItem $Source -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
        $_.FullName -notmatch '\\_scratch\\' -and
        $_.FullName -notmatch '\\archive\\logs\\' -and
        $_.FullName -notmatch '\\workspace-[^\\]+\\memory\\' -and
        $_.Name -ne 'DREAMS.md' -and
        $_.Extension -notin @('.log', '.tmp') -and
        $_.Name -notlike '~*'
    }
$backupFiles = Get-ChildItem $Backup -Recurse -File -ErrorAction SilentlyContinue |
    Where-Object {
        $_.FullName -notmatch '\\workspace-[^\\]+\\memory\\' -and
        $_.Name -ne 'DREAMS.md'
    }

$srcMap = @{}; $bakMap = @{}
foreach ($f in $sourceFiles) { $rel = $f.FullName.Substring($Source.Length + 1); $srcMap[$rel.ToLower()] = $f }
foreach ($f in $backupFiles) { $rel = $f.FullName.Substring($Backup.Length + 1); $bakMap[$rel.ToLower()] = $f }

$missingKeys = @($srcMap.Keys | Where-Object { -not $bakMap.ContainsKey($_) })
$extraKeys = @($bakMap.Keys | Where-Object { -not $srcMap.ContainsKey($_) })
$commonKeys = @($srcMap.Keys | Where-Object { $bakMap.ContainsKey($_) })
if ($Quick) {
    $take = [math]::Min($Sample, $commonKeys.Count)
    $commonKeys = @($commonKeys | Get-Random -Count $take)
}

$diff = 0; $checked = 0
$details = @()
foreach ($k in $missingKeys) { if ($details.Count -lt 20) { $details += "missingInBackup: $($srcMap[$k].FullName.Substring($Source.Length + 1))" } }
foreach ($k in $extraKeys) { if ($details.Count -lt 20) { $details += "extraInBackup: $($bakMap[$k].FullName.Substring($Backup.Length + 1))" } }
foreach ($k in $commonKeys) {
    $h1 = (Get-FileHash -LiteralPath $srcMap[$k].FullName -Algorithm SHA256).Hash
    $h2 = (Get-FileHash -LiteralPath $bakMap[$k].FullName -Algorithm SHA256).Hash
    if ($h1 -ne $h2) {
        $diff++
        if ($details.Count -lt 20) { $details += "diff: $($srcMap[$k].FullName.Substring($Source.Length + 1))" }
    }
    $checked++
}

foreach ($d in $details) { Write-Log "  $d" }
$mode = if ($Quick) { "quick($($commonKeys.Count))" } else { 'full' }
if (($missingKeys.Count + $extraKeys.Count + $diff) -eq 0) {
    Write-Log ("ok: mode={0}, source={1}, backup={2}, checked={3}, missingInBackup=0, extraInBackup=0, diff=0" -f $mode, $sourceFiles.Count, $backupFiles.Count, $checked)
    exit 0
}
Write-Log ("FAILED: mode={0}, source={1}, backup={2}, checked={3}, missingInBackup={4}, extraInBackup={5}, diff={6}" -f $mode, $sourceFiles.Count, $backupFiles.Count, $checked, $missingKeys.Count, $extraKeys.Count, $diff)
exit 1
