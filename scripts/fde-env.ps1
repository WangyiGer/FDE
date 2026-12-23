# fde-env.ps1 — FDE 统一配置读取（脚本不再写死本机路径）
#
# 用法（在被 dot-source 的脚本里）：
#   . (Join-Path $PSScriptRoot 'fde-env.ps1')
#   $cfg = Get-FdeConfig
#   $ffmpeg = Resolve-FdeTool ffmpeg
#
# 配置来源（后者覆盖前者）：
#   1. scripts\fde.config.json      仓库默认值（入库，值为空表示“未配置”）
#   2. config\fde.local.json        本机覆盖（config/ 不入库，可写账号/路径等私有内容）
#   3. 环境变量 FDE_CONFIG 指向的文件（整份替换默认值，用于测试/临时切换）
#
# 字符串里的 %LOCALAPPDATA% / %USERPROFILE% 等环境变量占位符，以及 %FDE_ROOT%（仓库根目录）会自动展开。

$script:FdeRoot = Split-Path $PSScriptRoot -Parent
$script:FdeConfigCache = $null

function Merge-FdeObject([object]$Base, [object]$Override) {
    if ($null -eq $Override) { return $Base }
    foreach ($prop in $Override.PSObject.Properties) {
        $existing = $Base.PSObject.Properties[$prop.Name]
        if ($null -ne $existing -and $existing.Value -is [pscustomobject] -and $prop.Value -is [pscustomobject]) {
            Merge-FdeObject $existing.Value $prop.Value | Out-Null
        } else {
            $Base | Add-Member -NotePropertyName $prop.Name -NotePropertyValue $prop.Value -Force
        }
    }
    return $Base
}

function Expand-FdeValue([object]$Node) {
    if ($Node -is [string]) { return [Environment]::ExpandEnvironmentVariables($Node).Replace('%FDE_ROOT%', $script:FdeRoot) }
    if ($Node -is [pscustomobject]) {
        foreach ($p in $Node.PSObject.Properties) { $p.Value = Expand-FdeValue $p.Value }
    }
    return $Node
}

function Get-FdeConfig {
    if ($script:FdeConfigCache) { return $script:FdeConfigCache }
    $basePath = Join-Path $PSScriptRoot 'fde.config.json'
    if ($env:FDE_CONFIG -and (Test-Path -LiteralPath $env:FDE_CONFIG)) { $basePath = $env:FDE_CONFIG }
    $cfg = Get-Content -LiteralPath $basePath -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20
    $local = Join-Path $script:FdeRoot 'config\fde.local.json'
    if (Test-Path -LiteralPath $local) {
        $over = Get-Content -LiteralPath $local -Raw -Encoding UTF8 | ConvertFrom-Json -Depth 20
        $cfg = Merge-FdeObject $cfg $over
    }
    $script:FdeConfigCache = Expand-FdeValue $cfg
    return $script:FdeConfigCache
}

