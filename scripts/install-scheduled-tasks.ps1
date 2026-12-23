# install-scheduled-tasks.ps1 — 幂等安装/修复 FDE 全部计划任务与启动器（可重复执行）
# 用法： pwsh -NoProfile -File .\scripts\install-scheduled-tasks.ps1 [-DryRun]
# 管理范围：
#   1) OpenClaw Gateway  —— 若缺失，调用官方 openclaw gateway install --force 安装（含 LogonTrigger、IgnoreNew、失败重试）
#   2) FDE Watchdog      —— 每 5 分钟运行仓库内 scripts\launchers\watchdog.vbs（隐藏+等待真实退出码，10min 超时保护）
#   3) FDE Backup        —— 每 6 小时运行仓库内 scripts\launchers\backup.vbs（隐藏+等待真实退出码）
#   4) FDE Backup Verify —— 每天 04:40 运行仓库内 scripts\launchers\verify-backup.vbs（全量 SHA256 校验）
#   5) FDE Ollama Serve  —— 登录时运行 scripts\start-ollama-serve.ps1（幂等，避免与 Ollama.lnk 托盘互相抢 11434）
# 附带清理：
#   - 归档启动文件夹里旧的 FDE Gateway.vbs（避免与 OpenClaw Gateway 任务的 LogonTrigger 双自启抢锁/抢端口）
#   - 把 D:\develop\fde-*.vbs 旧文件同步为修复后的安全版本（兼容仍引用旧路径的外部配置）

param([switch]$DryRun)

$ErrorActionPreference = 'Continue'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'fde-env.ps1')
$cfg = Get-FdeConfig

$stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
$archiveDir = Join-Path $root "archive\runtime-backup-$stamp"

function Save-Backup {
    if ($DryRun) { return }
    if (-not (Test-Path -LiteralPath $archiveDir)) { New-Item -ItemType Directory $archiveDir -Force | Out-Null }
}

function Write-VbsAscii([string]$Path, [string]$Content) {
    if ($DryRun) { Write-Host "  [dry] write VBS $Path"; return }
    # Windows Script Host 对 UTF-8 BOM 敏感：VBS 内容纯 ASCII，强制用 ASCII 无 BOM 写入
    [System.IO.File]::WriteAllText($Path, ($Content -replace "`r?`n", "`r`n"), [System.Text.Encoding]::ASCII)
}

function Get-FdePrincipal($ExistingTask) {
    if ($ExistingTask -and $ExistingTask.Principal) { return $ExistingTask.Principal }
    return New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType Interactive -RunLevel Limited
}

function Register-FdeTask([string]$Name, $Action, $Trigger, $ExistingTask, [TimeSpan]$ExecLimit = ([TimeSpan]::Zero), [int]$RestartRetries = 2) {
    # ExecutionTimeLimit 对有界任务设上限（防止卡死实例被 IgnoreNew 永久挡住后续触发）；RestartCount 处理瞬时失败
    $settings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit $ExecLimit -RestartCount $RestartRetries -RestartInterval (New-TimeSpan -Minutes 2) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -DontStopOnIdleEnd
    $principal = Get-FdePrincipal $ExistingTask
    if ($DryRun) {
        Write-Host "  [dry] register $Name -> $($Action.Execute) $($Action.Arguments) (limit=$($settings.ExecutionTimeLimit), restart=$RestartRetries)"
        return
    }
    try {
        Register-ScheduledTask -TaskName $Name -Action $Action -Trigger $Trigger -Settings $settings -Principal $principal -Force -ErrorAction Stop | Out-Null
        Write-Host "  [ok] registered $Name (limit=$($settings.ExecutionTimeLimit))"
    } catch {
        Write-Host "  [FAIL] register $Name : $($_.Exception.Message)"
        $script:failed++
    }
}

$script:failed = 0
$launcherDir = Join-Path $PSScriptRoot 'launchers'
$pwshExe = 'C:\Program Files\PowerShell\7\pwsh.exe'
if (-not (Test-Path -LiteralPath $pwshExe)) { $pwshExe = (Get-Command pwsh).Source }

