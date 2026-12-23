# 脚本目录说明

| 脚本 | 作用 | 常用命令 |
|---|---|---|
| `fde.config.json` / `fde-env.ps1` | 统一配置：备份目录与日志、git/ffmpeg/ollama 路径、Gateway 计划任务名/启动器/端口/锁目录（`launchers.gatewayTask`、`gateway.port`、`gateway.lockDir`）、Ollama 显存参数、健康检查/看板 URL；提供锁清理、`Stop-FdeGatewayProcesses`（无 Ctrl+C 的树清理）、`Start-FdeGatewayManaged`（优先走计划任务）与 `Enter-FdeMutex`/`Exit-FdeMutex`（跨进程互斥锁）；本机覆盖写 `config/fde.local.json`（不入库），`FDE_CONFIG` 环境变量可整份替换 | `. .\scripts\fde-env.ps1; $cfg = Get-FdeConfig` |
| `install-scheduled-tasks.ps1` | 幂等安装/修复全部计划任务（`OpenClaw Gateway`、`FDE Watchdog`、`FDE Backup`、`FDE Backup Verify`、`FDE Ollama Serve`）与启动器，自动纠正 `OpenClaw Gateway` Action 回官方 `~\.openclaw\gateway.vbs`，`FDE Watchdog` 每 5 分钟巡检且有界任务均设 `ExecutionTimeLimit` 防卡死占槽，清理重复登录自启项，改前自动备份旧配置到 `archive/runtime-backup-*` | `pwsh -File .\scripts\install-scheduled-tasks.ps1`（先加 `-DryRun` 预览） |
| `start-ollama-serve.ps1` | `FDE Ollama Serve` 任务的 Action：幂等检测/拉起 Ollama（带显存参数），若 11434 已就绪立即退出 0，避免与托盘 `Ollama.lnk` 抢端口产生 `0xC000013A` | `pwsh -File .\scripts\start-ollama-serve.ps1` |
| `launchers\*.vbs` | 计划任务用隐藏启动器（4 个 VBS 全部 `True` 等待并返回真实退出码，绝无 `False` 假完成；`gateway.vbs` 只做 `schtasks /run` 请求 Task Scheduler 拉起 `OpenClaw Gateway`）；纯 ASCII 无 BOM，项目根自动按相对位置推导 | 由计划任务调用，或 `wscript.exe //B <vbs路径>` |
| `start-team.ps1` | 先查项目盘健康、备份时效并抽查 100 个文件，再拉起 Ollama（注入显存环境变量）、Gateway（走 `Start-FdeGatewayManaged`），校验配置并列出 9 个 Agent | `pwsh -File .\scripts\start-team.ps1` |
| `run-task.ps1` | 8 阶段流水线入口（06/07 默认脚本生成；05 过闸后自动出封面图，06 过闸后自动出分镜动画并优先用 `media/` 片段，07 过闸后自动打发布包；`-Narrate` 出中文旁白版；`-BurnSubtitles` 在片段模式烧录字幕；`-NoLedger` 仅冒烟测试） | `pwsh -File .\scripts\run-task.ps1 -TaskId <id> -Stages <阶段> [-Narrate] [-BurnSubtitles]` |
| `smoke-test.ps1` | 用真实任务 03/04 跑 05+06 媒体链路冒烟，不写账本，默认测完清理；加 `-Narrate` 测旁白链路 | `pwsh -File .\scripts\smoke-test.ps1 [-Narrate]` |
| `check-artifact.ps1` | 结构闸门，退出码 0/1 | `pwsh -File .\scripts\check-artifact.ps1 -Stage <阶段> -Path <产出>` |
| `runlog.ps1` | `runs.jsonl` 读写函数（被下面两个引用） | 不单独调用 |
| `rate-run.ps1` | 评分、备忘、补录 | `pwsh -File .\scripts\rate-run.ps1 -Action list` |
| `build-dashboard.ps1` | 生成 `dashboard/index.html`（运行环境快照含项目盘、主备份、离盘备份、FFmpeg、Git 远端） | `pwsh -File .\scripts\build-dashboard.ps1` |
| `selftest.ps1` | 目录/语法/账本/闸门/锁清理/跨进程互斥锁与启动器及任务配置规范/看板/运行时自检（`SkipRuntime` 共 21 项） | `pwsh -File .\scripts\selftest.ps1` |
| `clean.ps1` | 按保留策略归档日志、清空 `_scratch` | `pwsh -File .\scripts\clean.ps1 -WhatIf` |
| `watchdog.ps1` | 守护 Gateway/Ollama（计划任务每 5 分钟调用）：跨进程互斥锁防并发、双探测防误杀、240s 冷启动保护窗口；重启走 `OpenClaw Gateway` 计划任务并先无 Ctrl+C 清理进程树与残留锁（任务带 `IgnoreNew` + 10min 超时上限防占槽） | `pwsh -File .\scripts\watchdog.ps1 -DryRun` |
| `open-workbench.ps1` | 一键确保 Ollama/Gateway 在线并打开看板；统一通过 `Start-FdeGatewayManaged`（优先计划任务）拉起，默认最长等 240s | `pwsh -File .\scripts\open-workbench.ps1 -NoOpen` |
| `backup-project.ps1` | 项目文件镜像到 `backup.dir`（默认 `D:\FDE-data\backup-current`），排除 Agent 运行期记忆与日志；带互斥锁 `Local\FDE.Backup.Mutex` 防并发，主镜像后自动做 `quick(200)` 抽样哈希+清单校验（`-SkipVerify` 可跳过）；加 `-SecondaryDestination` 或配置 `backup.secondaryDir` 可双写离盘；退出码 0 成功 / 1 主备份或校验失败 / 2 流水线忙或并发跳过 / 3 第二目标失败 | `pwsh -File .\scripts\backup-project.ps1 -DryRun`；`pwsh -File .\scripts\backup-project.ps1 -SecondaryDestination K:\FDE-backup` |
| `verify-backup.ps1` | 先比对源/备份文件清单，再逐文件 SHA256；不建临时目录；`-Backup` 默认取 `backup.dir`，可指向第二目标目录 | `pwsh -File .\scripts\verify-backup.ps1 -Quick`；`pwsh -File .\scripts\verify-backup.ps1 -Backup K:\FDE-backup -Quick` |
| `restore-project.ps1` | 从备份恢复到指定目录，默认拒绝覆盖非空目录；可恢复后跑静态自检 | `pwsh -File .\scripts\restore-project.ps1 -Target <目录> -RunSelftest` |
| `render-cover.ps1` | 读 05 封面方案，离屏渲染 1080x1920 PNG | `pwsh -File .\scripts\render-cover.ps1 -Artifact .\tasks\<id>\05-fengmain.md` |
| `render-video.ps1` | 05 封面图 → 8 秒 1080x1920 动态预览 MP4（ffmpeg） | `pwsh -File .\scripts\render-video.ps1 -Cover .\tasks\<id>\05-cover.png` |
| `render-storyboard.ps1` | 04 分镜表 → 按镜时长拼接的分镜动画 MP4 + SRT（默认 30fps；片头用 05 封面缓慢推近 + 淡入淡出；`-Narrate` 出中文旁白并按 04 时长压缩，`-NoFitNarration` 保留自然语速；`-MediaDir` 用实拍片段替换信息卡；`-BurnSubtitles` 在片段模式烧录字幕） | `pwsh -File .\scripts\render-storyboard.ps1 -TaskDir .\tasks\<id> [-Narrate] [-MediaDir .\tasks\<id>\media] [-BurnSubtitles] [-Fps 30]` |
| `build-publish-package.ps1` | 07 发布计划 + 05/06 媒体 → `publish/`（视频、封面、SRT、发布说明、manifest）与 zip；07 过闸后 run-task 自动调用 | `pwsh -File .\scripts\build-publish-package.ps1 -TaskDir .\tasks\<id>` |
| `tests\test-gates.ps1` | 闸门回归（12 个 fixture，退出码 0/1 断言） | `pwsh -File .\scripts\tests\test-gates.ps1` |

