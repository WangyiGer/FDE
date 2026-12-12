# rate-run.ps1 — 运行记录查看 / 人工评分 / 周报聚合
# 用法：
#   pwsh -File rate-run.ps1 -Action list
#   pwsh -File rate-run.ps1 -Action rate -Id 3 -Stars 2 -Note "标题偏离交付工程师"
#   pwsh -File rate-run.ps1 -Action memo
#   pwsh -File rate-run.ps1 -Action backfill            # 把已有 tasks 目录里的产出补录进 runs.jsonl

param(
    [Parameter(Mandatory = $true)][ValidateSet('list','rate','memo','backfill')][string]$Action,
    [int]$Id,
    [ValidateRange(1,5)][int]$Stars,
    [string]$Note = ''
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'runlog.ps1')

$root = Split-Path $PSScriptRoot -Parent
$stageOrder = @('caiji','wenan','cehua','jiaoben','fengmain','jianji','fabu','baobiao')

function Get-StageFromFile([string]$name) {
    if ($name -match '^\d\d-([a-z]+)\.md$') { return $Matches[1] }
    return $null
}

switch ($Action) {

    'backfill' {
        $existing = Get-RunRecords
        $known = @{}
        foreach ($r in $existing) { $known["$($r.taskId)|$($r.stage)"] = $true }
        $added = 0
        foreach ($taskDir in Get-ChildItem (Join-Path $root 'tasks') -Directory) {
            foreach ($f in Get-ChildItem $taskDir.FullName -Filter '*.md' -File) {
                $stage = Get-StageFromFile $f.Name
                if (-not $stage) { continue }
                if ($known.ContainsKey("$($taskDir.Name)|$stage")) { continue }
                $head = (Get-Content $f.FullName -TotalCount 6) -join "`n"
                $model = if ($head -match '模型\s+([^\s]+)') { $Matches[1] } else { 'n/a' }
                $secs = if ($head -match '耗时\s+(\d+)s') { [int]$Matches[1] } else { 0 }
                if ($head -match '执行失败') { continue }
                $riskFile = [IO.Path]::ChangeExtension($f.FullName, '.risk.txt')
                $risks = if (Test-Path $riskFile) { (Get-Content $riskFile).Count } else { 0 }
                $gate = 'n/a'
                $gateScript = Join-Path $PSScriptRoot 'check-artifact.ps1'
                if (Test-Path $gateScript) {
                    pwsh -NoProfile -File $gateScript -Stage $stage -Path $f.FullName *> $null
                    $gate = if ($LASTEXITCODE -eq 0) { 'PASS' } else { 'FAIL' }
                }
                $newId = Add-RunRecord -TaskId $taskDir.Name -Stage $stage -Agent "ai-$stage" -Model $model -Seconds $secs -Bytes $f.Length -Risks $risks -Gate $gate -Path $f.FullName
                Write-Host ("补录 #{0} {1} / {2} gate={3}" -f $newId, $taskDir.Name, $stage, $gate)
                $added++
            }
        }
        Write-Host "补录完成：$added 条"
    }

    'list' {
        $records = Get-RunRecords
        if ($records.Count -eq 0) { Write-Host '还没有运行记录，先跑 run-task.ps1 或 -Action backfill'; break }
        $unrated = @($records | Where-Object { $null -eq $_.stars })
        Write-Host ("共 {0} 条记录，未评分 {1} 条：" -f $records.Count, $unrated.Count)
        $unrated | Select-Object @{n='#';e={$_.id}}, @{n='时间';e={$_.ts}}, @{n='任务';e={$_.taskId}}, stage, gate, @{n='字节';e={$_.bytes}}, risks |
            Format-Table -AutoSize
    }

    'rate' {
        if (-not $Id) { Write-Host '用法：-Action rate -Id <编号> -Stars 1-5 [-Note "..."]'; break }
        Set-RunRating -Id $Id -Stars $Stars -Note $Note
        $r = (Get-RunRecords | Where-Object { $_.id -eq $Id })
        Write-Host ("已评分 #{0}：{1}★ {2}（{3}/{4}）" -f $r.id, $Stars, $Note, $r.taskId, $r.stage)
    }

    'memo' {
        $records = Get-RunRecords
        if ($records.Count -eq 0) { Write-Host '还没有运行记录'; break }
        Write-Host '=== 按阶段聚合 ==='
        $rows = foreach ($s in $stageOrder) {
            $rs = @($records | Where-Object { $_.stage -eq $s })
            if ($rs.Count -eq 0) { continue }
            $rated = @($rs | Where-Object { $null -ne $_.stars })
            $avg = if ($rated.Count -gt 0) { [math]::Round((($rated | Measure-Object -Property stars -Average).Average), 1) } else { $null }
            $gatePass = @($rs | Where-Object { $_.gate -eq 'PASS' }).Count
            [pscustomobject]@{
                阶段    = $s
                次数    = $rs.Count
                已评    = $rated.Count
                均分    = if ($avg) { $avg } else { '—' }
                闸门通过 = "$gatePass/$($rs.Count)"
                风险命中 = @($rs | Where-Object { $_.risks -gt 0 }).Count
                均耗时s = [int](($rs | Measure-Object -Property seconds -Average).Average)
            }
        }
        $rows | Format-Table -AutoSize

        Write-Host '=== 低于 3.0 星（需要整改）==='
        $bad = @($records | Where-Object { $null -ne $_.stars -and $_.stars -lt 3 })
        if ($bad.Count -eq 0) { Write-Host '无' } else {
            $bad | Select-Object @{n='#';e={$_.id}}, @{n='星';e={$_.stars}}, stage, @{n='备注';e={$_.note}}, @{n='任务';e={$_.taskId}} | Format-Table -AutoSize
        }

        Write-Host '=== 待评分 ==='
        $un = @($records | Where-Object { $null -eq $_.stars })
        if ($un.Count -eq 0) { Write-Host '无' } else {
            $un | Select-Object @{n='#';e={$_.id}}, stage, gate, @{n='任务';e={$_.taskId}} | Format-Table -AutoSize
        }
    }
}
