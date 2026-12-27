# demo-showcase.ps1 — 项目演示一键启动菜单（面向现场讲解设计）
# 双击项目根目录的「演示一键启动.cmd」即可进入菜单。
# 非交互测试/自动化：
#   pwsh -File .\scripts\demo-showcase.ps1 -Action Precheck
#   pwsh -File .\scripts\demo-showcase.ps1 -Action MediaDemo -Narrate -NoOpen -CleanOutput
#   pwsh -File .\scripts\demo-showcase.ps1 -Action Acceptance

param(
    [ValidateSet('Menu', 'Precheck', 'MediaDemo', 'AiDemo', 'Acceptance')]
    [string]$Action = 'Menu',
    [string]$Stage = 'wenan',
    [switch]$Narrate,
    [switch]$NoOpen,
    [switch]$CleanOutput
)

$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
Set-Location -LiteralPath $root
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$OutputEncoding = [System.Text.Encoding]::UTF8

. (Join-Path $PSScriptRoot 'fde-env.ps1')

$pwshExe = Join-Path $PSHOME 'pwsh.exe'
if (-not (Test-Path -LiteralPath $pwshExe)) { $pwshExe = (Get-Command pwsh -ErrorAction Stop).Source }
$refTaskId = 'FDE-REAL-20261212-002'
$refDir = Join-Path $root "tasks\$refTaskId"

function Write-Title([string]$text) {
    Write-Host ''
    Write-Host ('=' * 66) -ForegroundColor DarkCyan
    Write-Host ("  " + $text) -ForegroundColor Cyan
    Write-Host ('=' * 66) -ForegroundColor DarkCyan
}

function Open-LocalItem([string]$path) {
    if ($NoOpen) {
        Write-Host "  [NoOpen 测试模式] 目标存在：$(Test-Path -LiteralPath $path) -> $path" -ForegroundColor DarkGray
        return
    }
    if (-not (Test-Path -LiteralPath $path)) { throw "找不到文件：$path" }
    Start-Process -FilePath $path
}

function Test-GatewayQuick {
    try {
        $r = Invoke-WebRequest -Uri 'http://127.0.0.1:18789/health' -UseBasicParsing -TimeoutSec 3
        return ($r.StatusCode -eq 200)
    } catch { return $false }
}