以下三个是迁移工具，保留原说明。

---

# 迁移三件套（activate-restored / prepare-runtime / verify-state）

配套手册里"备份 → 恢复 → 激活 → 重建运行时 → 数据验收 → 重建 Gateway"的流程。
三个脚本都是纯 Node，无第三方依赖，Windows / Linux 通用，全部支持先看不动（`--dry-run` / 默认只体检）。

---

## 1. activate-restored.cjs — 把归档里的资产还原到真实路径

OpenClaw 的 backup 归档内部是"平台 + 绝对路径分段"的结构，直接解压出来的目录不是真实路径，必须还原并支持根路径重映射（例如源机 `D:\FDE-data\root` 在目标机落到 `D:\WangyiGer\FDE`）。

```powershell
# 只看不动：从归档解压到 staging，按映射规划 204 个文件，不覆盖任何现存文件
node activate-restored.cjs `
  --archive "C:\OpenClaw-Migration\2026-12-11T22-29-00.434+08-00-openclaw-backup.tar.gz" `
  --staging "D:\FDE-staging" `
  --root-map "D:\FDE-data\root=D:\WangyiGer\FDE" `
  --root-map "C:\Users\WYG\.openclaw=C:\Users\WYG\.openclaw" `
  --dry-run --report "D:\WangyiGer\FDE\tools\activate-report.json"
