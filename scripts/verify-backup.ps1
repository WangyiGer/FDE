# verify-backup.ps1 — 校验 D 盘项目备份与 E 盘源文件是否逐字节一致
# 用法： pwsh -NoProfile -File .\scripts\verify-backup.ps1 [-Quick] [-Sample 100]
# 逻辑：默认全量 SHA256；-Quick 只抽 100 个文件；不创建临时目录
# 退出码：0 一致；1 有缺失/差异；2 备份目录不存在

param(
    [string]$Source = (Split-Path $PSScriptRoot -Parent),
    [string]$Backup = 'D:\FDE-data\backup-current',
    [switch]$Quick,
    [int]$Sample = 100
)

$log = Join-Path (Split-Path $Backup -Parent) 'backup-verify.log'
function Write-Log([string]$m) {
    $line = "{0} {1}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $m
    Add-Content -LiteralPath $log -Value $line -Encoding UTF8
    Write-Host $line
}

if (-not (Test-Path -LiteralPath $Backup)) {
    Write-Log "FAILED: backup not found: $Backup"
    exit 2
}

$files = Get-ChildItem $Backup -Recurse -File -ErrorAction SilentlyContinue
if ($Quick) {
    $take = [math]::Min($Sample, $files.Count)
    $files = $files | Get-Random -Count $take
}

$missing = 0; $diff = 0; $checked = 0
$details = @()
foreach ($f in $files) {
    $rel = $f.FullName.Substring($Backup.Length + 1)
    $src = Join-Path $Source $rel
    if (-not (Test-Path -LiteralPath $src)) {
        $missing++
        if ($details.Count -lt 20) { $details += "missing: $rel" }
        continue
    }
    $h1 = (Get-FileHash -LiteralPath $src -Algorithm SHA256).Hash
    $h2 = (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash
    if ($h1 -ne $h2) {
        $diff++
        if ($details.Count -lt 20) { $details += "diff: $rel" }
    }
    $checked++
}

foreach ($d in $details) { Write-Log "  $d" }
$mode = if ($Quick) { "quick($($files.Count))" } else { 'full' }
if (($missing + $diff) -eq 0) {
    Write-Log ("ok: mode={0}, checked={1}, missing=0, diff=0" -f $mode, $checked)
    exit 0
}
Write-Log ("FAILED: mode={0}, checked={1}, missing={2}, diff={3}" -f $mode, $checked, $missing, $diff)
exit 1
