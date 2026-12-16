# smoke-test.ps1 — 用真实任务的 03/04 做一次“05 封面 + 06 分镜动画”冒烟测试
#
# 用法：
#   pwsh -File "D:\WangyiGer\FDE\scripts\smoke-test.ps1"
#   pwsh -File "...\smoke-test.ps1" -KeepTask     # 保留测试任务目录，便于排查
#
# 说明：
#   - 不调用模型，只走 run-task 的脚本生成路径；
#   - 用 -NoLedger 跑，断言 data/runs.jsonl 行数前后一致；
#   - 默认测完删除测试任务目录，不往项目里留垃圾；失败时保留目录并打印路径。

param(
    [string]$SourceTask = 'FDE-REAL-20261212-002',
    [switch]$Narrate,
    [switch]$KeepTask
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$runTask = Join-Path $PSScriptRoot 'run-task.ps1'
$sourceDir = Join-Path $root "tasks\$SourceTask"
$ledger = Join-Path $root 'data\runs.jsonl'

foreach ($f in '03-cehua.md', '04-jiaoben.md') {
    if (-not (Test-Path -LiteralPath (Join-Path $sourceDir $f))) { throw "源任务缺少 $f：$sourceDir" }
}
if (-not (Test-Path $runTask)) { throw "run-task.ps1 不存在：$runTask" }

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$testId = "SMOKE-MEDIA-$stamp"
$testDir = Join-Path $root "tasks\$testId"
New-Item -ItemType Directory $testDir -Force | Out-Null
foreach ($f in '03-cehua.md', '04-jiaoben.md', 'input.md') {
    $src = Join-Path $sourceDir $f
    if (Test-Path $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $testDir $f) -Force }
}

$before = if (Test-Path $ledger) { @(Get-Content $ledger).Count } else { 0 }
$ok = $false
try {
    Write-Host "冒烟任务：$testId（源 $SourceTask）"
    $runArgs = @('-NoProfile', '-File', $runTask, '-TaskId', $testId, '-Stages', 'fengmain,jianji', '-NoLedger', '-NoWait')
    if ($Narrate) { $runArgs += '-Narrate' }
    $out = & pwsh @runArgs 2>&1
    $code = $LASTEXITCODE
    if ($code -ne 0) {
        $out | Select-Object -Last 30 | ForEach-Object { Write-Host $_ }
        throw "run-task 退出码 $code"
    }

    $cover = Join-Path $testDir '05-cover.png'
    $storyName = if ($Narrate) { '06-storyboard-voice.mp4' } else { '06-storyboard.mp4' }
    $story = Join-Path $testDir $storyName
    $f05 = Join-Path $testDir '05-fengmain.md'
    $f06 = Join-Path $testDir '06-jianji.md'
    $checks = @(
        @{ Name = '05 封面文案'; Path = $f05; Min = 100 },
        @{ Name = '05 封面图'; Path = $cover; Min = 10240 },
        @{ Name = '06 剪辑清单'; Path = $f06; Min = 100 },
        @{ Name = '06 分镜动画'; Path = $story; Min = 102400 }
    )
    foreach ($c in $checks) {
        if (-not (Test-Path -LiteralPath $c.Path)) { throw "缺少 $($c.Name)：$($c.Path)" }
        $len = (Get-Item -LiteralPath $c.Path).Length
        if ($len -lt $c.Min) { throw "$($c.Name) 太小：$len 字节（期望 >= $($c.Min)）" }
        Write-Host ("  [ ok ] {0}（{1:N1} KB）" -f $c.Name, ($len / 1KB))
    }

    $after = if (Test-Path $ledger) { @(Get-Content $ledger).Count } else { 0 }
    if ($after -ne $before) { throw "账本行数变了：$before -> $after（-NoLedger 没生效）" }
    Write-Host ("  [ ok ] 账本未写入（{0} 条）" -f $after)

    $ok = $true
    Write-Host '冒烟测试通过。'
} finally {
    if ($ok -and -not $KeepTask) {
        Remove-Item -LiteralPath $testDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host '测试任务目录已清理。'
    } elseif (-not $ok) {
        Write-Host "测试失败，目录保留：$testDir"
    } elseif ($KeepTask) {
        Write-Host "测试任务目录保留：$testDir"
    }
}