```

- 真正写入时去掉 `--dry-run`；只有加 `--force` 才会覆盖"同名但内容不同"的文件。
- 冲突默认不覆盖：活的 sqlite（会话库）、`openclaw.json` 都会被保护，只报告不写。
- 判断"是否相同"用内容哈希，不看 mtime，避免误判。
- 退出码：0 干净；1 有冲突或错误；2 参数错误。

实测（2026-12-12）：204 个文件，9 个待写、184 个一致、11 个冲突（含 3 个活会话库与 5 份配置备份），未写入任何文件。

---

## 2. prepare-runtime.cjs — 重建运行层

把本机踩过的坑固化成检查项：ASCII 目录联接、系统 Node、`gateway.cmd` 启动行。

```powershell
node prepare-runtime.cjs                 # 只体检
node prepare-runtime.cjs --fix           # 自动修联接与 gateway.cmd
node prepare-runtime.cjs --json          # 机器可读
```

检查内容：

1. 定位 openclaw 包目录（`--openclaw-dir` 可指定，否则从 `where openclaw` 反查）；
2. `C:\OpenClawApp` 目录联接是否存在且指向有效包（缺失时 `--fix` 用 `mklink /J` 创建，规避中文路径）；
3. 系统 Node 是否可用及版本（拒用 `sandbox_runtime` 里的 Node）；
4. `~/.openclaw/gateway.cmd` 启动行是否用系统 Node、入口是否是 ASCII 路径、是否带 `--port`。

`--fix` 会把启动行整体重写成纯 ASCII，例如：

```
"D:\develop\Node.js\node.exe" --max-old-space-size=7853 "C:\OpenClawApp\dist\index.js" gateway --port 18789 --task-supervisor < NUL
```

实测：修掉了一个写死沙箱 Node + 中文入口的 `gateway.cmd`；修复后重启计划任务，Gateway 由系统 Node 拉起，`/health` 返回 `{"ok":true,"status":"live"}`。

---

## 3. verify-state.cjs — Gateway 启动前的验收

```powershell
node verify-state.cjs --gateway --ollama   # 全量体检
node verify-state.cjs --json --report "D:\WangyiGer\FDE\tools\verify-report.json"
```

检查项：

- `openclaw.json` 可解析；每个 Agent 的 workspace 存在、`AGENTS.md` 有内容、目录可写；
- 状态库非空且**可写**（这条就是"坏盘导致 SQLite 锁等待超时"的探针）；
- 模型是否在 providers 里注册；
- 全局状态库 `~/.openclaw/state/openclaw.sqlite` 大小与可写性；
- `--gateway` 时探 `127.0.0.1:18789/health`；
- `--ollama` 时探 `127.0.0.1:11434`，并核对 Agent 引用的本地模型是否已导入（按 `name` 与 `name:tag` 两种写法匹配）。

**顺带发现一个事实**：Agent 的会话状态库实际写在 `~/.openclaw/agents/<id>/agent`，配置里的 `agentDir` 并不接管运行期存储。脚本会把"配置目录"和"运行期目录"分开检查，出现两边都更新时给 warn。

实测：62 项通过、8 项 warn（未首次运行的库）、0 失败，退出码 0。

---

## 推荐顺序

```powershell
openclaw backup create --output C:\OpenClaw-Migration --verify --json
node activate-restored.cjs --archive <备份> --staging <临时目录> --root-map "..." --dry-run
node activate-restored.cjs --archive <备份> --staging <临时目录> --root-map "..."      # 确认后正式写入
node prepare-runtime.cjs --fix
node verify-state.cjs --gateway --ollama
openclaw gateway install --force; openclaw gateway start
```

> 备份包包含配置、会话与凭据，属敏感文件；`--force` 会覆盖同名文件，执行前务必先看 dry-run 的冲突清单。
