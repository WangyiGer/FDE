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
# 字符串里的 %LOCALAPPDATA% / %USERPROFILE% 等占位符会自动展开。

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
    if ($Node -is [string]) { return [Environment]::ExpandEnvironmentVariables($Node) }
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