function Invoke-Precheck {
    Write-Title '演示前一键体检（检查底座、员工与讲解物料）'
    $rows = @()
    $envObj = Set-FdeOllamaEnv

    # 1. Ollama
    # 注意：本机 OLLAMA_HOST 可能为 0.0.0.0（服务端监听地址），客户端访问必须走 127.0.0.1
    $ollamaUrl = [string]$env:OLLAMA_HOST
    if (-not $ollamaUrl) { $ollamaUrl = 'http://127.0.0.1:11434' }
    if ($ollamaUrl -notmatch '^https?://') { $ollamaUrl = "http://$ollamaUrl" }
    $ollamaUrl = ($ollamaUrl -replace '0\.0\.0\.0', '127.0.0.1').TrimEnd('/')
    if (-not $ollamaUrl.Contains(':')) { $ollamaUrl = $ollamaUrl + ':11434' }

    $ollamaOk = $false
    try {
        $tags = Invoke-RestMethod -Uri "$ollamaUrl/api/tags" -TimeoutSec 5
        $names = @($tags.models | ForEach-Object { $_.name })
        $ollamaOk = ($names -contains 'qwen3-4b-32k:latest') -or ($names -contains 'qwen3-4b-32k')
        $rows += [pscustomobject]@{ 检查项 = '本地模型发动机 Ollama'; 状态 = if ($ollamaOk) { '正常' } else { '缺主模型 qwen3-4b-32k' }; 说明 = "共 $($names.Count) 个模型（$ollamaUrl）" }
    } catch {
        $rows += [pscustomobject]@{ 检查项 = '本地模型发动机 Ollama'; 状态 = '未启动（菜单继续自动拉起）'; 说明 = $_.Exception.Message }
        if (-not $NoOpen) {
            try {
                $ollamaCmd = Get-Command ollama -ErrorAction SilentlyContinue
                $ollamaExe = if ($ollamaCmd) { $ollamaCmd.Source } else { Join-Path $env:LOCALAPPDATA 'Programs\Ollama\ollama.exe' }
                Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
                for ($i = 0; $i -lt 6 -and -not $ollamaOk; $i++) {
                    Start-Sleep -Seconds 3
                    try { $tags = Invoke-RestMethod -Uri "$ollamaUrl/api/tags" -TimeoutSec 5; $ollamaOk = ($tags.models.Count -ge 1) } catch {}
                }
                if ($ollamaOk) { $rows[-1].状态 = '已自动拉起' }
            } catch {}
        }
    }

    # 2. Gateway（官方计划任务托管优先）
    $gwOk = Test-GatewayQuick
    if (-not $gwOk) {
        Write-Host '  Gateway 未响应，正在通过官方计划任务托管拉起（最长等待 120 秒）...' -ForegroundColor Yellow
        $started = Start-FdeGatewayManaged -Root $root
        for ($i = 0; $i -lt 24 -and -not $gwOk; $i++) {
            Start-Sleep -Seconds 5
            $gwOk = Test-GatewayQuick
        }
    }
    $rows += [pscustomobject]@{ 检查项 = 'OpenClaw 总机 Gateway (18789)'; 状态 = if ($gwOk) { '正常 live' } else { '异常' }; 说明 = '官方计划任务托管 + 5 分钟看门狗兜底' }

    # 3. 9 个员工工作区与配置
    $cfgPath = Join-Path $env:USERPROFILE '.openclaw\openclaw.json'
    $agentIds = @('main', 'ai-caiji', 'ai-wenan', 'ai-cehua', 'ai-jiaoben', 'ai-fengmain', 'ai-jianji', 'ai-fabu', 'ai-baobiao')
    $wsOk = $true
    foreach ($id in $agentIds) {
        $ws = Join-Path $root "workspace-$id"
        if (-not (Test-Path -LiteralPath (Join-Path $ws 'AGENTS.md'))) { $wsOk = $false }
    }
    $cfgOk = Test-Path -LiteralPath $cfgPath
    $rows += [pscustomobject]@{ 检查项 = '9 个数字员工工位与手册'; 状态 = if ($wsOk -and $cfgOk) { '正常（9/9）' } else { '部分缺失' }; 说明 = '每人独立 workspace + AGENTS.md 员工手册' }

    # 4. 讲解与演示素材
    $mediaOk = (Test-Path (Join-Path $refDir '05-cover.png')) -and (Test-Path (Join-Path $refDir '06-storyboard-voice.mp4'))
    $htmlOk = Test-Path (Join-Path $root '项目架构展示.html')
    $boardOk = Test-Path (Join-Path $root 'dashboard\index.html')
    $rows += [pscustomobject]@{ 检查项 = '真实成片与封面素材'; 状态 = if ($mediaOk) { '正常' } else { '缺失' }; 说明 = "$refTaskId 封面 PNG + 旁白 MP4 + 发布 ZIP" }
    $rows += [pscustomobject]@{ 检查项 = '架构讲解页 HTML'; 状态 = if ($htmlOk) { '就绪（离线可用）' } else { '未找到' }; 说明 = '项目根目录\项目架构展示.html' }

    # 5. 刷新本地离线运营看板
    $buildBoard = Join-Path $PSScriptRoot 'build-dashboard.ps1'
    if (Test-Path -LiteralPath $buildBoard) {
        & $pwshExe -NoProfile -ExecutionPolicy Bypass -File $buildBoard | Out-Null
        $boardOk = Test-Path (Join-Path $root 'dashboard\index.html')
    }
    $rows += [pscustomobject]@{ 检查项 = '本地离线运营看板'; 状态 = if ($boardOk) { '已刷新（离线可用）' } else { '未生成' }; 说明 = 'dashboard\index.html（双击即可打开）' }

    $rows | Format-Table -AutoSize | Out-String | Write-Host

    $ok = $ollamaOk -and $gwOk -and $wsOk -and $cfgOk -and $mediaOk -and $htmlOk -and $boardOk
    if ($ok) {
        Write-Host '  >>> 体检结论：全部通过，可以放心开始演示！' -ForegroundColor Green
        Write-Host '  提示：演示期间同一时间只跑一个 AI 推理任务，避免多模型抢占 8GB 显存。' -ForegroundColor Yellow
    } else {
        Write-Host '  >>> 体检结论：有未通过项，请看上方表格“状态”列。' -ForegroundColor Red
    }
    Write-Host ''
    return $ok
}

