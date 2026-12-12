# 启动团队（FDE AI 短视频获客数字员工团队）
# 一键把运行前置条件拉齐：Ollama -> OpenClaw Gateway -> 健康检查 -> 列出 9 个 Agent
# 用法： pwsh -File "D:\FDE-data\root\scripts\start-team.ps1"
# 可重复执行，已经在跑的不会重复拉起。

$ErrorActionPreference = 'Continue'
$ollamaExe  = 'C:\Users\WYG\AppData\Local\Programs\Ollama\ollama.exe'
$ollamaApp  = 'C:\Users\WYG\AppData\Local\Programs\Ollama\ollama app.exe'
$gatewayTask = 'OpenClaw Gateway'
$healthUrl  = 'http://127.0.0.1:18789/health'
$env:OPENCLAW_NO_UPDATE_CHECK = '1'

function Test-Http([string]$Url, [int]$TimeoutSec = 4) {
    try {
        $r = Invoke-WebRequest -Uri $Url -TimeoutSec $TimeoutSec -UseBasicParsing
        return ($r.StatusCode -eq 200)
    } catch {
        return $false
    }
}

# ---------- 1. Ollama ----------
if (-not (Test-Http 'http://127.0.0.1:11434/api/tags')) {
    Write-Host '[1/4] Ollama 未响应，正在拉起...'
    # 实测：ollama app.exe 经常拉不起服务端，serve 更可靠，先 serve 再回退到 app
    if (Test-Path $ollamaExe) {
        Start-Process $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
        for ($i = 0; $i -lt 15; $i++) {
            Start-Sleep -Seconds 2
            if (Test-Http 'http://127.0.0.1:11434/api/tags') { break }
        }
    }
    if (-not (Test-Http 'http://127.0.0.1:11434/api/tags') -and (Test-Path $ollamaApp)) {
        Start-Process $ollamaApp
        for ($i = 0; $i -lt 20; $i++) {
            Start-Sleep -Seconds 3
            if (Test-Http 'http://127.0.0.1:11434/api/tags') { break }
        }
    }
}
if (Test-Http 'http://127.0.0.1:11434/api/tags') {
    Write-Host '[1/4] Ollama 正常'
} else {
    Write-Host '[1/4] Ollama 仍未起来，请手动打开 Ollama 客户端'
}

# ---------- 2. Gateway ----------
if (-not (Test-Http $healthUrl)) {
    Write-Host '[2/4] Gateway 未监听 18789，正在通过计划任务拉起...'
    schtasks /run /tn $gatewayTask | Out-Null
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Seconds 4
        if (Test-Http $healthUrl) { break }
    }
}
if (Test-Http $healthUrl) {
    Write-Host '[2/4] Gateway 正常 (127.0.0.1:18789)'
} else {
    Write-Host '[2/4] Gateway 未起来，排查日志：C:\Users\WYG\AppData\Local\Temp\openclaw\openclaw-<日期>.log'
    Write-Host '      也可以跑：openclaw doctor'
}

# ---------- 3. 配置校验 ----------
Write-Host '[3/4] 校验配置...'
openclaw config validate 2>&1 | Select-Object -Last 1

# ---------- 4. 团队清单 ----------
Write-Host '[4/4] 团队清单：'
openclaw agents list 2>&1 | Select-String -Pattern '^- |Identity|Workspace|Agent dir|Model' | ForEach-Object { $_.Line }

Write-Host ''
Write-Host '就绪。发任务示例：'
Write-Host '  openclaw agent --agent main --thinking off --session-id task-001 --timeout 600 --message "新任务：..."'
Write-Host ''
Write-Host '注意：'
Write-Host '  - 不要用 openclaw gateway stop --force（会连带杀掉沙箱 Node，导致整台设备离线）'
Write-Host '  - 设备重连后 Ollama 经常一起掉，重跑本脚本即可'
Write-Host '  - 运行目录在 D:\FDE-data，E:\FDE 只作档案'