Write-Host "== 1. 归档现有配置（回滚用） =="
$oldVbsPaths = @('D:\develop\fde-gateway.vbs','D:\develop\fde-watchdog.vbs','D:\develop\fde-backup.vbs',(Join-Path $env:USERPROFILE '.openclaw\gateway.vbs'),(Join-Path $env:USERPROFILE '.openclaw\gateway.cmd'),(Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\FDE Gateway.vbs'))
if (-not $DryRun) {
    Save-Backup
    foreach ($p in $oldVbsPaths) {
        if ($p -and (Test-Path -LiteralPath $p)) { Copy-Item -LiteralPath $p -Destination $archiveDir -Force -ErrorAction SilentlyContinue }
    }
    foreach ($tn in 'OpenClaw Gateway','FDE Watchdog','FDE Backup','FDE Ollama Serve') {
        try {
            $xml = Export-ScheduledTask -TaskName $tn -ErrorAction Stop
            $safeName = $tn -replace '[^\w]', '_'
            Set-Content -LiteralPath (Join-Path $archiveDir "$safeName.xml") -Value $xml -Encoding UTF8
        } catch { }
    }
    Write-Host "  [ok] 备份到 $archiveDir"
} else { Write-Host '  [dry] skip file/task backup' }

Write-Host "== 2. 同步仓库内 VBS 编码与旧 D:\develop VBS =="
# 规范化仓库内 VBS 为 ASCII 无 BOM
Get-ChildItem -LiteralPath $launcherDir -Filter '*.vbs' -ErrorAction SilentlyContinue | ForEach-Object {
    $raw = [System.IO.File]::ReadAllText($_.FullName, [System.Text.Encoding]::UTF8)
    Write-VbsAscii $_.FullName $raw
}

# 兼容旧路径的 D:\develop\fde-*.vbs（修复为等待 True + 真实退出码，Gateway 走计划任务）
$wdVbsPath = Join-Path $launcherDir 'watchdog.vbs'
$bkVbsPath = Join-Path $launcherDir 'backup.vbs'
$legacyWatchdog = @"
Option Explicit
Dim sh, rc
Set sh = CreateObject("WScript.Shell")
rc = sh.Run("wscript.exe //B ""$wdVbsPath""", 0, True)
WScript.Quit rc
"@
$legacyBackup = @"
Option Explicit
Dim sh, rc
Set sh = CreateObject("WScript.Shell")
rc = sh.Run("wscript.exe //B ""$bkVbsPath""", 0, True)
WScript.Quit rc
"@
$legacyGateway = [System.IO.File]::ReadAllText((Join-Path $launcherDir 'gateway.vbs'), [System.Text.Encoding]::UTF8)

# 仅在本机历史上使用过 D:\develop 兼容目录时才同步旧入口（其他机器不创建外来目录）
if (Test-Path -LiteralPath 'D:\develop') {
    Write-VbsAscii 'D:\develop\fde-watchdog.vbs' $legacyWatchdog
    Write-VbsAscii 'D:\develop\fde-backup.vbs' $legacyBackup
    Write-VbsAscii 'D:\develop\fde-gateway.vbs' $legacyGateway
}

Write-Host "== 3. OpenClaw Gateway 官方计划任务 =="
$gwTask = Get-FdeGatewayTask
if (-not $gwTask) {
    Write-Host "  OpenClaw Gateway 缺失，调用官方 openclaw gateway install --force ..."
    $nodeExe = (Get-Command node.exe -ErrorAction SilentlyContinue).Source
    if (-not $nodeExe -and (Test-Path -LiteralPath 'D:\develop\Node.js\node.exe')) { $nodeExe = 'D:\develop\Node.js\node.exe' }
    if (-not $nodeExe -and (Test-Path -LiteralPath 'C:\Program Files\nodejs\node.exe')) { $nodeExe = 'C:\Program Files\nodejs\node.exe' }
    $entryCandidates = @([string]$cfg.launchers.openclawEntry, 'C:\OpenClawApp\dist\index.js', (Join-Path $env:APPDATA 'npm\node_modules\openclaw\dist\index.js'))
    $entry = $entryCandidates | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -First 1
    if (-not $nodeExe -or -not $entry) {
        Write-Host "  [FAIL] 未找到 node.exe 或 openclaw dist/index.js（可通过 config/fde.local.json 的 launchers.openclawEntry 指定）"
        $script:failed++
    } elseif (-not $DryRun) {
        $cmdLine = "`"$nodeExe`" `"$entry`" gateway install --force --json > `"$env:TEMP\fde-gw-install.log`" 2>&1"
        & cmd.exe /d /c $cmdLine
        Get-Content -LiteralPath "$env:TEMP\fde-gw-install.log" -ErrorAction SilentlyContinue | Out-String | Write-Host
        $gwTask = Get-FdeGatewayTask
    }
}
if ($DryRun -and -not $gwTask) { Write-Host '  [dry] would run openclaw gateway install --force' }
elseif ($gwTask) {
    $officialGwVbs = Join-Path $env:USERPROFILE '.openclaw\gateway.vbs'
    $act0 = @($gwTask.Actions)[0]
    $curExec = if ($act0) { [string]$act0.Execute } else { '' }
    $curArgs = if ($act0) { [string]$act0.Arguments } else { '' }
    $isOfficialAction = ($curExec -eq $officialGwVbs) -or (($curExec -match '(?i)wscript(\.exe)?$') -and ($curArgs -like "*$officialGwVbs*"))
    if (-not $isOfficialAction) {
        if (-not (Test-Path -LiteralPath $officialGwVbs)) {
            Write-Host "  [FAIL] OpenClaw Gateway Action 非官方（$curExec $curArgs），且官方 $officialGwVbs 不存在"
            $script:failed++
        } else {
            Write-Host "  OpenClaw Gateway Action 偏离官方（当前: $curExec $curArgs），自动纠正为官方 $officialGwVbs"
            if (-not $DryRun) {
                try {
                    $fixAction = New-ScheduledTaskAction -Execute $officialGwVbs
                    Set-ScheduledTask -TaskName 'OpenClaw Gateway' -Action $fixAction -ErrorAction Stop | Out-Null
                    Write-Host '  [ok] 已恢复官方 Action'
                } catch {
                    Write-Host "  [FAIL] 恢复官方 Action 失败: $($_.Exception.Message)"
                    $script:failed++
                }
            } else { Write-Host "  [dry] would restore OpenClaw Gateway Action to $officialGwVbs" }
        }
    } else {
        Write-Host ("  [ok] OpenClaw Gateway 存在且 Action 为官方启动器，State={0}" -f $gwTask.State)
    }
    if (-not $DryRun) {
        try {
            $gwFresh = Get-FdeGatewayTask
            $gs = $gwFresh.Settings
            if ($gs.MultipleInstances -ne 'IgnoreNew' -or $gs.ExecutionTimeLimit -ne 'PT0S' -or [int]$gs.RestartCount -lt 3) {
                $gs.MultipleInstances = 'IgnoreNew'
                $gs.ExecutionTimeLimit = 'PT0S'
                $gs.RestartCount = 3
                $gs.RestartInterval = 'PT1M'
                $gs.DisallowStartIfOnBatteries = $false
                $gs.StopIfGoingOnBatteries = $false
                Set-ScheduledTask -TaskName 'OpenClaw Gateway' -Settings $gs -ErrorAction Stop | Out-Null
                Write-Host '  [ok] 已确保 OpenClaw Gateway 设置 IgnoreNew / PT0S / 失败重试 3x1min'
            }
        } catch { Write-Host "  [warn] 校正 OpenClaw Gateway 运行设置异常: $($_.Exception.Message)" }
    }
} else {
    Write-Host '  [FAIL] OpenClaw Gateway 仍无法注册'
    $script:failed++
}

# 若官方任务已带 LogonTrigger，归档启动文件夹中重复的 FDE Gateway.vbs
if ($gwTask -and -not $DryRun) {
    $hasLogonTrig = @($gwTask.Triggers | Where-Object { $_.CimClass.CimClassName -match 'Logon' }).Count -gt 0
    $startupGw = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Startup\FDE Gateway.vbs'
    if ($hasLogonTrig -and (Test-Path -LiteralPath $startupGw)) {
        Move-Item -LiteralPath $startupGw -Destination (Join-Path $archiveDir 'Startup-FDE-Gateway.vbs.removed') -Force -ErrorAction SilentlyContinue
        Write-Host '  [ok] 已归档重复的启动文件夹 FDE Gateway.vbs（官方任务已负责登录自启）'
    }
}

Write-Host "== 4. 注册/更新 FDE 计划任务 =="

# 4.1 FDE Watchdog (5min; ExecLimit 10min so a hung watchdog can never permanently block IgnoreNew)
$wdExisting = Get-ScheduledTask -TaskName 'FDE Watchdog' -ErrorAction SilentlyContinue
$wdAction = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ("//B `"$launcherDir\watchdog.vbs`"")
$wdTrig = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
$wdTrig.Repetition.Duration = ''
Register-FdeTask 'FDE Watchdog' $wdAction $wdTrig $wdExisting -ExecLimit (New-TimeSpan -Minutes 10) -RestartRetries 2

# 4.2 FDE Backup (6h; ExecLimit 2h)
$bkExisting = Get-ScheduledTask -TaskName 'FDE Backup' -ErrorAction SilentlyContinue
$bkAction = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ("//B `"$launcherDir\backup.vbs`"")
$bkTrig = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(5) -RepetitionInterval (New-TimeSpan -Hours 6)
$bkTrig.Repetition.Duration = ''
Register-FdeTask 'FDE Backup' $bkAction $bkTrig $bkExisting -ExecLimit (New-TimeSpan -Hours 2) -RestartRetries 2

# 4.3 FDE Backup Verify (daily 04:40 full SHA256; ExecLimit 30min)
$vfExisting = Get-ScheduledTask -TaskName 'FDE Backup Verify' -ErrorAction SilentlyContinue
$vfAction = New-ScheduledTaskAction -Execute 'wscript.exe' -Argument ("//B `"$launcherDir\verify-backup.vbs`"")
$vfTrig = New-ScheduledTaskTrigger -Daily -At '04:40'
Register-FdeTask 'FDE Backup Verify' $vfAction $vfTrig $vfExisting -ExecLimit (New-TimeSpan -Minutes 30) -RestartRetries 1

# 4.4 FDE Ollama Serve (logon, idempotent ps1, no VBS wrapper so task tracks readiness directly)
$olExisting = Get-ScheduledTask -TaskName 'FDE Ollama Serve' -ErrorAction SilentlyContinue
$olScript = Join-Path $PSScriptRoot 'start-ollama-serve.ps1'
$olAction = New-ScheduledTaskAction -Execute $pwshExe -Argument ("-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$olScript`"")
$olTrig = New-ScheduledTaskTrigger -AtLogOn -User $env:USERNAME
$olSettings = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 5) -RestartCount 2 -RestartInterval (New-TimeSpan -Minutes 2) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -DontStopOnIdleEnd
if ($DryRun) {
    Write-Host "  [dry] register FDE Ollama Serve -> $pwshExe $($olAction.Arguments)"
} else {
    try {
        Register-ScheduledTask -TaskName 'FDE Ollama Serve' -Action $olAction -Trigger $olTrig -Settings $olSettings -Principal (Get-FdePrincipal $olExisting) -Force -ErrorAction Stop | Out-Null
        Write-Host '  [ok] registered FDE Ollama Serve'
    } catch {
        Write-Host "  [FAIL] register FDE Ollama Serve : $($_.Exception.Message)"
        $script:failed++
    }
}

if (-not $DryRun) {
    Write-Host "== 5. 结果汇总 =="
    Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -in @('OpenClaw Gateway','FDE Watchdog','FDE Backup','FDE Backup Verify','FDE Ollama Serve') } | ForEach-Object {
        $info = $_ | Get-ScheduledTaskInfo
        "{0,-22} state={1,-9} lastResult={2}" -f $_.TaskName, $_.State, $info.LastTaskResult
    } | ForEach-Object { Write-Host "  $_" }
}

if ($script:failed -gt 0) { exit 1 } else { exit 0 }
