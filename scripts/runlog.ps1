# runlog.ps1 — 运行记录与评分的公共函数（被 run-task.ps1 / rate-run.ps1 引用）
# 思路参考 yumik20/multi-agent-orchestration：每次运行都落 runs.jsonl，
# 质量不靠模型自评，靠人工 1-5 星，周报按阶段聚合。

$script:ProjectRoot = Split-Path $PSScriptRoot -Parent
$script:RunLogPath = Join-Path $script:ProjectRoot 'data\runs.jsonl'

function Get-RunRecords {
    if (-not (Test-Path $script:RunLogPath)) { return @() }
    $out = @()
    foreach ($line in Get-Content $script:RunLogPath) {
        if (-not $line.Trim()) { continue }
        try { $out += ($line | ConvertFrom-Json) } catch { }
    }
    return $out
}

function Add-RunRecord {
    param(
        [string]$TaskId, [string]$Stage, [string]$Agent, [string]$Model,
        [int]$Seconds, [int]$Bytes, [int]$Risks, [string]$Gate, [string]$Path
    )
    $records = Get-RunRecords
    $nextId = 1
    if ($records.Count -gt 0) { $nextId = ([int]($records | Measure-Object -Property id -Maximum).Maximum) + 1 }
    # 项目根内的产物统一存仓库相对路径（如 tasks/<id>/02-wenan.md），避免把本机绝对路径写进入库账本
    $storedPath = $Path
    if ($Path) {
        try {
            $fullP = [IO.Path]::GetFullPath($Path)
            $rootFull = [IO.Path]::GetFullPath($script:ProjectRoot).TrimEnd('\') + '\'
            if ($fullP.StartsWith($rootFull, [StringComparison]::OrdinalIgnoreCase)) {
                $storedPath = ([IO.Path]::GetRelativePath($script:ProjectRoot, $fullP) -replace '\\', '/')
            }
        } catch { }
    }
    $rec = [ordered]@{
        id       = $nextId
        ts       = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        taskId   = $TaskId
        stage    = $Stage
        agent    = $Agent
        model    = $Model
        seconds  = $Seconds
        bytes    = $Bytes
        risks    = $Risks
        gate     = $Gate
        path     = $storedPath
        stars    = $null
        note     = ''
        ratedAt  = $null
    }
    $json = ($rec | ConvertTo-Json -Compress)
    Add-Content -LiteralPath $script:RunLogPath -Value $json -Encoding utf8
    return $nextId
}

function Set-RunRating {
    param([int]$Id, [int]$Stars, [string]$Note = '')
    if ($Stars -lt 1 -or $Stars -gt 5) { throw '星级只能是 1-5' }
    $records = Get-RunRecords
    $found = $records | Where-Object { $_.id -eq $Id }
    if (-not $found) { throw "没有 id=$Id 的运行记录" }
    foreach ($r in $records) {
        if ($r.id -eq $Id) {
            $r.stars = $Stars
            $r.note = $Note
            $r.ratedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
        }
    }
    $lines = $records | ForEach-Object { $_ | ConvertTo-Json -Compress }
    [IO.File]::WriteAllLines($script:RunLogPath, $lines, (New-Object System.Text.UTF8Encoding($false)))
}
