# selftest.ps1 — 项目自检（不跑模型，只查结构与数据）
# 用法： pwsh -File .\scripts\selftest.ps1 [-SkipRuntime]
# 退出码：0 全通过；1 有失败项

param([switch]$SkipRuntime)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$pass = 0; $fail = 0

function Ok([string]$m) { Write-Host ("  [ ok ] " + $m) -ForegroundColor Green; $script:pass++ }
function Bad([string]$m) { Write-Host ("  [FAIL] " + $m) -ForegroundColor Red; $script:fail++ }

Write-Host "== 1. 目录结构 =="
foreach ($d in 'docs','scripts','data','dashboard','tasks') {
    if (Test-Path (Join-Path $root $d)) { Ok "目录 $d" } else { Bad "缺目录 $d" }
}

Write-Host "== 2. 脚本语法 =="
$parserErrors = 0
Get-ChildItem (Join-Path $root 'scripts') -Recurse -Filter '*.ps1' | ForEach-Object {
    $errs = $null
    [System.Management.Automation.Language.Parser]::ParseFile($_.FullName, [ref]$null, [ref]$errs) | Out-Null
    if ($errs) { Bad ("语法错误：" + $_.Name + " -> " + ($errs[0].Message)); $parserErrors++ }
}
if ($parserErrors -eq 0) { Ok '所有 .ps1 语法通过' }

Write-Host "== 3. 运行记录 =="
$runsFile = Join-Path $root 'data\runs.jsonl'
if (-not (Test-Path $runsFile)) { Bad 'data/runs.jsonl 不存在' }
else {
    $bad = 0; $n = 0; $lastId = 0
    foreach ($line in Get-Content $runsFile) {
        if (-not $line.Trim()) { continue }
        $n++
        try {
            $r = $line | ConvertFrom-Json
            foreach ($f in 'id','ts','taskId','stage','gate') { if (-not $r.PSObject.Properties[$f]) { $bad++ } }
            if ([int]$r.id -le $lastId) { $bad++ }
            # 账本 path 不应残留未展开的环境变量占位符（历史测试目录可能已清理，文件存在性由 verify-acceptance 对验收记录校验）
            if ($r.path -and ($r.path -match '%[A-Za-z_]+%')) { $bad++ }
            $lastId = [int]$r.id
        } catch { $bad++ }
    }
    if ($bad -eq 0) { Ok "runs.jsonl 可解析（$n 条，id 递增）" } else { Bad "runs.jsonl 有 $bad 处异常" }
}

Write-Host "== 4. 最近产出过闸 =="
$gate = Join-Path $root 'scripts\check-artifact.ps1'
$runs = @()
foreach ($line in Get-Content (Join-Path $root 'data\runs.jsonl')) {
    if ($line.Trim()) { try { $runs += ($line | ConvertFrom-Json) } catch { } }
}
$final = $runs | Where-Object { $_.gate -eq 'PASS' -and $_.note -notmatch '被 #|误触发' }
foreach ($pair in @(@{s='jianji';f='06-jianji.md';r='04-jiaoben.md'}, @{s='fabu';f='07-fabu.md';r=''})) {
    $rec = $final | Where-Object { $_.stage -eq $pair.s } | Sort-Object { [int]$_.id } -Descending | Select-Object -First 1
    if (-not $rec) { Bad "账本里没有 $($pair.s) 的合格记录"; continue }
    $taskDir = Join-Path (Join-Path $root 'tasks') $rec.taskId
    $file = Join-Path $taskDir $pair.f
    if (-not (Test-Path $file)) { Bad ("{0}/{1} 不存在（记录 #{2}）" -f $rec.taskId, $pair.f, $rec.id); continue }
    $refFile = if ($pair.r) { Join-Path $taskDir $pair.r } else { '' }
    $args = @('-NoProfile','-File',$gate,'-Stage',$pair.s,'-Path',$file)
    if ($refFile -and (Test-Path $refFile)) { $args += @('-Ref',$refFile) }
    & pwsh @args *> $null
    if ($LASTEXITCODE -eq 0) { Ok ("{0}/{1} 过闸（记录 #{2}）" -f $rec.taskId, $pair.f, $rec.id) } else { Bad ("{0}/{1} 闸门未过（记录 #{2}）" -f $rec.taskId, $pair.f, $rec.id) }
}

