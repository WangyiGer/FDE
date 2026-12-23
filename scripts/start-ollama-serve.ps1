# start-ollama-serve.ps1 — 计划任务 FDE Ollama Serve 的安全启动器
# 解决原先用 ollama.exe serve 直接做任务 Action 时与启动文件夹 Ollama.lnk（ollama app.exe）抢 11434 端口，
# 导致一方被控制台关闭杀掉（LastTaskResult=0xC000013A / 3221225786）的问题。
# 行为：11434 已就绪 -> 立即退出 0；未就绪且无 ollama 进程 -> 带显存优化环境变量拉起 ollama serve 并等待就绪（最长 60s）后退出。
# 注意：本脚本不会常驻，退出码真实反映 Ollama 是否可用；运行期掉线由 watchdog.ps1 负责恢复。

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig
$ollamaUrl = [string]$cfg.urls.ollamaTags
$ollamaExe = [string]$cfg.tools.ollama

function Test-OllamaReady {
    try {
        $null = Invoke-RestMethod $ollamaUrl -TimeoutSec 5 -ErrorAction Stop
        return $true
    } catch { return $false }
}

if (Test-OllamaReady) {
    Write-Host 'Ollama API already ready, nothing to do.'
    exit 0
}

$procs = @(Get-Process -Name 'ollama' -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq 'ollama' })
if ($procs.Count -eq 0) {
    if (-not ($ollamaExe -and (Test-Path -LiteralPath $ollamaExe))) {
        $cmd = Get-Command ollama -ErrorAction SilentlyContinue
        if ($cmd) { $ollamaExe = $cmd.Source } else { Write-Host 'ollama.exe not found'; exit 1 }
    }
    Set-FdeOllamaEnv
    Start-Process -FilePath $ollamaExe -ArgumentList 'serve' -WindowStyle Hidden
    Write-Host "Started ollama serve: $ollamaExe"
} else {
    Write-Host ("Found existing ollama process (count={0}), waiting for API..." -f $procs.Count)
}

$sw = [Diagnostics.Stopwatch]::StartNew()
while ($sw.Elapsed.TotalSeconds -lt 60) {
    Start-Sleep -Seconds 3
    if (Test-OllamaReady) {
        Write-Host ("Ollama ready ({0:N0}s)." -f $sw.Elapsed.TotalSeconds)
        exit 0
    }
}
Write-Host 'Ollama did not become ready within 60s.'
exit 1
