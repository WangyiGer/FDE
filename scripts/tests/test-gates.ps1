# 结构闸门回归测试：每个 fixture 都有期望结果，跑完不一致就红
# 用法：pwsh -NoProfile -File scripts\tests\test-gates.ps1
$ErrorHost = $Host
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$gate = Join-Path $root 'scripts\check-artifact.ps1'
$fx = Join-Path $PSScriptRoot 'fixtures'
$bad = 0

function Run-Case([string]$name, [string]$stage, [string]$file, [string]$ref, [int]$expect) {
    $p = @('-NoProfile', '-File', $gate, '-Stage', $stage, '-Path', $file)
    if ($ref) { $p += @('-Ref', $ref) }
    & pwsh @p *> $null
    $code = $LASTEXITCODE
    if ($code -eq $expect) { Write-Host ("[ ok ] {0}（退出码 {1}）" -f $name, $code) -ForegroundColor Green }
    else { Write-Host ("[FAIL] {0}：期望退出码 {1}，实际 {2}" -f $name, $expect, $code) -ForegroundColor Red; $script:bad++ }
}

Run-Case '04 合规分镜应通过' 'jiaoben' (Join-Path $fx '04-good.md') (Join-Path $fx '03-ref.md') 0
Run-Case '04 自编导流应拦下' 'jiaoben' (Join-Path $fx '04-bad-cta.md') (Join-Path $fx '03-ref.md') 1
Run-Case '04 总时长严重偏离上游预估应拦下' 'jiaoben' (Join-Path $fx '04-bad-duration.md') (Join-Path $fx '03-ref.md') 1
Run-Case '03 缺来源标注应拦下' 'cehua' (Join-Path $fx '03-bad-nosource.md') '' 1
Run-Case '03 有来源标注应通过' 'cehua' (Join-Path $fx '03-ref.md') '' 0
Run-Case '02 没拆到结尾应拦下' 'wenan' (Join-Path $fx '02-bad-tail.md') (Join-Path $fx '02-source.md') 1
Run-Case '02 覆盖结尾应通过' 'wenan' (Join-Path $fx '02-good-coverage.md') (Join-Path $fx '02-source.md') 0
Run-Case '03 预估时长与提纲不一致应拦下' 'cehua' (Join-Path $fx '03-dur-mismatch.md') '' 1
Run-Case '05 诱导标题应拦下' 'fengmain' (Join-Path $fx '05-bad-title.md') '' 1
Run-Case '05 正常标题应通过' 'fengmain' (Join-Path $fx '05-good.md') '' 0
Run-Case '07 诱导标题应拦下' 'fabu' (Join-Path $fx '07-bad-title.md') '' 1
Run-Case '07 正常标题应通过' 'fabu' (Join-Path $fx '07-good.md') '' 0

if ($bad -gt 0) { Write-Host "回归失败 $bad 项" -ForegroundColor Red; exit 1 }
Write-Host '回归全部通过' -ForegroundColor Green
exit 0