Write-Host "== 4b. 闸门回归 fixture =="
$gateTest = Join-Path $root 'scripts\tests\test-gates.ps1'
if (Test-Path $gateTest) {
    & pwsh -NoProfile -File $gateTest *> $null
    if ($LASTEXITCODE -eq 0) { Ok '闸门 fixture 回归通过' } else { Bad '闸门 fixture 回归失败（跑 scripts\tests\test-gates.ps1 看详情）' }
} else { Write-Host '  [skip] 还没建 scripts/tests/test-gates.ps1' }

Write-Host "== 4c. 网关残留锁清理 =="
$lockTestRoot = Join-Path ([IO.Path]::GetTempPath()) ('fde-locktest-' + [guid]::NewGuid().ToString('N'))
try {
    New-Item -ItemType Directory -Path (Join-Path $lockTestRoot 'gateway.selftest.lock.reclaim') -Force | Out-Null
    Set-Content -LiteralPath (Join-Path $lockTestRoot 'gateway.selftest.lock.sqlite') -Value ''
    Set-Content -LiteralPath (Join-Path $lockTestRoot 'device-identity.selftest.lock.sqlite') -Value ''
    $lockCfgPath = Join-Path $lockTestRoot 'cfg.json'
    @{ gateway = @{ lockDir = $lockTestRoot } } | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $lockCfgPath -Encoding UTF8
    $prevFdeConfig = $env:FDE_CONFIG
    try {
        $env:FDE_CONFIG = $lockCfgPath
        . (Join-Path $root 'scripts\fde-env.ps1')
        $removedLocks = Clear-FdeGatewayLockArtifacts
        $stillGateway = (Test-Path -LiteralPath (Join-Path $lockTestRoot 'gateway.selftest.lock.reclaim')) -or (Test-Path -LiteralPath (Join-Path $lockTestRoot 'gateway.selftest.lock.sqlite'))
        $keptDevice = Test-Path -LiteralPath (Join-Path $lockTestRoot 'device-identity.selftest.lock.sqlite')
        if (-not $stillGateway -and $keptDevice) { Ok "残留锁清理通过（移除 $($removedLocks.Count) 项，保留 device-identity 锁）" }
        else { Bad '残留锁清理异常（gateway 锁未清干净或误删 device-identity 锁）' }
    } finally {
        $env:FDE_CONFIG = $prevFdeConfig
    }
} finally {
    Remove-Item -LiteralPath $lockTestRoot -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "== 4d. 跨进程互斥锁与计划任务配置 =="
try {
    . (Join-Path $root 'scripts\fde-env.ps1')
    $mxName = 'Local\FDE.SelfTest.Mutex.' + [guid]::NewGuid().ToString('N')
    $readyFile = Join-Path ([IO.Path]::GetTempPath()) ('fde-mxready-' + [guid]::NewGuid().ToString('N') + '.txt')
    $holderCode = ". '$($root -replace "'", "''")\scripts\fde-env.ps1'; `$m = Enter-FdeMutex '$mxName'; if (`$m) { Set-Content -LiteralPath '$readyFile' -Value '1' -Encoding ASCII; Start-Sleep -Seconds 3; Exit-FdeMutex `$m }"
    $holder = Start-Process -FilePath 'pwsh' -ArgumentList '-NoProfile', '-WindowStyle', 'Hidden', '-Command', $holderCode -WindowStyle Hidden -PassThru
    $swMx = [Diagnostics.Stopwatch]::StartNew()
    while (-not (Test-Path -LiteralPath $readyFile) -and $swMx.Elapsed.TotalSeconds -lt 8) { Start-Sleep -Milliseconds 200 }
    $blockedM = Enter-FdeMutex $mxName
    $blockedOk = ($null -eq $blockedM)
    if ($blockedM) { Exit-FdeMutex $blockedM }
    Wait-Process -Id $holder.Id -Timeout 10 -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $readyFile -Force -ErrorAction SilentlyContinue
    $afterM = Enter-FdeMutex $mxName
    $afterOk = ($null -ne $afterM)
    if ($afterM) { Exit-FdeMutex $afterM }
    if ($blockedOk -and $afterOk) { Ok '跨进程互斥锁：持锁期间另一进程被正确拦截，释放后可正常获取' }
    else { Bad "跨进程互斥锁异常（blockedOk=$blockedOk afterOk=$afterOk）" }
} catch { Bad "互斥锁测试异常：$($_.Exception.Message)" }

$cfgAll = Get-FdeConfig
$expectedGwVbs = Join-Path $root 'scripts\launchers\gateway.vbs'
if ($cfgAll.launchers.gatewayTask -eq 'OpenClaw Gateway' -and [int]$cfgAll.gateway.port -eq 18789 -and $cfgAll.launchers.gatewayVbs -eq $expectedGwVbs) {
    Ok "网关配置集中化（gatewayTask=$($cfgAll.launchers.gatewayTask), port=$($cfgAll.gateway.port)）"
} else { Bad 'fde.config.json launchers.gatewayTask / gateway.port 配置缺失' }

foreach ($vbs in 'watchdog.vbs','backup.vbs','verify-backup.vbs','gateway.vbs') {
    $vp = Join-Path $root ("scripts\launchers\" + $vbs)
    if (-not (Test-Path -LiteralPath $vp)) { Bad "缺少启动器 $vbs"; continue }
    $vt = [IO.File]::ReadAllText($vp)
    $hasBadWait = ($vt -match ',\s*False\s*\)')
    $hasBom = ([IO.File]::ReadAllBytes($vp)[0] -eq 0xEF)
    if (-not $hasBadWait -and -not $hasBom) { Ok "启动器 $vbs 规范通过（非假完成/无 UTF-8 BOM）" } else { Bad "启动器 $vbs 使用了 False 不等待或含 BOM" }
}
$wdTaskNow = Get-FdeGatewayTask
if ($wdTaskNow) {
    Ok "OpenClaw Gateway 计划任务已托管（State=$($wdTaskNow.State)）"
    $officialVbs = Join-Path $env:USERPROFILE '.openclaw\gateway.vbs'
    $act0 = @($wdTaskNow.Actions)[0]
    $okAction = $act0 -and (($act0.Execute -eq $officialVbs) -or ($act0.Execute -match '(?i)wscript(\.exe)?$' -and $act0.Arguments -like "*$officialVbs*"))
    if ($okAction) { Ok 'OpenClaw Gateway Action 指向官方 gateway.vbs（无临时/直拉脚本漂移）' }
    else { Bad "OpenClaw Gateway Action 偏离官方: $(if($act0){$act0.Execute + ' ' + $act0.Arguments}else{'empty'})（运行 install-scheduled-tasks.ps1 可自动纠正）" }
} else { Write-Host '  [warn] OpenClaw Gateway 计划任务当前缺失，建议运行 scripts\install-scheduled-tasks.ps1' }

$fdeWd = Get-ScheduledTask -TaskName 'FDE Watchdog' -ErrorAction SilentlyContinue
if ($fdeWd) {
    $trig0 = @($fdeWd.Triggers)[0]
    $intervalOk = ($trig0 -and $trig0.Repetition.Interval -eq 'PT5M')
    $miOk = ($fdeWd.Settings.MultipleInstances -eq 'IgnoreNew')
    $limitOk = ($fdeWd.Settings.ExecutionTimeLimit -eq 'PT10M')
    if ($intervalOk -and $miOk -and $limitOk) { Ok 'FDE Watchdog 5 分钟巡检 + IgnoreNew + 10min 超时上限配置正确' }
    else { Bad "FDE Watchdog 配置偏离预期（interval=$($trig0.Repetition.Interval), MI=$($fdeWd.Settings.MultipleInstances), limit=$($fdeWd.Settings.ExecutionTimeLimit)）" }
} else { Write-Host '  [warn] FDE Watchdog 计划任务缺失，建议运行 scripts\install-scheduled-tasks.ps1' }

Write-Host "== 5. 看板产物 =="
$idx = Join-Path $root 'dashboard\index.html'
if (Test-Path $idx) {
    $h = Get-Content $idx -Raw
    if ($h -match '__RUNS_JSON__|__ARTIFACTS_JSON__') { Bad '看板仍是未注入的模板' } else { Ok "看板已注入数据（$([math]::Round((Get-Item $idx).Length/1KB,1)) KB）" }
} else { Write-Host '  [skip] 还没生成 dashboard/index.html' }

if (-not $SkipRuntime) {
    Write-Host "== 6. 运行时 =="
    try {
        $h = Invoke-RestMethod 'http://127.0.0.1:18789/health' -TimeoutSec 12
        if ($h.ok) { Ok 'Gateway live' } else { Bad 'Gateway 返回非 ok' }
    } catch { Bad 'Gateway 未响应（可先跑 scripts/start-team.ps1）' }
    try {
        $t = Invoke-RestMethod 'http://127.0.0.1:11434/api/tags' -TimeoutSec 12
        Ok ("Ollama 可用（" + $t.models.Count + " 个模型）")
    } catch { Bad 'Ollama 未响应' }
}

Write-Host ''
Write-Host ("自检结果：通过 {0} 项，失败 {1} 项" -f $pass, $fail)
exit ([int]($fail -gt 0))
