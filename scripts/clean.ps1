# clean.ps1 — 按保留策略清理临时文件
# 用法： pwsh -File .\scripts\clean.ps1 [-WhatIf]
# 策略：_scratch 全清；archive\logs 只留最近 2 份；archive\config-backups 只留最近 3 份。

param([switch]$WhatIf)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
$removed = 0

function Remove-Or-Say([string]$path) {
    if ($WhatIf) { Write-Host ("  [whatif] 将删除 " + $path) }
    else { Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue; Write-Host ("  已删除 " + $path) }
    $script:removed++
}

# 1. 临时目录
$scratch = Join-Path $root '_scratch'
if (Test-Path $scratch) {
    Get-ChildItem $scratch -File -Recurse | ForEach-Object { Remove-Or-Say $_.FullName }
    Get-ChildItem $scratch -Directory -Recurse | Sort-Object FullName -Descending | ForEach-Object { Remove-Item $_.FullName -Force -ErrorAction SilentlyContinue }
}

# 2. 归档日志只留最近 2 份
$logDir = Join-Path $root 'archive\logs'
if (Test-Path $logDir) {
    Get-ChildItem $logDir -File | Sort-Object LastWriteTime -Descending | Select-Object -Skip 2 | ForEach-Object { Remove-Or-Say $_.FullName }
}

# 3. 配置备份只留最近 3 份
$bkDir = Join-Path $root 'archive\config-backups'
if (Test-Path $bkDir) {
    Get-ChildItem $bkDir -File | Sort-Object LastWriteTime -Descending | Select-Object -Skip 3 | ForEach-Object { Remove-Or-Say $_.FullName }
}

Write-Host ("清理完成：{0} 个文件{1}" -f $removed, $(if ($WhatIf) { '（预演，未删除）' } else { '' }))
