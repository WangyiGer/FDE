# verify-acceptance.ps1 — 真实任务验收复核
# 把「02→07 每段都有最终版、过闸、有人工星级」固化成一条命令，防止后续改动悄悄退化。
#
# 用法：
#   pwsh -File scripts\verify-acceptance.ps1
#   pwsh -File scripts\verify-acceptance.ps1 -TaskId FDE-REAL-20261212-002 -SkipRuntime
# 退出码：0 全部通过；1 有失败项

param(
    [string]$TaskId = 'FDE-REAL-20261212-002',
    [switch]$SkipRuntime
)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$ffmpeg = [string](Resolve-FdeTool ffmpeg)
$taskDir = Join-Path $root "tasks\$TaskId"
$gate = Join-Path $PSScriptRoot 'check-artifact.ps1'
$tests = Join-Path $PSScriptRoot 'tests\test-gates.ps1'
$ledger = Join-Path $root 'data\runs.jsonl'
$dashboard = Join-Path $root 'dashboard\index.html'
$input = Join-Path $taskDir 'input.md'
$script:ok = 0; $script:bad = 0

function Check([string]$name, [bool]$cond, [string]$detail = '') {
    if ($cond) { Write-Host ("  [ ok ] " + $name) -ForegroundColor Green; $script:ok++ }
    else { Write-Host ("  [FAIL] " + $name + $(if ($detail) { " — $detail" } else { '' })) -ForegroundColor Red; $script:bad++ }
}

Write-Host "验收任务：$TaskId"
Write-Host ''

# 1. 六段产物齐全，且不是失败原文
Write-Host '== 1. 产物文件 =='
$files = [ordered]@{
    '02-wenan.md'    = '02 文案拆解'
    '03-cehua.md'    = '03 内容策划'
    '04-jiaoben.md'  = '04 脚本设计'
    '05-fengmain.md' = '05 封面设计'
    '06-jianji.md'   = '06 剪辑包装'
    '07-fabu.md'     = '07 发布计划'
}
foreach ($k in $files.Keys) {
    $p = Join-Path $taskDir $k
    $exists = Test-Path $p
    $isFail = $false
    if ($exists) { $isFail = ((Get-Content $p -Raw) -match '执行失败，下面不是产出') }
    Check "$($files[$k]) 存在且是成品" ($exists -and -not $isFail) $p
}

# 2. 逐段过闸（引用关系与流水线一致）
Write-Host ''
Write-Host '== 2. 结构闸门 =='
$gateCases = @(
    @{ Stage = 'wenan';    File = '02-wenan.md';    Refs = @('-Ref', $input) },
    @{ Stage = 'cehua';    File = '03-cehua.md';    Refs = @('-Ref', (Join-Path $taskDir '02-wenan.md')) },
    @{ Stage = 'jiaoben';  File = '04-jiaoben.md';  Refs = @('-Ref', (Join-Path $taskDir '03-cehua.md'), '-Ref2', (Join-Path $taskDir '02-wenan.md')) },
    @{ Stage = 'fengmain'; File = '05-fengmain.md'; Refs = @() },
    @{ Stage = 'jianji';   File = '06-jianji.md';   Refs = @('-Ref', (Join-Path $taskDir '04-jiaoben.md')) },
    @{ Stage = 'fabu';     File = '07-fabu.md';     Refs = @() }
)
foreach ($c in $gateCases) {
    $p = Join-Path $taskDir $c.File
    if (-not (Test-Path $p)) { Check "$($c.Stage) 闸门" $false '文件缺失'; continue }
    $out = & pwsh -NoProfile -File $gate -Stage $c.Stage -Path $p @($c.Refs) 2>&1
    $code = $LASTEXITCODE
    Check "$($c.Stage) 闸门 PASS" ($code -eq 0) ($out | Select-Object -Last 1)
}

# 3. 账本：每段有最终记录，过闸且人工评分 >= 3
Write-Host ''
Write-Host '== 3. 账本与人工评分 =='
$runs = @(Get-Content $ledger | Where-Object { $_.Trim() } | ForEach-Object { $_ | ConvertFrom-Json })
$stageNames = @('wenan','cehua','jiaoben','fengmain','jianji','fabu')
foreach ($s in $stageNames) {
    $cand = @($runs | Where-Object { $_.taskId -eq $TaskId -and $_.stage -eq $s })
    $final = @($cand | Where-Object { $_.note -notmatch '被 #\d+ 取代' } | Sort-Object id | Select-Object -Last 1)
    if (-not $final) { Check "$s 有最终记录" $false '账本没有该阶段记录'; continue }
    $r = $final[0]
    $resolvedP = Resolve-FdeRunPath $r.path
    $pathOk = ($resolvedP -and (Test-Path -LiteralPath $resolvedP))
    Check "$s 最终记录 #$($r.id)" ($pathOk -and $r.gate -eq 'PASS' -and [int]$r.stars -ge 3) ("gate=$($r.gate), stars=$($r.stars), path=$($r.path)")
}