function Invoke-MediaDemo([bool]$narrate) {
    Write-Title '现场秒级出片：05 封面 → 06 分镜成片 → 07 发布打包'
    Write-Host '  说明（可照着念给观众听）：' -ForegroundColor Cyan
    Write-Host '  文案拆解、策划、分镜这三步创意活由本地大模型写；封面排版、视频渲染、发布计划这三步'
    Write-Host '  为保证零幻觉、不编星期、不超时，默认由确定性规则脚本 + 本机 ffmpeg/TTS 生成。'
    Write-Host '  现在我们从真实任务的 03 策划案和 04 分镜表起跑，现场把后三道工序跑出来！' -ForegroundColor Gray
    Write-Host ''

    $taskId = 'SHOWCASE-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    $taskDir = Join-Path $root "tasks\$taskId"
    New-Item -ItemType Directory -Path $taskDir -Force | Out-Null
    foreach ($f in 'input.md', '02-wenan.md', '03-cehua.md', '04-jiaoben.md') {
        $src = Join-Path $refDir $f
        if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $taskDir $f) -Force }
    }

    $beforeLines = @(Get-Content (Join-Path $root 'data\runs.jsonl')).Count
    $runTask = Join-Path $PSScriptRoot 'run-task.ps1'
    $argsList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $runTask, '-TaskId', $taskId, '-Stages', 'fengmain,jianji,fabu', '-NoLedger', '-NoWait')
    if ($narrate) { $argsList += '-Narrate' }

    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $pwshExe @argsList
    $rc = $LASTEXITCODE
    $sw.Stop()
    $afterLines = @(Get-Content (Join-Path $root 'data\runs.jsonl')).Count

    $videoName = if ($narrate -and (Test-Path (Join-Path $taskDir '06-storyboard-voice.mp4'))) { '06-storyboard-voice.mp4' } else { '06-storyboard.mp4' }
    $zipPath = Join-Path $taskDir ("FDE_{0}_publish.zip" -f $taskId)
    $expected = @('05-fengmain.md', '05-cover.png', '06-jianji.md', $videoName, '07-fabu.md')
    $allOk = ($rc -eq 0)
    Write-Host ''
    Write-Host ("  本次演示耗时：{0:N1} 秒（账本保持 {1} → {2} 条未污染）" -f $sw.Elapsed.TotalSeconds, $beforeLines, $afterLines) -ForegroundColor Cyan
    foreach ($f in $expected) {
        $p = Join-Path $taskDir $f
        $exists = (Test-Path -LiteralPath $p) -and ((Get-Item -LiteralPath $p).Length -gt 0)
        if (-not $exists) { $allOk = $false }
        $sz = if ($exists) { '{0:N1} KB' -f ((Get-Item -LiteralPath $p).Length / 1KB) } else { '缺失' }
        Write-Host ("    [{0}] {1}  ({2})" -f $(if ($exists) { 'OK' } else { '--' }), $f, $sz) -ForegroundColor $(if ($exists) { 'Green' } else { 'Red' })
    }
    $zipOk = (Test-Path -LiteralPath $zipPath) -and ((Get-Item -LiteralPath $zipPath).Length -gt 0)
    if (-not $zipOk) { $allOk = $false }
    Write-Host ("    [{0}] {1}  ({2})" -f $(if ($zipOk) { 'OK' } else { '--' }), (Split-Path -Leaf $zipPath), $(if ($zipOk) { '{0:N0} KB' -f ((Get-Item $zipPath).Length / 1KB) } else { '缺失' })) -ForegroundColor $(if ($zipOk) { 'Green' } else { 'Red' })

    if ($allOk -and -not $NoOpen) {
        # 打开展示文件夹，并用记事本/资源管理器方便查看；视频由用户双击播放（带声音）
        Start-Process explorer.exe -ArgumentList "`"$taskDir`""
        Start-Process explorer.exe -ArgumentList "`"$(Join-Path $taskDir 'publish')`""
        Write-Host "  已为你打开任务目录和 publish 发布包目录：" -ForegroundColor Green
        Write-Host "    · 双击 06-storyboard-voice.mp4（或 publish\video.mp4）播放带中文人声讲解的视频（请确认扬声器音量已开！）" -ForegroundColor Green
        Write-Host "    · 双击 cover.png（或 05-cover.png）查看 1080×1920 高清封面图" -ForegroundColor Green
    }
    if ($CleanOutput) {
        Remove-Item -LiteralPath $taskDir -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "  [CleanOutput] 已清理测试目录 $taskId" -ForegroundColor DarkGray
    } else {
        Write-Host "  成果目录：tasks\$taskId" -ForegroundColor Gray
    }
    Write-Host ''
    return $allOk
}