# 解析账本（runs.jsonl）中的产物路径：支持仓库相对路径（tasks/...）、%ENV% 占位、本机绝对路径，以及历史账本中的外部绝对路径。
# 当记录中的绝对路径在本机不存在时，自动取其 tasks\ 之后的相对部分拼回当前仓库根，保证跨机器克隆/迁移后仍能定位文件。
function Resolve-FdeRunPath([string]$Path) {
    if (-not $Path) { return $Path }
    $p = [Environment]::ExpandEnvironmentVariables($Path)
    if (Test-Path -LiteralPath $p) { return (Resolve-Path -LiteralPath $p).ProviderPath }
    if ($p -match '(?i)(tasks[\\/][^\\/]+[\\/].+)$') {
        $rel = $Matches[1] -replace '/', '\'
        return Join-Path $script:FdeRoot $rel
    }
    if ([IO.Path]::IsPathRooted($p)) { return $p }
    return (Join-Path $script:FdeRoot ($p -replace '/', '\'))
}

# 解析外部工具路径：-PreferPath 时 PATH 优先（git），否则先用配置路径（ffmpeg）
function Resolve-FdeTool([string]$Name, [switch]$PreferPath) {
    $cfg = Get-FdeConfig
    $p = $null
    if ($cfg.tools -and $cfg.tools.PSObject.Properties[$Name]) { $p = $cfg.tools.$Name }
    if (-not $PreferPath -and $p -and (Test-Path -LiteralPath $p)) { return $p }
    $cmd = Get-Command $Name -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    return $null
}

# 启动 Ollama 前把显存优化参数放进当前进程环境（子进程会继承）
function Set-FdeOllamaEnv {
    $cfg = Get-FdeConfig
    if ($cfg.ollama) {
        if ($cfg.ollama.flashAttention) { $env:OLLAMA_FLASH_ATTENTION = [string]$cfg.ollama.flashAttention }
        if ($cfg.ollama.kvCacheType) { $env:OLLAMA_KV_CACHE_TYPE = [string]$cfg.ollama.kvCacheType }
    }
}

# 清理被强杀 Gateway 进程遗留的锁文件与 .reclaim 守卫目录。
# 注意：必须先确认没有任何存活的 gateway node 进程再调用，否则会误删活锁。
function Clear-FdeGatewayLockArtifacts {
    $cfg = Get-FdeConfig
    $lockDir = $null
    if ($cfg.gateway -and $cfg.gateway.lockDir) { $lockDir = [string]$cfg.gateway.lockDir }
    if (-not $lockDir) { $lockDir = Join-Path $env:USERPROFILE '.openclaw\tmp\openclaw' }
    if (-not (Test-Path -LiteralPath $lockDir)) { return @() }
    $removed = @()
    Get-ChildItem -LiteralPath $lockDir -Force -ErrorAction SilentlyContinue | Where-Object {
        $_.Name -match '^gateway\.(?:.*\.lock|state\.lock)(?:\.reclaim|\.sqlite(?:-wal|-shm)?)?$'
    } | ForEach-Object {
        try {
            Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
            $removed += $_.Name
        } catch { }
    }
    return $removed
}

# 结束残留的 gateway.cmd 包装 cmd 进程（只在确认 gateway node 进程都不存活时调用）。
function Stop-FdeStaleGatewayWrappers {
    $stopped = @()
    try {
        Get-CimInstance Win32_Process -Filter "Name='cmd.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and $_.CommandLine -match 'gateway\.cmd' } |
            ForEach-Object {
                try {
                    Stop-Process -Id $_.ProcessId -Force -ErrorAction Stop
                    $stopped += [int]$_.ProcessId
                } catch { }
            }
    } catch { }
    return $stopped
}

function Get-FdeGatewayPort {
    $cfg = Get-FdeConfig
    if ($cfg.gateway -and $cfg.gateway.port) { return [int]$cfg.gateway.port }
    try { return [int]([Uri][string]$cfg.urls.gatewayHealth).Port } catch { return 18789 }
}

function Get-FdeGatewayTaskName {
    $cfg = Get-FdeConfig
    if ($cfg.launchers -and $cfg.launchers.gatewayTask) { return [string]$cfg.launchers.gatewayTask }
    return 'OpenClaw Gateway'
}

function Get-FdeGatewayTask {
    $name = Get-FdeGatewayTaskName
    try { return (Get-ScheduledTask -TaskName $name -ErrorAction Stop) } catch { return $null }
}

function Get-FdeGatewayProcesses {
    # 匹配 OpenClaw gateway node 进程（含 --task-supervisor 外层与派生内层）
    $port = Get-FdeGatewayPort
    $pat = 'gateway\b.*--port[= ]\s*"?' + [regex]::Escape("$port") + '(\s|"|$)'
    try {
        return @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" -ErrorAction Stop |
            Where-Object { $_.CommandLine -and ($_.CommandLine -match $pat) })
    } catch { return @() }
}

function Stop-FdeGatewayProcesses {
    # 结束 OpenClaw Gateway 计划任务树 + 残留的 gateway node/cmd 进程。
    # 注意：全程只用 TerminateProcess（Stop-Process -Force / taskkill /F）或 schtasks /end（走 Job Object），
    # 绝不使用不带 /F 的 taskkill /T（它会向控制台发关闭/Ctrl+C 信号，导致 cmd 卡在“终止批处理操作吗(Y/N)?”）。
    $stopped = @()
    $task = Get-FdeGatewayTask
    if ($task) {
        try { & schtasks.exe /end /tn (Get-FdeGatewayTaskName) 2>&1 | Out-Null } catch { }
        Start-Sleep -Seconds 2
    }
    $pids = @(Get-FdeGatewayProcesses | ForEach-Object { [int]$_.ProcessId })
    foreach ($pidItem in $pids) {
        try {
            & taskkill.exe /PID $pidItem /T /F 2>&1 | Out-Null
            $stopped += $pidItem
        } catch { }
    }
    $stoppedCmds = @(Stop-FdeStaleGatewayWrappers)
    Start-Sleep -Seconds 1
    return @(@($stopped + $stoppedCmds) | Select-Object -Unique)
}

function Start-FdeGatewayManaged([switch]$ForceRestart) {
    # 统一拉起入口：优先通过 OpenClaw Gateway 计划任务（由 Task Scheduler 持有 --task-supervisor 进程树，
    # IgnoreNew 防止重复实例，官方 gateway.vbs 用 True 等待保持任务真实生命周期）。任务不存在时才退回 VBS 兜底。
    $taskName = Get-FdeGatewayTaskName
    $task = Get-FdeGatewayTask
    if ($task) {
        if ($task.State -eq 'Running' -and -not $ForceRestart) {
            return 'task-already-running'
        }
        if ($task.State -eq 'Running') {
            # 防止 IgnoreNew 静默吞掉 Start-ScheduledTask：先结束残留任务实例并等 State 离开 Running（最多 15s）
            try { & schtasks.exe /end /tn $taskName 2>&1 | Out-Null } catch { }
            $swS = [Diagnostics.Stopwatch]::StartNew()
            while ($swS.Elapsed.TotalSeconds -lt 15) {
                Start-Sleep -Milliseconds 500
                $tNow = Get-FdeGatewayTask
                if (-not $tNow -or $tNow.State -ne 'Running') { break }
            }
        }
        if (-not (Get-FdeGatewayProcesses)) {
            Stop-FdeStaleGatewayWrappers | Out-Null
            Clear-FdeGatewayLockArtifacts | Out-Null
        }
        try {
            Start-ScheduledTask -TaskName $taskName -ErrorAction Stop
            return 'task-started'
        } catch {
            try { & schtasks.exe /run /tn $taskName 2>&1 | Out-Null } catch { }
            return 'task-run-fallback'
        }
    }
    if (-not (Get-FdeGatewayProcesses)) {
        Stop-FdeStaleGatewayWrappers | Out-Null
        Clear-FdeGatewayLockArtifacts | Out-Null
    }
    $cfg = Get-FdeConfig
    $gatewayVbs = [string]$cfg.launchers.gatewayVbs
    if ($gatewayVbs -and (Test-Path -LiteralPath $gatewayVbs)) {
        Start-Process -FilePath 'wscript.exe' -ArgumentList '//B', "`"$gatewayVbs`"" -WindowStyle Hidden
        return 'vbs-started'
    }
    return 'no-launcher'
}

function Enter-FdeMutex([string]$Name) {
    # 非阻塞跨进程互斥锁：拿不到立即返回 $null（不重入等待，避免看门狗/备份重叠互杀）。
    $m = [System.Threading.Mutex]::new($false, $Name)
    $owned = $false
    try { $owned = $m.WaitOne(0, $false) }
    catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if ($owned) { return $m }
    $m.Dispose()
    return $null
}

function Exit-FdeMutex($Mutex) {
    if ($null -eq $Mutex) { return }
    try { $Mutex.ReleaseMutex() } catch { }
    try { $Mutex.Dispose() } catch { }
}