# 4. 闸门回归用例
Write-Host ''
Write-Host '== 4. 闸门回归 =='
$outTests = & pwsh -NoProfile -File $tests 2>&1
Check '12 个 fixture 全过' ($LASTEXITCODE -eq 0) ($outTests | Select-Object -Last 1)

# 4b. 媒体产物
Write-Host ''
Write-Host '== 4b. 媒体产物 =='
$cover = Join-Path $taskDir '05-cover.png'
$story = Join-Path $taskDir '06-storyboard.mp4'
$voice = Join-Path $taskDir '06-storyboard-voice.mp4'
Check '封面图已生成（>10 KB）' ((Test-Path $cover) -and ((Get-Item $cover).Length -gt 10240)) $cover
Check '分镜动画已生成（>100 KB）' ((Test-Path $story) -and ((Get-Item $story).Length -gt 102400)) $story
Check '旁白分镜已生成（>100 KB）' ((Test-Path $voice) -and ((Get-Item $voice).Length -gt 102400)) $voice
$voiceProbe = if ((Test-Path $voice) -and $ffmpeg) { (& $ffmpeg -hide_banner -i $voice 2>&1 | Out-String) } else { '' }
Check '旁白分镜为 30fps' ($voiceProbe -match '30 fps') '30 fps'
$voiceSec = 0.0
$vm = [regex]::Match($voiceProbe, 'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)')
if ($vm.Success) { $voiceSec = [double]$vm.Groups[1].Value * 3600 + [double]$vm.Groups[2].Value * 60 + [double]$vm.Groups[3].Value }
Check '旁白分镜不超过 49 秒' ($voiceSec -gt 0 -and $voiceSec -le 49.0) ("{0:N2}s" -f $voiceSec)
$voiceSrt = Join-Path $taskDir '06-storyboard-voice.srt'
Check '旁白字幕已生成（>300 B）' ((Test-Path $voiceSrt) -and ((Get-Item $voiceSrt).Length -gt 300)) $voiceSrt
$pkgDir = Join-Path $taskDir 'publish'
$pkgZip = Join-Path $taskDir ("FDE_{0}_publish.zip" -f $TaskId)
Check '发布包与清单已生成' ((Test-Path (Join-Path $pkgDir 'manifest.json')) -and (Test-Path $pkgZip) -and ((Get-Item $pkgZip).Length -gt 102400)) $pkgZip
Check 'ffmpeg 可用' ([bool]($ffmpeg -and (Test-Path -LiteralPath $ffmpeg))) ([string]$ffmpeg)

# 5. 看板产物
Write-Host ''
Write-Host '== 5. 看板 =='
Check '看板已生成' (Test-Path $dashboard)
if (Test-Path $dashboard) {
    $len = (Get-Item $dashboard).Length
    Check '看板大小合理（>60 KB）' ($len -gt 60000) "$len 字节"
    $html = Get-Content $dashboard -Raw
    Check '看板包含最新记录 #74' ($html -match '"id":\s*74') ''
    Check '看板包含媒体面板' ($html -match 'id="mediaGrid"') ''
}

# 6. 运行时（可选）
if (-not $SkipRuntime) {
    Write-Host ''
    Write-Host '== 6. 运行时 =='
    try { $h = Invoke-RestMethod 'http://127.0.0.1:18789/health' -TimeoutSec 10; Check 'Gateway live' ($h.status -eq 'live') "$($h.status)" }
    catch { Check 'Gateway live' $false $_.Exception.Message }
    try { $tags = Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 10; Check 'Ollama 可用' ($tags.models.Count -ge 1) "$($tags.models.Count) 个模型" }
    catch { Check 'Ollama 可用' $false $_.Exception.Message }
}

Write-Host ''
if ($script:bad -eq 0) {
    Write-Host ("验收结果：通过 {0} 项，失败 0 项" -f $script:ok) -ForegroundColor Green
    exit 0
}
Write-Host ("验收结果：通过 {0} 项，失败 {1} 项" -f $script:ok, $script:bad) -ForegroundColor Red
exit 1