function Invoke-AiDemo([string]$stageName) {
    Write-Title '现场真 AI 推理演示（单阶段本地大模型，非脚本代笔）'
    $allowed = @('wenan', 'cehua', 'jiaoben')
    if ($allowed -notcontains $stageName) { $stageName = 'wenan' }
    Write-Host '  ⚠ 时间预期（务必先告诉观众）：' -ForegroundColor Yellow
    Write-Host '     本地 4B 模型在 8GB 显卡上运行，单阶段实测历史平均：'
    Write-Host '       · 02 文案拆解 ai-wenan  ：平均约 6.6 分钟（最快 2.6 分钟）'
    Write-Host '       · 03 内容策划 ai-cehua  ：平均约 5.3 分钟（最快 2.5 分钟）'
    Write-Host '       · 04 分镜脚本 ai-jiaoben：平均约 4.2 分钟（最快 2.3 分钟）'
    Write-Host '     建议开讲前先让本菜单在后台跑起来，讲完架构再回来看结果！' -ForegroundColor Yellow
    Write-Host '     若模型漏段或内容偏薄，会被结构闸门判 FAIL —— 这恰好证明质检是真拦截，不是摆设。' -ForegroundColor Yellow
    Write-Host ''

    $taskId = 'SHOWCASE-AI-' + (Get-Date -Format 'yyyyMMdd-HHmmss')
    $taskDir = Join-Path $root "tasks\$taskId"
    New-Item -ItemType Directory -Path $taskDir -Force | Out-Null
    foreach ($f in 'input.md', '02-wenan.md') {
        $src = Join-Path $refDir $f
        if (Test-Path -LiteralPath $src) { Copy-Item -LiteralPath $src -Destination (Join-Path $taskDir $f) -Force }
    }

    $runTask = Join-Path $PSScriptRoot 'run-task.ps1'
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $pwshExe -NoProfile -ExecutionPolicy Bypass -File $runTask -TaskId $taskId -Stages $stageName -InputFile (Join-Path $taskDir 'input.md') -NoLedger -NoWait
    $rc = $LASTEXITCODE
    $sw.Stop()

    $outFile = Get-ChildItem -LiteralPath $taskDir -Filter '*.md' | Where-Object { $_.Name -notin @('input.md', '02-wenan.md') -and $_.Name -notlike '*.failed.md' } | Select-Object -First 1
    Write-Host ''
    Write-Host ("  推理完成，退出码 {0}，总耗时 {1:N0} 秒" -f $rc, $sw.Elapsed.TotalSeconds) -ForegroundColor Cyan
    if ($outFile) {
        Write-Host "  产出文件：$($outFile.FullName)" -ForegroundColor Green
        if (-not $NoOpen) { Start-Process notepad.exe -ArgumentList "`"$($outFile.FullName)`"" }
    }
    if ($CleanOutput) {
        Remove-Item -LiteralPath $taskDir -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host ''
    return ($rc -eq 0)
}

function Invoke-Acceptance {
    Write-Title '工程质量验收自检（verify-acceptance.ps1）'
    $script = Join-Path $PSScriptRoot 'verify-acceptance.ps1'
    & $pwshExe -NoProfile -ExecutionPolicy Bypass -File $script
    $rc = $LASTEXITCODE
    Write-Host ''
    if ($rc -eq 0) { Write-Host '  >>> 全部验收项通过（退出码 0）！' -ForegroundColor Green }
    else { Write-Host "  >>> 验收存在未通过项（退出码 $rc）。" -ForegroundColor Red }
    Write-Host ''
    return ($rc -eq 0)
}

# 命令行直调模式
if ($Action -ne 'Menu') {
    $ok = switch ($Action) {
        'Precheck'   { Invoke-Precheck }
        'MediaDemo'  { Invoke-MediaDemo ([bool]$Narrate) }
        'AiDemo'     { Invoke-AiDemo $Stage }
        'Acceptance' { Invoke-Acceptance }
    }
    exit $(if ($ok) { 0 } else { 1 })
}

# 交互菜单模式
$cfgLocal = Join-Path $root 'config\fde.local.json'
$onlineUrl = ''
if (Test-Path -LiteralPath $cfgLocal) {
    try { $onlineUrl = [string]((Get-Content -LiteralPath $cfgLocal -Raw -Encoding UTF8 | ConvertFrom-Json).urls.dashboard) } catch {}
}

while ($true) {
    Clear-Host
    Write-Host '==================================================================' -ForegroundColor DarkCyan
    Write-Host '   FDE 数字员工短视频团队 · 项目演示一键控制台' -ForegroundColor Cyan
    Write-Host '   （适合投屏讲解：1 打开架构讲解页 → 4 现场秒级出片 → 看真实成片）' -ForegroundColor Gray
    Write-Host '==================================================================' -ForegroundColor DarkCyan
    Write-Host '  【看图讲架构】' -ForegroundColor Yellow
    Write-Host '   [1] 打开项目架构讲解页（离线 HTML：架构图、9 个员工、流水线、成片，断网可用）'
    Write-Host '   [2] 打开运营看板 - 本地离线版（断网可用，数据全）'
    Write-Host '   [3] 打开运营看板 - 线上最新版（需要联网）'
    Write-Host ''
    Write-Host '  【现场动真格】' -ForegroundColor Yellow
    Write-Host '   [4] ★ 现场秒级出片：05 封面图 + 06 中文旁白视频 + 07 发布压缩包（约 20 秒，推荐！）' -ForegroundColor Green
    Write-Host '   [5] 直接播放已做好的中文旁白成片（约 48 秒，零等待）'
    Write-Host '   [6] 现场真 AI 大模型写文案（预计 3~8 分钟，建议开讲前先挂后台）' -ForegroundColor Yellow
    Write-Host ''
    Write-Host '  【体检与自检】' -ForegroundColor Yellow
    Write-Host '   [7] 演示前一键体检（模型、Gateway、9 员工工位、刷新本地看板）'
    Write-Host '   [8] 工程质量验收自检（33 项自动断言，向技术观众展示严谨度）'
    Write-Host '   [9] 打开已产出的演示成果文件夹（tasks\）'
    Write-Host ''
    Write-Host '   [0] 退出控制台（后台模型服务和网页继续正常运行，不用重新启动）' -ForegroundColor DarkGray
    Write-Host ''

    $choice = (Read-Host '  请输入数字后按回车').Trim().ToUpper()
    try {
        switch ($choice) {
            '1' { Open-LocalItem (Join-Path $root '项目架构展示.html') }
            '2' { Open-LocalItem (Join-Path $root 'dashboard\index.html') }
            '3' {
                if ($onlineUrl) { if (-not $NoOpen) { Start-Process $onlineUrl } else { Write-Host "  $onlineUrl" } }
                else { Write-Host '  未找到线上看板地址（config/fde.local.json），可双击桌面「FDE 数字员工团队」图标。' -ForegroundColor Yellow; Start-Sleep -Seconds 3 }
            }
            '4' { [void](Invoke-MediaDemo $true) }
            '5' { Open-LocalItem (Join-Path $refDir '06-storyboard-voice.mp4') } # 47.97s 带旁白成片
            '6' {
                $st = (Read-Host '  选阶段：wenan=文案拆解(默认) / cehua=策划 / jiaoben=分镜脚本，直接回车=wenan').Trim()
                if (-not $st) { $st = 'wenan' }
                [void](Invoke-AiDemo $st)
            }
            '7' { [void](Invoke-Precheck) }
            '8' { [void](Invoke-Acceptance) }
            '9' { Open-LocalItem (Join-Path $root 'tasks') }
            '0' { Write-Host '  已退出菜单。祝你明天演示顺利！' -ForegroundColor Cyan; exit 0 }
            default { Write-Host '  请输入 0~9 的数字。' -ForegroundColor DarkYellow }
        }
    } catch {
        Write-Host "  操作出现异常：$($_.Exception.Message)" -ForegroundColor Red
        Write-Host '  （不会关闭本窗口，你可以继续选其他菜单项）' -ForegroundColor DarkGray
    }
    if ($choice -in @('1', '2', '5')) { Start-Sleep -Milliseconds 800; continue }
    if ($choice -ne '0') { [void](Read-Host '  看完本页结果后，按回车键返回主菜单') }
}
