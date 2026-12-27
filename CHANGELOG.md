# 变更记录

## 0.7.0 — 2026-12-27（演示与讲解套件：一键演示控制台 + 离线可视化架构联调讲解页 + 外行人通俗指南）

- **新增一键演示控制台 `scripts/demo-showcase.ps1` 与根目录 `演示一键启动.cmd`**：全中文数字菜单，不用敲命令即可完成演示前体检（自动通过官方计划任务拉起 Gateway、修正 `0.0.0.0` 监听地址为 `127.0.0.1` 后检测 Ollama、校验 9 个员工工位并刷新本地离线看板）、打开讲解页/离线看板/线上看板、现场秒级带中文旁白出片、播放现成旁白成片、单阶段真 AI 推理演示与 33 项验收自检。支持非交互参数 `-Action Precheck|MediaDemo|AiDemo|Acceptance` 及 `-NoOpen` / `-CleanOutput` 供自动化测试，演示出片与预检均使用 `-NoLedger` 不污染正式账本。
- **新增离线可视化讲解页 `项目架构展示.html`**（模板 `dashboard/showcase-template.html` + 生成器 `scripts/build-showcase.cjs`）：
  - 零外部网络依赖（原生内联 CSS/JS、系统字体栈），支持一键「投屏大字模式」，断网直接双击可讲；
  - 首屏 Before→After 直观对比，静态引用真实封面 `05-cover.png`（1080×1920）与带人声旁白成片 `06-storyboard-voice.mp4`（47.97 秒）；
  - 5 层工厂架构交互解剖、1 位总监 + 8 个岗位员工卡片（含员工手册铁律与真实产出片段，`ai-baobiao` 如实标暂缓）；
  - 节点连线联调画布：节点内嵌迷你真实产物（分段表/钩子/分镜镜头与秒数统计/迷你封面排版/视频卡/发布包卡），画出 01 可选虚线分支、08 暂缓虚线分支与红色退回重做自循环回边；支持切换 3 个真实场景（`FDE-REAL-20261212-002` 全 PASS 正式成果、`DEMO-20261212-005` 含 FAIL 拦截与重跑史、真机 424 秒模型单阶段产出被闸门判 FAIL 拦截实录，自动高亮当前焦点节点并灰显未走通节点）；解剖面板内嵌构建时对真实文件实跑 `check-artifact.ps1` 的检查清单与 `runs.jsonl` 账本备注复盘。
- **新增《项目介绍与演示指南.md》（仓库根目录，已脱敏）**：面向非技术听众讲透项目目的、5 层架构、9 个 Agent 职责表、Agent 联调五机制（总机与新会话、双层喂料与文件交接、表格填空铁律、清洗代算+探针+闸门三保险、人工确认与评分 `isFinal`），以及源码级踩坑复盘、明天 6 分钟逐分钟台词剧本、应急锦囊与 10 条坦诚 FAQ。同步修正 `docs/架构说明.md` 中过时的看板“三视图”描述。
- **实测验证**：`selftest.ps1 -SkipRuntime` 21/21、`selftest.ps1` 23/23、`verify-acceptance.ps1` 33/33、`scripts/tests/test-gates.ps1` 回归全过（均 exit 0）；讲解页 Edge `--headless=new`（独立临时 profile）E2E **23/23 通过且连续 3 次全绿**（离线 `file://` 下封面实测 `naturalWidth=1080, naturalHeight=1920`、旁白视频实测 `duration=47.97s`，5 层切换、9 员工详情开合、3 场景切换含 FAIL 高亮与 5 个未走通灰显、上游标签跳转、复制提示与 FAQ、`window.onerror` 为 0）；`demo-showcase.ps1 -Action Precheck` 全绿 exit 0；`-Action MediaDemo -Narrate -NoOpen -CleanOutput` 实测 **19.7 秒**产出封面（34.3 KB）、中文旁白成片（1.31 MB）与发布 ZIP（1.14 MB），账本保持 75→75 未写入、临时目录自动清理。

## 0.6.9 — 2026-12-24（看板极简重构：流水线节点画布 + 核心状态带，低频数据默认折叠）

- **大幅减负首屏信息密度**：移除常驻的 5 张 KPI 卡、7 张环境卡、4 张媒体卡、阶段质量条形图、闸门环图、12 列运行宽表、常驻待评分/整改双栏与团队标签墙；首屏收敛为 **3 格核心状态带（服务 / 备份 / 成片与磁盘）+ 生产流水线节点画布 + 精简明细面板**。
- **节点连线流水线画布成为主视觉**：按账本真实出现过的阶段自动排布节点（未使用的 `baobiao` 不占位置），节点间用带流向箭头的连线串联（过闸走实线、未走通走灰虚线）；每个节点直接展示该步**最终版产物的真实正文摘要**与过闸/星级状态，当前任务最近落盘的阶段高亮为「最新」并标记当前执行位置；点击节点右侧滑出抽屉查看完整正文与全部技术字段（Agent、模型、耗时、字节、风险、备注、复制评分命令）。画布上方可切换任意任务，默认定位到有成片产物的真实任务。
- **明细面板大幅减列并默认去重**：默认「任务列表」仅 4 列（任务 / 圆点阶段进度 / 最近运行 / 在画布查看），点任务行直接联动上方流水线画布；切到「运行明细」仅 6 列（时间 / 任务 / 阶段 / 闸门 / 评分 / 正文），默认筛选「最终版」屏蔽历史重跑刷屏，可一键切换全部、待评分、未过闸或关键词搜索。顶部汇总统计合并为一行小字。
- **低频信息全部默认折叠（`<details>`）**：评分与整改提醒只统计 `isFinal` 最终版（避免把已被取代的历史低分误报为待办），环境、媒体（保留 `id="mediaGrid"` 容器）与团队明细收进折叠区，能力不丢、平时不占屏幕；折叠区内不再展示本机绝对路径字符串，保持脱敏一致。
- **文档同步**：更新 `README.md` 功能特性与 `docs/架构说明.md` 验证步骤描述；验收检查项保持不变。
- **实测验证**：`index.html` 104.3 KB（75 条记录 / 26 份正文内嵌），`node --check` exit 0，JS 引用 ID 与 HTML `id` 静态核对 0 缺失；Edge `--headless=new`（独立临时 profile，无窗口）真实 DOM 事件 E2E **31/31 通过**（默认 3 格状态带 / 折叠收起、7 节点与 6 连线、唯一「最新」高亮、节点点击弹抽屉与 Esc 关闭、Tab 切换、4 种筛选与搜索、任务行点击联动画布与下拉切换、折叠区内媒体/环境/团队卡片完整渲染）；`selftest -SkipRuntime` 21/21、`selftest` 23/23、`verify-acceptance` 33/33、`test-gates` 全过、`status.ps1` exit 0。测试期间 00:32:59 看门狗自动处置一次 Gateway 不健康并 `task-started` 自愈（76s 恢复），此后持续健康无再重启。

## 0.6.8 — 2026-12-23 23:35（修复 Gateway 15 分钟反复掉线与 VBS 假完成互杀：官方托管 + 看门狗防并发/假 Running 自愈 + 自动备份校验）

### 根因定位（基于现场日志、进程状态与源码核对的完整闭环）

三天以来 `watchdog.log` 显示 Gateway 每 15 分钟被重启一次、时常 180s `still unhealthy`，以及开机后 `watchdog.ps1` 进程“凭空消失”，并非单一原因，而是四个机制错位叠加：

1. **`OpenClaw Gateway` 计划任务缺失，导致 `--task-supervisor` 在非托管环境下运行**：`gateway.cmd` 携带 `--task-supervisor`、`OPENCLAW_SERVICE_MARKER=openclaw`、`OPENCLAW_WINDOWS_TASK_NAME=OpenClaw Gateway`，其设计前提是“由 Task Scheduler 直接持有并等待 supervisor 进程，父进程退出即关闭 Job Object 回收整棵子树”（见 OpenClaw `task-supervisor` 源码注释）。但当时系统里根本没有这个计划任务（曾报 Access denied），改由启动文件夹 `FDE Gateway.vbs` 和 `fde-gateway.vbs` 以三层不等待嵌套拉起，导致：
   - OpenClaw 自身判断服务状态失真（`openclaw gateway status` 显示 `Scheduled Task (missing)`、`Runtime: stopped`，但 18789 上有游离进程）；
   - 多重派生（supervisor → service-child-relay → cmd → node）使冷启动在 80–128 秒之间大幅波动，超出原看门狗 150s 启动判定 / 180s 恢复预算；
   - 多个游离实例并存时，新实例绑定端口前的 `cleanStaleGatewayProcessesSync` 会对旧实例执行 `taskkill /T`，配合不带 `/F` 的终止方式使批处理收到 `Ctrl+C`/`CTRL_CLOSE` 后卡在 `终止批处理操作吗(Y/N)?`，形成 `watchdog.log` 里每轮都要清理的僵尸 `gateway.cmd` 包装壳（node 早没了、锁已释放，只剩 cmd 卡在提示符）。
2. **VBS 使用 `sh.Run(..., 0, False)` 造成“假完成”，计划任务 `IgnoreNew` 完全失效**：`wscript.exe` 调用后立即返回 0，任务立刻回到 `Ready`、显示 `LastTaskResult=0`。实测 `watchdog.log` 22:19–22:22：开机补跑（`StartWhenAvailable`）的看门狗 A 还在 180s 等待循环里（22:19:48 `gateway process is starting, wait instead of restart`），22:22:45 定时触发的看门狗 B 因任务显示 Ready 被放行，22:22:54 直接把 A 刚拉起的进程杀掉（`stopped stale gateway wrapper cmd`），同时 A 超时退出 `1`——解释了为什么看门狗中途消失、为什么刚恢复的 Gateway 几分钟后又消失。
3. **双 Ollama 自启抢 11434**：启动文件夹 `Ollama.lnk`（`ollama app.exe`）与计划任务 `FDE Ollama Serve`（直接 `ollama.exe serve`）在登录时同时拉起 Ollama，失败一方被控制台关闭终止，`LastTaskResult=3221225786`（`0xC000013A`）。
4. **备份缺乏自动完整性校验**：主镜像每 6h 正常，但全量 SHA256 校验上次运行停在 12-17；同时外部 VBS/任务定义不在 git 内，容易漂移后无人察觉。
5. **官方托管下偶发的“无声全灭 + cmd 卡 Y/N”机理与假 `Running` 恢复盲区**：实测在官方 `gateway.vbs` 托管、看门狗未干预的窗口（22:51:59–22:53:10）仍观测到一次两个 node 同时消失、`wscript`/`cmd.exe` 存活且 `cmd` 停在 `终止批处理操作吗(Y/N)?` 的事件（无 WER 崩溃报告，机器内存仅剩约 2GB 空闲）。源码核对（`task-supervisor` + `service-child-windows-job-anchor`）确认了该现象的完整物理链条：外层 `--task-supervisor` 所属控制台收到 Ctrl 类事件 → `cmd.exe` 中断批处理、终止当前 node 子进程并停在 `Y/N` 无限期等输入 → 外层 node 消失导致 job-anchor 的 IPC 断开（`parent-lost`）→ anchor 调 `TerminateJobObject` **原生硬杀 Job 内的内层 gateway**（不触发任何 JS exit/signal 日志）→ 锚点干净退出，留下 `wscript`+`cmd` 外壳与永远的假 `Running`。而 OpenClaw 自带的计划任务重启脚本（`relaunchGatewayScheduledTask`）只要查到任务 `State -eq 'Running'` 就直接跳过 `schtasks /Run`（自删退出），对这种假 `Running` 完全无恢复能力。因此必须靠外部看门狗以 **HTTP `/health` 实测**而非任务状态作为判据，并缩短发现周期。

### 变更

- **恢复 OpenClaw 官方计划任务托管**：执行官方 `openclaw gateway install --force` 安装 `OpenClaw Gateway` 任务（`LogonTrigger` 登录自启、`IgnoreNew`、失败每 1 分钟重试共 3 次；Action 指向官方 `~\.openclaw\gateway.vbs`，官方实现正是 `WScript.Quit sh.Run(..., 0, True)`）。归档移除启动文件夹中重复的 `FDE Gateway.vbs`，消除双自启。现在 `openclaw gateway status` 显示 `Service: Scheduled Task (registered)`、`Runtime: running (...)`、`Connectivity probe: ok`。
- **启动器 VBS 收编进仓库（`scripts/launchers/`）并修复假完成**：
  - `watchdog.vbs` / `backup.vbs` / `verify-backup.vbs`：统一 `Run(..., 0, True)` 隐藏窗口并等待完成，`WScript.Quit rc` 透传真实退出码；项目根路径按 VBS 所在目录自动反推（不写死盘符路径）；强制 ASCII 无 BOM 编码避免 Windows Script Host 解析错误。`wscript.exe` 等待期间任务状态保持 `Running`，`MultipleInstancesPolicy=IgnoreNew` 和 `LastTaskResult` 真正生效。
  - `gateway.vbs`：统一走 `schtasks /run /tn "OpenClaw Gateway"`（`True` 等待并透传退出码，`IgnoreNew` 保证幂等），移除原先 `schtasks` 失败时以 `False` 直拉官方 `gateway.vbs` 的后备分支（避免绕过 `IgnoreNew` 造成重复实例抢锁）。
  - `scripts\install-scheduled-tasks.ps1`（新增，支持 `-DryRun`）：幂等注册/修复全部 5 个计划任务（`OpenClaw Gateway`、`FDE Watchdog`、`FDE Backup`、`FDE Backup Verify`、`FDE Ollama Serve`），同步旧 `D:\develop\fde-*.vbs` 为安全版本，清理重复登录启动项；执行前自动把原 VBS 与任务 XML 备份到 `archive\runtime-backup-<时间戳>/`。**新增两项防漂移硬约束**：① `OpenClaw Gateway` 的 Action 若不是官方 `~\.openclaw\gateway.vbs` 会自动纠正回官方，并确保 `IgnoreNew` / `ExecutionTimeLimit=PT0S` / 失败重试 3×1min（防止临时诊断脚本或外部改动残留导致脱管）；② `FDE Watchdog` 巡检间隔从 **15 分钟缩短到 5 分钟**（把任何残余外部偶发死亡或假 `Running` 的最坏自愈时间从 15 分钟压到 ≤5 分钟），同时所有有界周期任务设置**有限 `ExecutionTimeLimit`**（看门狗 10min、备份 2h、全量校验 30min）与 `RestartCount` 瞬时重试，避免某次卡死实例被 `IgnoreNew` 永久挡住后续触发。所有周期任务 XML 确认 `<Interval>` 且无限期重复。
- **`watchdog.ps1` 重构加固**（保留 `-DryRun` 公开参数）：
  - 新增跨进程非阻塞互斥锁 `Local\FDE.Watchdog.Mutex`（`Enter-FdeMutex`/`Exit-FdeMutex` 在 `fde-env.ps1` 中实现，`try/finally` 释放）：拿不到锁说明另一个看门狗正在工作，记 `skip: another watchdog instance is running` 后立即退出 0，绝不碰任何进程。
  - 健康探测改为“双探测”（首次失败隔 4s 再探），防止瞬时响应慢误杀；冷启动保护窗口提高到 240s（窗口内只等待不杀），重启后健康轮询预算提高到 240s。
  - 重启清理统一走 `Stop-FdeGatewayProcesses`：先 `schtasks /end`（Task Scheduler 经 Job Object 终止进程树），再对残留 gateway node 用 `taskkill /PID ... /T /F`（**始终带 `/F`**，不向控制台发 Ctrl+C），再清 `gateway.cmd` 包装与残留 `gateway.*.lock*`，最后通过 `Start-FdeGatewayManaged` 启动计划任务。
- **`fde-env.ps1` 公共函数与配置集中化扩充**：新增 `Get-FdeGatewayPort`、`Get-FdeGatewayTaskName`、`Get-FdeGatewayTask`、`Get-FdeGatewayProcesses`、`Stop-FdeGatewayProcesses`、`Start-FdeGatewayManaged`、`Enter-FdeMutex`、`Exit-FdeMutex`、`Resolve-FdeRunPath`；`fde.config.json` 新增 `launchers.gatewayTask`（`OpenClaw Gateway`）、`launchers.openclawEntry`（默认留空由安装脚本自动探测）与 `gateway.port`（18789），`launchers.gatewayVbs` 使用 `%FDE_ROOT%\scripts\launchers\gateway.vbs`（`Get-FdeConfig` 新增 `%FDE_ROOT%` 占位展开为当前仓库根目录，换盘迁移后配置无需改路径），`selftest.ps1` 同步断言 `gatewayVbs` 解析结果等于当前仓库内启动器路径。
- **合并上游开源脱敏提交并保持账本跨机器可用**：合入远端 MIT `LICENSE`、开源版 `README.md` 与全仓路径/标识脱敏提交（本机路径继续只放不入库的 `config/fde.local.json`）。修复脱敏把 `data/runs.jsonl` 的 `path` 写成未展开 `%USERPROFILE%...` 导致 `verify-acceptance.ps1` 第 3 节找不到文件的问题：入库账本 `path` 统一为仓库相对路径 `tasks/...`，`Add-RunRecord` 今后对项目内产物也只写相对路径，`Resolve-FdeRunPath` 同时兼容相对路径、本机绝对路径与历史外部绝对路径（自动回退提取 `tasks\` 段拼到当前仓库根），`build-dashboard.ps1` 与 `verify-acceptance.ps1` 均通过它读取正文/校验存在性，`selftest.ps1` 新增账本 `path` 不得含未展开 `%ENV%` 断言。
- **`open-workbench.ps1` / `start-team.ps1` 统一走 `Start-FdeGatewayManaged`**：计划任务已在 `Running` 时只等待不重复拉起（`-ForceRestart` 时先 `schtasks /end` 并等待任务状态离开 `Running` 再启动，防止 `IgnoreNew` 吞掉重启指令），冷启动等待窗口放宽到 240s。`watchdog.ps1` 拉起后 60s 若仍无 gateway node 进程会自动补发一次启动。
- **Ollama 登录启动去冲突**：新增 `scripts\start-ollama-serve.ps1` 作为 `FDE Ollama Serve` 任务的 Action（替代直接 `ollama.exe serve`）——先探测 `11434/api/tags`，已就绪立即退出 0（不与 `Ollama.lnk` 抢端口），未就绪且无 `ollama` 进程才带 `Set-FdeOllamaEnv`（Flash Attention + q8_0 KV cache）拉起并等待最长 60s。脚本不常驻，任务结果真实反映 Ollama 可用性（实测 `lastResult=0`，替换掉旧的 `3221225786`）。
- **备份防并发 + 自动校验**：
  - `backup-project.ps1` 新增 `Local\FDE.Backup.Mutex` 跨进程互斥（冲突时记日志并以退出码 2 跳过）；主镜像成功后默认自动调用 `verify-backup.ps1 -Quick -Sample 200`（清单全量 diff + 200 文件 SHA256），失败即返回退出码 1，可用 `-SkipVerify` 关闭。
  - 新增每日 `04:40` 计划任务 `FDE Backup Verify`，执行全量 `verify-backup.ps1`（全量 SHA256），消除“备份了但几周没校验”的盲区。
- **`status.ps1` 与自检**：
  - `status.ps1` 纳入监控 `OpenClaw Gateway`（缺失记为异常）与 `FDE Backup Verify`，`LastTaskResult` 显示友好说明（如 `运行中` / `尚未运行(新任务)` / `0(成功)` / `主备成功(第二目标未接入)`），并展示最近一条备份校验日志；外置离盘备份盘（K 盘）未接入或超期改为记“提醒”（计入 `warn` 而不再把整体判为异常退出 1，主备份异常才 exit 1）。
  - `selftest.ps1` 新增 4d 单测：跨进程互斥锁实际拦截验证、网关任务/端口配置断言、4 个仓库内 VBS 启动器统一禁止 `False`（含 `gateway.vbs`）与无 UTF-8 BOM 检查、`OpenClaw Gateway` Action 必须指向官方 `gateway.vbs`、`FDE Watchdog` 必须为 5min 巡检 + `IgnoreNew` + 10min 执行上限；`SkipRuntime` 自检项数 12 → 21（无本机计划任务的 CI 环境对任务项仅记 warn 不判失败）。

### 验证

- 计划任务行为实测：`FDE Watchdog` 启动后 0.7s 状态为 `Running`、1.7s 后 `Ready` 且 `lastResult=0`（wscript 确实在等脚本跑完）；`FDE Backup Verify` 运行中再次 `schtasks /run` 返回系统提示 `scheduled task "FDE Backup Verify" is currently running`（`IgnoreNew` 生效），完成后 `lastResult=0`，日志 `ok: mode=full, source=1641, backup=1641, checked=1641, missingInBackup=0, extraInBackup=0, diff=0`。
- 崩溃注入 + 双看门狗并发测试：杀掉 Gateway 并植入 `gateway.simcrash.lock.reclaim`/`.lock.sqlite` 假锁后，同时启动两个 `watchdog.ps1`——P1 抢到锁，自动清理 6 项锁残留并经计划任务 `task-started (OpenClaw Gateway)` 拉起，`recovered (42s)`，exit 0；P2 输出 `skip: another watchdog instance is running` 后立即 exit 0；恢复后 `/health` 为 `{"ok":true,"status":"live"}`，任务状态 `Running`，仅 1 个正常任务包装 cmd 壳（无 Y/N 僵尸壳）。
- 备份互斥测试：父进程持有 `Local\FDE.Backup.Mutex` 时子进程 `backup-project.ps1` 立即 exit 2（`another backup instance is running`），释放后正常；带自动校验的主备份实测 7.6s 完成（镜像 1.5s + 抽样校验），日志写入 `verify-ok`。
- 标准回归全绿：`selftest.ps1 -SkipRuntime` 21/21；`test-gates.ps1` 12/12；`verify-acceptance.ps1` 33/33；`status.ps1` exit 0（`关键项全部正常`，仅外置盘未接入提醒）；`open-workbench.ps1 -NoOpen` exit 0。
- 新看门狗对在线 Gateway 零干扰实测：`FDE Watchdog` 在 `23:01:20`、`23:16:20` 两次定时触发均约 3 秒完成、`lastResult=0`、不写重启日志、不触碰进程（高分辨率采样显示 `/health` 全程 1–4ms，Gateway PID 不变），彻底告别旧版每 15 分钟杀一次的循环；`install-scheduled-tasks.ps1` 对人为改歪到诊断脚本的 `OpenClaw Gateway` Action 实测能自动恢复官方 `%USERPROFILE%\.openclaw\gateway.vbs`，随后切换官方进程树启动耗时 51.3s 健康上线。
- 切换回官方进程树后最终回归：`selftest.ps1 -SkipRuntime` **21/21**、完整 `selftest.ps1` **23/23**（含 `Gateway live` 与 `Ollama 可用（8 个模型）`）、`test-gates.ps1` **12/12**、`verify-acceptance.ps1` **33/33**、`status.ps1` exit 0、`build-dashboard.ps1` 产出 `gatewayLive=true, gatewayTaskState="Running", verifyOk=true`，全套测试前后 Gateway 监听 PID 不变。5 分钟 `FDE Watchdog` 首次真实定时触发（`23:32:23`）`LastResult=0`、零干预。
- 官方树故障注入自愈实测：仅 `taskkill /F` 杀掉 node 进程制造掉线并遗留 4 个锁文件，运行正式 `watchdog.ps1` 自动清锁 → `task-started (OpenClaw Gateway)` → `recovered (43s)`、exit 0；恢复后 `gateway.cmd` 包装壳恰好 1 个、node 树 3 个且无诊断 `--require` 注入。另在 `Start-FdeGatewayManaged` 补了“`IgnoreNew` 下等待旧任务实例离开 `Running` 状态再 `Start-ScheduledTask`（上限 15s）”守卫，以及看门狗拉起后 60s 仍无进程时的自动补拉，消除调度器竞态空转。

## 0.6.7 — 2026-12-20 01:45（修复 Gateway 锁守卫卡死 + 守护自动清锁 + 模型显式注册 + 看板离盘备份）

### 变更

- **修复 Gateway 反复重启失败的根因（`.reclaim` 锁守卫残留）**：2026-12-19 15:52 起 watchdog 每 15 分钟拉起均失败，OpenClaw 日志为 `existing gateway did not become healthy after 30000ms | gateway already running; lock timeout after 5000ms`；根因是 12-18 23:08 被强杀进程遗留的 `%USERPROFILE%\.openclaw\tmp\openclaw\gateway.bc231918.lock.reclaim` 目录，`@openclaw/fs-safe` 对残留 guard 采取 fail-closed，导致后续 stale lock 回收永远失败，同时残留 3 个 `cmd.exe /c gateway.cmd` 包装进程。现场停止残留 cmd、删除守卫目录与旧锁文件后 `open-workbench.ps1 -NoOpen` exit 0，Gateway 恢复 live。
- **watchdog / open-workbench 自愈加固**：`scripts/fde.config.json` 新增 `gateway.lockDir`（默认 `%USERPROFILE%\.openclaw\tmp\openclaw`）；`fde-env.ps1` 新增 `Clear-FdeGatewayLockArtifacts`（仅清 `gateway.*.lock*` / `gateway.state.lock*`，保留 `device-identity.*.lock.sqlite`）与 `Stop-FdeStaleGatewayWrappers`；`watchdog.ps1` 重启 Gateway 前（确认无存活 gateway node 进程后）自动清理残留锁守卫与 cmd 包装并写日志，`open-workbench.ps1` 兜底启动时同样清理。
- **本地默认模型显式注册**：`%USERPROFILE%\.openclaw\openclaw.json` 的 local provider 补上 `qwen3-4b-32k`（`contextWindow: 32768`、`maxTokens: 4096`，与 Ollama `num_ctx 32768` 一致），`openclaw models list` 由未注册时的 `200k / local=no` 变为 `local/qwen3-4b-32k text 33k yes yes default`；改动前备份 `openclaw.json.bak-model-20261220-0142`。
- **看板运行环境卡补齐主/离盘备份与动态路径**：`build-dashboard.ps1` + `dashboard/template.html` 新增「离盘备份」卡（读取 `backup.secondaryDir` / `backup-secondary.log` / 24h 阈值，盘未接入显示「未接入」），「D 盘备份」改为通用「主备份」，FFmpeg 卡显示配置中的实际路径；重建 `dashboard/index.html`（75 条记录 / 26 份产出 / 100.9 KB）。
- **自检补齐**：`selftest.ps1` 新增 4c 网关残留锁清理单测（临时目录 fixture，断言清 gateway 锁且保留 device-identity 锁），跳过运行时自检项数 11 → 12；`docs/运维手册.md` 补充 `.reclaim` 锁排障与 watchdog 自动清锁说明，README、scripts/README 同步。

### 验证

- 故障复现：模拟强杀 gateway 进程并植入 `gateway.deadbeef.lock.reclaim` + `.lock.sqlite`，直接运行 `watchdog.ps1`：日志依次输出 `cleared stale gateway lock artifacts: gateway.deadbeef.lock.reclaim, gateway.deadbeef.lock.sqlite` → `restart issued: gateway via fde-gateway.vbs` → `recovered`，exit 0，耗时 95.3s；随后 `open-workbench.ps1 -NoOpen` exit 0（`Gateway: live   Ollama: ready`），`/health` 返回 `{"ok":true,"status":"live"}`。
- `Clear-FdeGatewayLockArtifacts` 单测 PASS（移除 reclaim 目录与 lock sqlite，保留 `device-identity.*.lock.sqlite`）。
- `openclaw models list`：`local/qwen3-4b-32k text 33k yes yes default`。
- `backup-project.ps1 -SkipSecondary` exit 0（1624 文件 / 45.3 MB / 2.2s，主备已刷新；K 盘当前未接入，跳过第二目标）；`build-dashboard.ps1` exit 0，看板内联 JS `node --check` exit 0；`selftest.ps1 -SkipRuntime` 12/12；`verify-acceptance.ps1` 33/33；`status.ps1` 仅剩「第二备份目标不可用（K 盘未接入）」1 项预期提醒。

## 0.6.6 — 2026-12-17 11:30（K 盘回归，启用离盘备份第二目标）

### 变更

- **K 盘回归，启用离盘备份**：外接 `Seagate Expansion` USB 移动硬盘（Disk 1，931.5 GB，独立于系统 NVMe，分区 K 433.5 GB / 可用 371.9 GB、L 498 GB）重新接入，`Get-Volume` 为 `Healthy/OK`，读写探针通过。本机覆盖配置 `config/fde.local.json`（`config/` 已 gitignore，不入库）设置 `backup.secondaryDir = %USERPROFILE%\FDE-backup`，`FDE Backup` 计划任务每 6 小时自动双写主备 `%USERPROFILE%\FDE-data\backup-current` 与离盘 `%USERPROFILE%\FDE-backup`；`status.ps1` 的“离盘备份未配置”提醒消失。
- **旧 `%USERPROFILE%\FDE` 保持原样**：2026-12-15 迁 K 时的 0.6.1 副本（HEAD `0836a07`，2522 文件 / 85.9 MB）不参与运行、不改动，作为历史副本留档；运行目录仍是 `.`，未回迁。
- **文档同步**：`README.md`、`docs/运维手册.md`、`docs/架构说明.md`、`docs/运行位置与迁移记录.md`（新增 §五 K 盘回归与离盘备份启用，单盘风险标记为已缓解）、`scripts/README.md` 更新备份现状与示例路径。

### 验证

- `backup-project.ps1 -DryRun` exit 0，同时列出主备与 `%USERPROFILE%\FDE-backup` 两个目标；`Get-FdeConfig` 读回 `secondaryDir=%USERPROFILE%\FDE-backup`。
- 正式双写 exit 0：主备 1624 文件 / 45.3 MB / 1.3s；离盘首次全量 1624 文件 / 45.3 MB / 16.3s（`backup-secondary.log` 记录 `ok-secondary`）。
- `verify-backup.ps1 -Backup %USERPROFILE%\FDE-backup -Quick` exit 0：`source=1624, backup=1624, checked=100, missingInBackup=0, extraInBackup=0, diff=0`（日志 `<备份盘>\backup-verify.log`）。
- 触发计划任务 `FDE Backup` 实测：`LastRunTime=11:28:47`、`LastTaskResult=0`，主备增量 0.5s、离盘增量 0.5s（robocopy=0），确认计划任务上下文正确读取本机覆盖配置。
- `status.ps1` exit 0：显示「离盘备份 %USERPROFILE%\FDE-backup 2426 个文件 最后 12-17 11:28（0 小时前）」，结论「关键项全部正常」，无提醒项。

## 0.6.5 — 2026-12-17 10:40（04 总时长偏差闸门 + 计划任务 Ollama 显存验证）

### 变更

- **健康探针超时放宽到 12s**：高负载/内存紧张时 Gateway `/health` 实测响应在 0.3–6s 波动，`status.ps1` 原来 4s 超时偶尔误报「Gateway 未响应」，`watchdog.ps1` / `selftest.ps1` 的 6s 超时也可能误判并触发无谓重启；三处探针统一改为 12s（连接被拒时仍是毫秒级失败）。
- **04 脚本设计闸门新增「总时长偏差 ≤ 上游预估 50%」**：`check-artifact.ps1` 从 03（`-Ref`）读「预估时长 N 秒」，与 04 表格时长列合计比较，偏差超 50% 直接 FAIL（`总时长 Xs 与上游预估 Ys 偏差 Z%（要求 ≤50%）`）；对应验收报告遗留项（防止上游 60 秒被压成 27 秒）。
- 新增回归 fixture `scripts/tests/fixtures/04-bad-duration.md`（8 镜合计 12s vs 上游预估 27s，偏差 56% → 期望 FAIL），`test-gates.ps1` 用例 11 → **12 个**；`verify-acceptance.ps1`、README、scripts/README、验收报告同步更新。
- 文档补记：GPU 环境变量对计划任务拉起的 Ollama 生效验证（`FDE Ollama Serve` / watchdog 拉起的 `ollama serve` 已继承 `OLLAMA_FLASH_ATTENTION=1`、`OLLAMA_KV_CACHE_TYPE=q8_0`，32k 上下文加载 5.27 GB 100% 显存）。

### 验证

- `test-gates.ps1` 12/12 通过；真实产物 `FDE-REAL-20261212-002/04-jiaoben.md` 复检：合计 46s、上游预估 53s、偏差 13% → PASS（新增检查项有输出）。
- 坏 fixture 实测 FAIL：`总时长 12s 与上游预估 27s 偏差 56%（要求 ≤50%）`。
- `selftest.ps1` 13/13、`verify-acceptance.ps1` 33/33（含 12 个 fixture）。
- 探针修正后 `status.ps1` 连续 3 次 exit 0（Gateway live / Ollama ready）；`watchdog.ps1 -DryRun` exit 0。

## 0.6.4 — 2026-12-16 23:40（GPU 全量卸载提速 + 备份第二目标 + 路径配置集中化）

### 变更

- **本地推理提速（Ollama GPU 全量卸载）**：Ollama 启用 Flash Attention + `q8_0` KV 缓存（用户级环境变量 `OLLAMA_FLASH_ATTENTION=1`、`OLLAMA_KV_CACHE_TYPE=q8_0`，并由 `fde-env.ps1` 的 `Set-FdeOllamaEnv` 在 `open-workbench` / `watchdog` / `start-team` 拉起 Ollama 前注入）。`qwen3-4b-32k`（`num_ctx=32768`）显存占用从 7.9 GB 降到 **5.7 GB**，`ollama ps` 由 `13%/87% CPU/GPU` 变为 **`100% GPU`**；短请求 eval 27 → **56.5 tok/s**，加载 22.8 → **8.8 s**。
- **备份第二目标（离盘/异地）**：`scripts/backup-project.ps1` 新增 `-SecondaryDestination <目录>` 与 `-SkipSecondary`，主镜像成功后再做一次 `robocopy /MIR`；第二目标未配置/不存在/robocopy 码 ≥8 时写 `backup-secondary.log` 并以 **exit 3** 退出（主备份不受影响）。退出码：0 成功 / 1 主备份失败 / 2 流水线忙 / 3 第二目标失败。本机只有一块 NVMe，`backup.secondaryDir` 默认留空（`status.ps1` 显示“未配置第二目标”提醒），插上外接盘后在 `config/fde.local.json` 写 `{"backup":{"secondaryDir":"<盘符>:\\FDE-backup"}}` 即可启用，或临时加 `-SecondaryDestination`。
- **路径配置集中化**：新增 `scripts/fde.config.json`（仓库默认：备份目录/日志、git/ffmpeg/ollama 路径、Gateway 启动器、Ollama 显存参数、健康检查与看板 URL）与 `scripts/fde-env.ps1`（`Get-FdeConfig` / `Resolve-FdeTool` / `Set-FdeOllamaEnv`）。12 个脚本（`status` / `open-workbench` / `watchdog` / `start-team` / `backup-project` / `verify-backup` / `restore-project` / `build-dashboard` / `build-publish-package` / `render-video` / `render-storyboard` / `verify-acceptance`）不再写死本机路径。覆盖顺序：`FDE_CONFIG` 环境变量指向文件 > `config/fde.local.json`（不入库，深度合并）> `scripts/fde.config.json`；字符串里的 `%LOCALAPPDATA%`、`%USERPROFILE%` 自动展开。

### 验证

- GPU 基准：改前 `ollama ps` 7.9 GB 13%/87% CPU/GPU、eval 27 tok/s、load 22.8 s；改后 5.7 GB 100% GPU、eval 56.5 tok/s、load 8.8 s。经 Gateway 端到端复测（`TEST-OPT-20261216-2300`，已清理）：单次调用 input 26112 / output 9088 tokens、约 366 s（~25 tok/s，此前 407 s / 5436 tokens ≈13.4 tok/s），总耗时 442 s——剩余时间主要被 4B 模型自带的 thinking 输出（5–9k tokens）吃掉；`--thinking off` 与 `/no_think` 对 Qwen3-4B 均无效。
- 实验并回滚：OpenClaw `agents.defaults.experimental.localModelLean=true` 能把输入从 26112 压到 14760（−43%）、首轮 171 s ≈36 tok/s，但小模型误触发 `tool_call` 进入工具调用死循环，总耗时超 7 分钟仍未完成；已改回 `false` 并重启 Gateway。改配置前备份 `openclaw.json.bak-lean-20261216-231612`。
- 备份实测：`-DryRun` exit 0（提示 secondary 未配置）；`-SecondaryDestination %USERPROFILE%\FDE-data\backup-secondary-test` exit 0（主 1623 文件/45.3 MB/2.0 s，第二目标 1623 文件/45.3 MB/5.4 s）；对该目录 `verify-backup.ps1 -Quick -Sample 50` → checked=50 diff=0；目标父目录不存在 → 主备份 ok、`warn: secondary backup target unavailable`、exit 3。测试目录与测试日志已删除。另修复：精简 PATH（无 System32）时 `robocopy` 无法解析却误报成功——改为 `Get-Command` 失败则回退 `%SystemRoot%\System32\robocopy.exe`，找不到或退出码为空/≥8 一律 exit 1；提交后重跑备份 1623 文件/45.3 MB/1.3 s，`verify-backup -Quick` checked=100 diff=0。
- 配置实测：全部 `.ps1` 语法 0 错误；`FDE_CONFIG` 临时文件覆盖（`secondaryDir=X:\offsite-backup`、`kvCacheType=q4_0`）读回一致；`status.ps1` exit 0（Gateway live、Ollama ready 8 模型、备份 2376 文件/81.2 MB、账本 75 条）。`FDE Ollama Serve` 计划任务拉起的进程是否继承新用户环境变量未验证，日常由 `open-workbench` 等脚本拉起时会显式注入。

## 0.6.3 — 2026-12-16 14:25（新增运行状态总览 status.ps1）

### 变更

- 新增 `scripts/status.ps1`：只读汇总项目盘/卷健康与剩余、Git 分支/HEAD/工作区/远端同步、Gateway `/health` 与 Ollama 模型数、3 个计划任务的 State/最近结果/下次运行、`%USERPROFILE%\FDE-data\backup-current` 文件数与 backup.log 时效、`runs.jsonl` 条数、看板产物时间、最近 3 个任务；关键项异常（Gateway/Ollama 掉线、盘不健康、备份超 8 小时）时退出码 1。
- README 目录树与「快速开始」、运维手册「每天怎么开工」补充 `status.ps1` 用法。

### 验证

- `status.ps1` 实测：项目根 `.`（D 盘 Healthy，可用 64.7 GB）、Git `master @ 9a1700d` 干净、Gateway live、Ollama ready(8 个模型)、FDE Backup/Watchdog Ready、备份 0 小时前、账本 75 条、看板 100 KB，退出码 0。
- 全部 `.ps1` 语法检查 0 错误；`selftest.ps1`（含运行时）13/13。
## 0.6.2 — 2026-12-16 14:20（项目恢复到 . + Gateway 冷启动加固 + VBS 编码修复）

### 变更

- **项目恢复到 `.`**：原 K/E 盘已不在系统中（机器只剩一块 NVMe 的 C/D 分区），从 `%USERPROFILE%\FDE-data\backup-current`（0.6.1 / HEAD `0836a07`）robocopy 恢复：**2342 文件 / 84,959,077 字节**源/目标一致，`.git` 历史完整、`origin git@github.com:WangyiGer/FDE.git` 未变。
- `openclaw.json` 的 9 条 `agents.entries.*.workspace` → `.\workspace-*`（改前备份 `openclaw.json.bak-d-migrate-20261216-135025`，9 个目录 `exists=True`）。
- `%LOCALAPPDATA%\Tools\fde-backup.vbs`、`fde-watchdog.vbs`、`fde-workbench.vbs`、`fde-run-06.cmd`、`fde-run-07.cmd`、`fde-run-real.cmd` 改为新项目根；重建启动文件夹 `FDE Gateway.vbs`；桌面快捷方式工作目录改为 `.`。
- 计划任务 `FDE Backup`（每 6 小时）、`FDE Watchdog`（每 15 分钟）在换盘后丢失，已重建为 Ready；`FDE Ollama Serve` 保持原样。
- **修复 VBS 启动器中文注释导致 Gateway 起不来**：`fde-gateway.vbs`、`fde-watchdog.vbs` 和启动项 `FDE Gateway.vbs` 首行是 UTF-8 中文注释，`wscript` 在中文 Windows 按 ANSI(GBK) 解析会把注释行与下一行 `Set sh = ...` 一起吞掉，报 `Object required: 'sh'`；这就是之前 open-workbench 显示 `Gateway: down` 的根因。5 个 VBS 全部改为纯 ASCII（英文注释），`cscript` 语法校验逐个通过。
- **`scripts/open-workbench.ps1`**：Ollama 等待 15→30s；Gateway 等待 20→150s（`-WaitSeconds` 可调）；检测到 Gateway 进程已在（冷启动中）时只等待不重复拉起；两者都在线返回 0、否则返回 1。
- **`scripts/watchdog.ps1`**：Gateway 进程创建不足 150s 视为冷启动中，只等待不杀；恢复轮询 90→180s。
- **`scripts/start-team.ps1`**：Gateway 拉起不再只依赖不存在的 `OpenClaw Gateway` 计划任务，任务缺失时依次回退 `fde-gateway.vbs` / `gateway.cmd`，进程已在时只等不重复拉起；等待 120→180s。
- 文档路径统一：README、架构说明、团队总览、运维手册、参考项目清单、`scripts/README.md` 及脚本注释里的 `%USERPROFILE%\FDE` 全部改为 `.`；`docs\运行位置与迁移记录.md` 新增「迁移 3：K 盘 → .」，并记入单盘风险与回滚步骤。

### 验证

- `selftest.ps1 -SkipRuntime` 11/11；`verify-acceptance.ps1` 33/33（含 Gateway live / Ollama 可用）；`smoke-test.ps1` 通过（封面 34.3 KB / 分镜动画 647.1 KB / 账本 75 条未写入）。
- 真实模型调用：`run-task.ps1 -TaskId TEST-MODEL-20261216-1405 -Stages wenan`（`local/qwen3-4b-32k`，经 Gateway + Ollama）产出 `02-wenan.md`（2.4 KB，7 行分段表 + 钩子/结构判断），耗时 474s；验证后已清理测试任务目录，账本保持 75 条。
- `open-workbench.ps1 -NoOpen` → `Gateway: live   Ollama: ready`（exit 0）；`watchdog.ps1 -DryRun` exit 0；全部 `.ps1` 语法检查 0 错误。
- Gateway 冷启动实测：杀掉全部 gateway 进程后 `wscript //B fde-gateway.vbs`，**88.5 秒**后 `/health` 返回 `{"ok":true,"status":"live"}`（`--task-supervisor` 先起 supervisor 再派生监听进程，期间 `/health` 拒绝连接）。
## 0.6.1 — 2026-12-15 10:30（桌面一键入口 + Ollama 自启修复）

### 变更

- 新增 `scripts/open-workbench.ps1`：先探 Ollama（`11434`）和 Gateway（`18789`），缺哪个拉哪个，然后打开线上看板；`-NoOpen` 只做健康检查。
- 新增 `%LOCALAPPDATA%\Tools\fde-workbench.vbs`（隐藏窗口跑上面的脚本）与桌面快捷方式 **「FDE 数字员工团队」**（`wscript //B` → VBS，工作目录 `%USERPROFILE%\FDE`）。
- **修 `FDE Ollama Serve` 计划任务**：原动作把引号包进了 `Execute`（`"…\ollama.exe"`），且只有一个 2026-12-12 23:58 的一次性触发器，所以 `LastTaskResult=1`、永不重跑。改为 `Execute=ollama.exe`、`Arguments=serve`、触发器 `AtLogOn`、`MultipleInstances=IgnoreNew`、不设执行时限。
- README 目录树与「快速开始」、运维手册「每天怎么开工」补上一键入口说明。

### 验证

- `open-workbench.ps1 -NoOpen` 输出 `Gateway: live   Ollama: ready`，退出码 0。
- 任务改完后 `Get-ScheduledTask` 触发器类型为 `MSFT_TaskLogonTrigger`，`FDE Ollama Serve` 为 Ready；Ollama 当前 8 个模型可用。

## 0.6.0 — 2026-12-15 10:10（整体迁到 K 盘，去掉盘符硬编码）

### 变更

- **项目根从 `<旧盘>\FDE` 迁到 `%USERPROFILE%\FDE`**：E 盘（USB 机械盘）坏块与 UASPStor 重置导致 Gateway 无法稳定监听，K 盘为本地 `Healthy` 盘、约 374.6 GB 空闲。复制后校验 2463 个文件 / 85.8 MB，`.git` 历史完整（HEAD `720c515`）。
- `openclaw.json` 的 9 条 `agents.entries.*.workspace` 改为 `%USERPROFILE%\FDE\workspace-*`，改前备份 `openclaw.json.bak-k-migrate-20261215-094343`。
- **脚本不再写死盘符**：`backup-project.ps1`、`build-dashboard.ps1`、`start-team.ps1`、`verify-backup.ps1` 统一按 `$PSScriptRoot` 反推所在卷；看板元信息键 `eHealth/eFreeGB` → `drive/driveHealth/driveFreeGB`，`template.html` 的 `renderEnv()` 同步改为动态盘符。
- `watchdog.ps1` 的 Gateway 重启分支改为「计划任务存在才 `schtasks`，否则杀 `gateway --port 18789` 僵尸进程 + `wscript //B fde-gateway.vbs`，最后兜底 `cmd /c gateway.cmd`」。
- 新增 `fde-gateway.vbs` 与启动文件夹 `FDE Gateway.vbs`：`OpenClaw Gateway` 计划任务因 ACL 残留无法重建（Access denied），改用登录自启。
- `fde-backup.vbs`、`fde-watchdog.vbs` 路径改为 `%USERPROFILE%\FDE\scripts\...`；`FDE Backup`、`FDE Watchdog` 两个计划任务已重建并 Ready。
- 文档全量对齐 K 盘：README、架构说明、团队总览、运维手册、`scripts/README.md`、参考项目清单，`docs\运行位置与迁移记录.md` 重写为「D→E→K」两次迁移的完整记录。

### 验证

- Gateway `/health` → `{"ok":true,"status":"live"}`；`openclaw status` 显示 Agents 9、sessions 82。
- 9 个 workspace 目录逐个 `Test-Path` 为 True；4 个改动脚本 `Parser::ParseFile` 语法全 OK。
- `FDE Backup` 实跑 `LastTaskResult=0`，日志 `2026-12-15 09:50:20 ok: source=1618 files, backup=1618 files, 45.2 MB`。
- `selftest.ps1 -SkipRuntime` 与 `verify-acceptance.ps1` 在 K 盘复跑通过（详见本轮验收记录）。

## 0.5.9 — 2026-12-13 04:22（旁白按 04 时长压缩）

### 变更

- **修复旁白版超过 06 规格**：62 秒自然语速会让成片到 68.8 秒，超过 06 的 49 秒上限；`render-storyboard.ps1` 现在默认按 04 每镜时长做 `atempo` 压缩（目标 = 镜长 - 0.2 秒，超过 2 倍自动串联多段），再 `apad` 补满画面。
- 默认 TTS 语速从 `Rate=3` 调到 `Rate=6`，减少压缩倍率（自然语速版 54.1 秒，压缩后 48.0 秒，最大单镜压缩 1.68x，不再出现 2.33x 的急促感）。
- 新增 `-NoFitNarration` 保留原来的自然语速和自动延长画面行为。
- 压缩后的旁白版与静音版同为 48 秒（2 秒片头 + 46 秒正片），字幕时间轴同步落在 48 秒内。
- 发布包优先使用压缩后的旁白版。
- 验收新增“旁白分镜不超过 49 秒”，总数到 33。

### 验证

- 真实任务旁白版从 68.8 秒降到 **48.0 秒**（47.97 秒实测），30fps，1.3 MB；默认语速 Rate=6 下压缩倍率 1.02x–1.68x，超高倍率镜已用多段 `atempo` 串联。
- 验收 33/33、自检 11/11。

## 0.5.8 — 2026-12-13 04:16（片头动效）

### 变更

- **06 片头不再用静帧**：`render-storyboard.ps1` 新增 `New-TitleSegment`，把 05 封面做成 2 秒缓慢推近（1.0→1.06 倍）+ 0.4 秒淡入/淡出，再拼进分镜动画。
- 片头仍保持 2 秒、30fps、1080x1920，SRT 时间轴不变。
- 文档同步片头动效说明。

### 验证

- 真实任务静音/旁白分镜重出：48.0 秒 / 68.8 秒，30fps，片头帧前后哈希不同（确认有位移）；发布包同步重打。

## 0.5.7 — 2026-12-13 04:12（看板媒体与发布面板）

### 变更

- **`build-dashboard.ps1` 新增媒体快照**：扫描最新含 06 产物的任务，注入 `META.media`（旁白/静音时长与 fps、封面/字幕大小、发布包大小、任务号和更新时间）。
- **`dashboard/template.html` 新增“媒体与发布”面板**：四张环境卡展示旁白分镜、静音分镜、封面/字幕、发布包；数据随看板构建刷新。
- 验收新增“看板包含媒体面板”检查，总数到 32。
- 文档同步验收报告。

### 验证

- 看板重新生成 99.9 KB，`META.media` 读到真实任务：旁白 68.8 秒/30fps/1.8 MB、静音 48.0 秒/30fps/0.6 MB、封面 34.3 KB、字幕 0.4 KB、发布包 1.6 MB。
- 看板 JS 通过 `node --check`。

## 0.5.6 — 2026-12-13 04:05（对齐 06 的 30fps 交付规格）

### 变更

- **`render-storyboard.ps1` / `render-video.ps1` 新增 `-Fps`，默认 30**（支持 24/25/30）；片段归一化、最终合成、封面预览统一使用该帧率，修正此前实际 25fps 与 06 交付规格 30fps 不一致的问题。
- 验收新增“旁白分镜为 30fps”检查；真实任务重新生成 `06-preview.mp4`、`06-storyboard.mp4`、`06-storyboard-voice.mp4`，发布包同步重建。
- 文档同步验收报告与架构说明。

### 验证

- `ffmpeg -i` 确认旁白分镜为 1080x1920、30fps、68.79 秒、AAC 48 kHz。
- `verify-acceptance.ps1`：**31/31 通过**；发布包 1,633.5 KB。

## 0.5.5 — 2026-12-13 04:00（片段模式字幕烧录）

### 变更

- **`render-storyboard.ps1` 新增 `-BurnSubtitles`**：仅在有外部片段时用 ffmpeg `subtitles`/libass 把同名 SRT 烧到画面底部（白字黑描边）；输出 `*-subbed.mp4`，信息卡模式自动跳过，避免叠字。
- **`run-task.ps1` 新增 `-BurnSubtitles`** 并透传到 06；旁白失败退回静音分镜时同样带上该开关。
- **`build-publish-package.ps1` 优先选择 `*-subbed.mp4`**，没有则回退旁白版/静音版/封面预览；SRT 自动去掉 `-subbed` 后缀匹配原字幕。
- 文档同步 README 2c、运维手册、架构说明、`scripts/README.md`。

### 验证

- 临时任务 `SMOKE-BURN-*`：2 镜 testsrc2/smptebars 片段 + 7 镜信息卡，`run-task -Stages jianji -NoLedger -Narrate -BurnSubtitles` 生成 68.8 秒旁白版和 4.6 MB 烧录版；抽帧确认字幕在画面底部，测完删除。
- 无片段任务仍走信息卡，`-BurnSubtitles` 自动跳过，不影响既有静音/旁白流程。

## 0.5.4 — 2026-12-13 03:55（外部片段混合拼接）

### 变更

- **`render-storyboard.ps1` 新增 `-MediaDir/-ForceCards`**：按镜头查找 `SN-01.mp4`、`shot-01.mp4`、`01.mp4` 等命名；有片段时统一到 1080x1920/25fps，按 04 镜长裁剪或循环；缺片段的镜继续用信息卡。
- 片段原声默认丢弃，统一走旁白轨或静音轨；`-ForceCards` 可强制全信息卡。
- `run-task.ps1` 的 06 自动出片会优先使用任务目录下 `media/`，无需额外参数。
- 文档同步 README 2c、运维手册、架构说明、`scripts/README.md`。

### 验证

- 临时任务 `SMOKE-CLIP-*`：前 2 镜用 testsrc2/smptebars 片段，其余 7 镜信息卡，输出 1080x1920、48.0 秒、H.264 + AAC；第 3 秒抽帧确认是片段画面，测完删除。

## 0.5.3 — 2026-12-13 03:50（SRT 字幕与发布包）

### 变更

- **`render-storyboard.ps1` 同步输出 SRT**：按实际画面时长生成同名 `.srt`，片头有封面时从第 2 秒开始；静音版和旁白版各一份。
- **新增 `scripts/build-publish-package.ps1`**：读取 07 标题/标签/平台/时间窗，优先用旁白版视频，连同封面、SRT、发布说明、`manifest.json` 收进 `publish/`，并压缩为 `FDE_<任务号>_publish.zip`。
- **`run-task.ps1` 07 过闸后自动打发布包**；发布包脚本失败只提示，不阻断 07 计划产出。
- **验收扩到 30 项**：新增旁白 SRT 与发布包/manifest 检查。
- 文档同步 README 2d、运维手册、架构技术栈、`scripts/README.md`、验收报告。

### 验证

- 真实任务 `FDE-REAL-20261212-002`：生成 `06-storyboard.srt`、`06-storyboard-voice.srt` 和 1.6 MB 发布包；包内 video/cover/subtitles/发布计划/发布说明/manifest 齐全。
- 07 自动打包冒烟：临时任务 `SMOKE-PKG-*` 走 `-Stages fabu -NoLedger`，闸门 PASS、发布包 1.6 MB，测完删除。
- `verify-acceptance.ps1`：**30/30 通过**。

## 0.5.2 — 2026-12-13 03:45（中文旁白分镜）

### 变更

- **`render-storyboard.ps1` 增加 `-Narrate/-Voice/-Rate/-Volume`**：用 Windows `System.Speech` 逐镜合成中文旁白 WAV，按音频时长延长画面，`apad` 补静音后拼成旁白总轨，输出 `06-storyboard-voice.mp4`；默认音色 `Microsoft Huihui Desktop`、`Rate=3`。
- **`run-task.ps1` 增加 `-Narrate`**：06 过闸后自动出旁白版；旁白链路失败时先退回静音 `06-storyboard.mp4`，再退回封面预览。
- **`smoke-test.ps1` 增加 `-Narrate`**：可端到端验证 05 封面 → 06 旁白分镜链路，仍然不写账本、测完清理。
- 文档同步 README 2c、运维手册、`scripts/README.md`。

### 验证

- 真实任务 `FDE-REAL-20261212-002` 旁白版：9 镜、68.8 秒、1.7 MB、AAC 48 kHz 立体声；保留为 `06-storyboard-voice.mp4`，删除 93.1 秒慢速试片。
- `smoke-test.ps1 -Narrate` 通过：05 封面 34.3 KB、06 旁白分镜 1.78 MB、账本 75 条、测试目录已清理。

## 0.5.1 — 2026-12-13 03:35（冒烟测试 / 环境看板 / CI）

### 变更

- **`run-task.ps1` 增加 `-NoLedger`**：冒烟模式不写 `data/runs.jsonl`；05/06/07 三条脚本生成分支都生效，06 分支同时补上 `Render-Preview` 调用（此前只生成剪辑清单，不出分镜动画）。
- **新增 `scripts/smoke-test.ps1`**：复制真实任务 03/04 到临时 `SMOKE-MEDIA-*`，用 `run-task -NoLedger -Stages fengmain,jianji` 验证 05 封面 + 06 分镜链路，断言账本行数不变；成功自动清理，失败保留目录。
- **看板新增“运行环境”面板**：E 盘健康/剩余、D 盘备份时效、ffmpeg、Git 远端与当前提交；构建时快照，不依赖浏览器网络。
- **新增 GitHub Actions** `.github/workflows/ci.yml`：`windows-latest` 跑 11 个闸门 fixture + `selftest.ps1 -SkipRuntime`。
- 文档同步：README 6b、运维手册“媒体冒烟与验收”、`scripts/README.md`。

### 验证

- `smoke-test.ps1` 通过：05 封面 34.3 KB、06 分镜 580 KB、账本保持 75 条，测试目录已清理。
- 看板重新生成：75 条记录 / 26 份产出 / 98.1 KB，注入 `system` 块；E 盘 `Warning`、备份 0.1 小时前、ffmpeg 可用、Git `c442ce2`。
- 静态自检 11/11；完整验收待本轮重跑。

## 0.5.0 — 2026-12-13 03:28（验收覆盖媒体产物）

### 变更

- `verify-acceptance.ps1` 新增 3 项媒体检查：`05-cover.png` >10 KB、`06-storyboard.mp4` >100 KB、`ffmpeg` 可用；验收从 24 项扩到 **27 项**。
- `docs/真实端到端验收报告.md` 增加“媒体产物”一节与检查项说明。

### 验证

- `verify-acceptance.ps1 -SkipRuntime`：25/25；含运行时 27/27，失败 0。

## 0.4.9 — 2026-12-13 03:22（06 分镜动画）

### 变更

- **新增 `scripts/render-storyboard.ps1`**：解析 04 七列表格（镜号/景别/画面/动作/口播/字幕/时长），每镜离屏渲染一张 1080x1920 信息卡，片头用 `05-cover.png`，按每镜时长拼成 animatic MP4。
- **`run-task.ps1` 优先出分镜动画**：06 过闸后先调 `render-storyboard.ps1` 生成 `06-storyboard.mp4`；没有 04 分镜时退回 `render-video.ps1` 的 8 秒封面预览。
- 临时帧放 `%TEMP%`，默认生成后删除，不往项目里留垃圾。
- 文档同步：README 2c、运维手册流水线节、架构说明、`scripts/README.md`。

### 验证

- 真实任务 `FDE-REAL-20261212-002` 生成 `06-storyboard.mp4`：0.6 MB，48.0 秒（片头 2 秒 + 9 镜 46 秒），1080x1920，H.264 + AAC 静音轨，25 fps。
- 抽帧核对 shot-01/shot-03：标题、景别、画面、动作、字幕、口播、时长均在版内，无重叠。

## 0.4.8 — 2026-12-13 03:12（06 动态预览片）

### 变更

- **FFmpeg 落地**：从 PyPI `imageio-ffmpeg` wheel 提取 `ffmpeg.exe` 到 `%LOCALAPPDATA%\Tools\ffmpeg\`（9.0.2 essentials，105 MB），含 libx264/AAC/zoompan/drawtext，不再依赖慢速 GitHub 下载。
- **新增 `scripts/render-video.ps1`**：05 封面图 → 8 秒 1080x1920 MP4，封面缓慢推近 + 淡入淡出，H.264 + AAC 静音轨，`+faststart`。
- **`run-task.ps1` 接入预览片**：06 过闸（非 FAIL）且同目录有 `05-cover.png` 时自动生成 `06-preview.mp4`；失败只提示，不影响剪辑清单。
- 文档同步：README 2c、运维手册流水线节、架构说明技术栈、`scripts/README.md`。

### 验证

- 真实任务 `FDE-REAL-20261212-002` 生成 `06-preview.mp4`：0.6 MB，8.00 秒，1080x1920，H.264 High + AAC stereo，25 fps。
- 抽帧核对封面标题/配色/版式正常。

## 0.4.7 — 2026-12-13 03:06（备份排除运行期记忆）

### 变更

- **备份一致性修复**：`backup-project.ps1` / `verify-backup.ps1` 排除 `workspace-*\memory` 与 `DREAMS.md`。这些文件由 Gateway 持续写入，备份时会出现“源有备份无 / SHA256 差异”的假失败。
- 清理 `%USERPROFILE%\FDE-data\backup-current` 中旧记忆副本，保持镜像干净。

### 验证

- 2026-12-13 03:04 备份：1602 源文件 / 1602 备份文件 / 40 MB / 3.6 秒。
- 全量校验：1602 检查，`missingInBackup=0`、`extraInBackup=0`、`diff=0`。

## 0.4.6 — 2026-12-13 02:52（05 自动出封面图）

### 变更

- **`run-task.ps1` 接入封面渲染**：05 过闸（非 FAIL）后自动调用 `render-cover.ps1`，输出同目录 `05-cover.png`；模型路径与脚本生成路径都生效。渲染失败只提示，不影响文字方案。
- 文档同步：README 2b、运维手册流水线节、`scripts/README.md`。

### 验证

- `run-task.ps1` 语法解析通过；`render-cover.ps1` 对真实任务已产出 1080x1920 PNG。
- 未用真实任务重跑 05，避免覆盖既有最终记录 #73。

## 0.4.5 — 2026-12-13 02:49（05 真出封面图）

### 变更

- **新增 `scripts/render-cover.ps1`**：读 `05-fengmain.md` 的主标题、副标题、主色、背景色，用 `System.Drawing` 离屏渲染 1080x1920 PNG；标题优先整行显示，放不下才自动换行；默认输出同目录 `05-cover.png`。
- 文档同步：`scripts/README.md`、运维手册流水线节。

### 验证

- 对真实任务 `FDE-REAL-20261212-002` 生成 `05-cover.png`：1080x1920、34.3 KB。
- 主标题「FDE 先看岗位要求」整行显示，副标题「练完能讲清需求」，配色来自 05 的 `#F5C451` / `#0B1220`。

## 0.4.4 — 2026-12-13 02:46（恢复脚本与演练）

### 变更

- **新增 `scripts/restore-project.ps1`**：从 `%USERPROFILE%\FDE-data\backup-current` 恢复到指定目录；默认目标非空拒绝覆盖（`-Force` 才覆盖）；恢复前做 100 文件抽查；可 `-RunSelftest` 恢复后跑静态自检；恢复后不会自动改 `openclaw.json`。
- 文档同步：`scripts/README.md`、运维手册备份节。

### 验证

- 演练恢复到 `%USERPROFILE%\FDE-data\restore-drill-20261213`：1646 个文件，2.9 秒。
- 恢复目录 `selftest.ps1 -SkipRuntime`：11/11 通过（目录、语法、账本 75 条、06/07 闸门、fixtures、看板）。
- 演练目录测完已删除，未进入 git。

## 0.4.3 — 2026-12-13 02:43（开工自检加存储与备份）

### 变更

- **`start-team.ps1` 新增 `[0/4] 存储与备份`**：启动时先打印 E 盘 `HealthStatus` 与剩余空间；读 `%USERPROFILE%\FDE-data\backup.log` 判断最近备份是否超过 8 小时；再调 `verify-backup.ps1 -Quick` 抽查 100 个文件。任何一项异常只打印警告，不阻断启动。
- 文档同步：`scripts/README.md`、运维手册“每天怎么开工”。

### 验证

- 实跑 `start-team.ps1`：`E 盘 Warning，剩余 147.2 GB`、`最近备份 0 小时前`、`备份抽查 100 个文件：通过`；Ollama、Gateway、配置校验、9 个 Agent 均正常。

## 0.4.2 — 2026-12-13 02:39（备份校验工具）

### 变更

- **新增 `scripts/verify-backup.ps1`**：先比对源/备份文件清单（源有备份无、备份有源无），再逐文件 SHA256；不创建临时目录；支持 `-Quick -Sample 100` 抽查；日志 `%USERPROFILE%\FDE-data\backup-verify.log`，退出码 0/1/2。
- **文档同步**：`scripts/README.md`、运维手册备份节补充校验命令。

### 验证

- 全量校验：1645 个文件，`missingInBackup=0`、`extraInBackup=0`、`diff=0`。
- 快速抽查：100 个文件，`missingInBackup=0`、`extraInBackup=0`、`diff=0`。

## 0.4.1 — 2026-12-13 02:35（E 盘带病运行保护）

### 变更

- **新增 `scripts/backup-project.ps1`**：把 `<旧盘>\FDE` 用 `robocopy /MIR` 镜像到 `%USERPROFILE%\FDE-data\backup-current`，排除 `_scratch`、`archive\logs`、`*.log`；检测到 `run-task.ps1` 正在跑时跳过（退出码 2），日志写 `%USERPROFILE%\FDE-data\backup.log`。
- **新增计划任务 `FDE Backup`**：每 6 小时经 `%LOCALAPPDATA%\Tools\fde-backup.vbs` 隐藏窗口运行；可 `schtasks /delete /tn "FDE Backup" /f` 停用。
- **文档同步**：README 常用命令、运维手册备份节、团队总览风险节、迁移记录均补充项目级备份说明。

### 验证

- 首次镜像：1644 个文件 / 40.1 MB，34 秒，`robocopy=1`。
- 计划任务立即触发：增量 0.4 秒，`LastTaskResult=0`，日志 `%USERPROFILE%\FDE-data\backup.log` 记录 source/backup 文件数一致。
- 随机抽 30 个备份文件与源文件做 SHA256 比对，0 差异。

## 0.4.0 — 2026-12-13 02:30（迁至 <旧盘>\FDE）

### 变更

- **项目根从 `%USERPROFILE%\FDE-data\root` 迁到 `<旧盘>\FDE`**：`robocopy /MIR` 同步后逐文件 SHA256 比对，1717 个文件全部一致（唯一差异是复制中的日志）。
- **9 个 Agent workspace 切到 E 盘**：改 `openclaw.json` 中 9 处 `workspace`，Gateway 热加载生效；`openclaw agents list` 显示全部指向 `<旧盘>\FDE\workspace-*`。`agentDir` 保持 C 盘。
- **外围运行文件同步**：`%LOCALAPPDATA%\Tools\fde-watchdog.vbs`、`fde-run-06/07/real.cmd` 内路径改到 `<旧盘>\FDE`；`start-team.ps1` 提示同步更新。
- **修复 `selftest.ps1` 的“最近任务”选择**：原来按任务目录 `LastWriteTime` 排序，镜像复制刷新目录时间后会误选旧任务 `DEMO-20261212-004` 并报 06/07 闸门失败；改为从 `runs.jsonl` 取每阶段最新一条 `gate=PASS` 且非“被 #/误触发”的记录，再校验对应任务。
- **新增 `docs/运行位置与迁移记录.md`**：记录当前根、E 盘硬件风险、验证结果与回滚步骤。

### 验证

- `selftest.ps1`（含运行时）：13 项全过（Gateway live、Ollama 8 个模型）。
- `verify-acceptance.ps1 -SkipRuntime`：22 项全过（02–07 六段、六段闸门、最终记录 #55/#61/#66/#73/#70/#74、11 个 fixture、看板）。
- `openclaw agents list`：9 个 Agent，Workspace 均为 `<旧盘>\FDE\workspace-*`。

### 风险

- E 盘卷仍 `Dirty / Spot Fix Needed`，`chkdsk` 未完成，重负载时 USB 桥会重置；`%USERPROFILE%\FDE-data\root` 保留为回滚备份，未删除。

## 0.3.3 — 2026-12-13 凌晨（验收复核 + 看板最终版）

### 变更

- **新增 `scripts/verify-acceptance.ps1`**：一条命令复核真实任务 `FDE-REAL-20261212-002` 的六段产物、逐段闸门、账本最终记录（gate=PASS 且 ≥3★）、11 个回归用例、看板产物与运行时；退出码 0/1，共 24 项检查。
- **看板加"最终版"标记**：`build-dashboard.ps1` 按（任务,阶段）取最后一条记录为最终版，跳过备注"被 #N 取代"的过渡版；表格新增状态列，筛选 chip 新增"只看最终版"（27 最终 / 48 历史）。
- **修正看板里的旧路径**：评分命令从 `tools\rate-run.ps1` 改回 `scripts\rate-run.ps1`。
- **清理遗留计划任务**：删除 `FDE Stage Run`、`FDE Stage Run 07`、`FDE Real Run` 三个带未来触发器的任务。23:55 曾被 `FDE Stage Run` 自动触发跑了一次 DEMO-005 剪辑（记录 #75），已在账本标注"误触发"留审计。

### 验证

- `verify-acceptance.ps1`：通过 24 项，失败 0 项。
- `selftest.ps1`：13 项全过。
- 看板无头检查：scriptSyntax PASS、markupIntegrity PASS、consoleErrors 0；点击"只看最终版"后表格 27 行。

## 0.3.2 — 2026-12-12 深夜（标题合规 + 05 脚本化）

### 变更

- **05/07 标题禁用诱导词**：`白捡|抢|免费|稳赚|月入|第一|最|保证|零门槛`；05 提示词加"封面不承诺收益"，07 闸门解析前两条标题同规则拦截。
- **05 改脚本生成**：4B 在网关上下文膨胀后连续两次 `provider internal error, HTTP 500`（估算 prompt 19k token 超预算）。新增 `Build-FengMain`：从 03 主题派生动作主张标题（需求/面试/交付/岗位四类），视觉参数按品牌规范固定；需要模型参与加 `-FengMainModel`。
- **失败不再污染产出**：模型调用失败时原文写 `<阶段>.failed.md`，保留上一版可用产出，避免下游把报错当正文（07 曾因此用默认标题生成过渡版）。
- **回归用例扩到 11 个**：新增 05 好/坏标题、07 好/坏标题 4 个 fixture，全过。

### 复跑

- `05→07` 两次失败后改脚本：05 #73 413B PASS 3★（「FDE 先看岗位要求」9 字）、07 #74 1376B PASS 3★（标题/标签/日期均合规）。
- #71/#72 为失败期间默认标题的过渡版，已标"被 #74 取代"。

## 0.3.1 — 2026-12-12 晚（内容完整性闸门）

### 变更

- **02 逐段覆盖**：按自然段取前 10 字做指纹，要求 ≥90% 覆盖且结尾 12 字必须出现；漏整段直接 FAIL。
- **03 时长自洽**：预估时长必须等于提纲逐段相加（容差 ±max(3s,10%)）；`run-task` 会自动把模型算错的总数改成真实相加值。
- **04 钩子置顶**：第一镜口播必须用 03 的钩子原句；新增单镜 ≤8 秒闸门。
- **04 双参照**：`check-artifact.ps1` 加 `-Ref2`，04 同时核对 02 原文与 03 策划，修掉"90 天 vs 九十天"误报。
- **数字归一**：`1 万` 与「一万个」、`90 天` 与「九十天」视为同一事实。
- **回归用例扩到 7 个**：新增 02 结尾缺失、02 全覆盖、03 预估不一致三个 fixture。

### 复跑

- 记录 #55–#69：02 6/6 段覆盖（#55 3★）、03 53 秒自洽（#61 3★）、04 9 镜 46 秒钩子置顶（#66 3★）、05/07 标题仍偏弱（2★）。
- #66 因缺 `-Ref2` 误判 FAIL，补参照后复检 PASS，账本写 `recheck`。

## 0.3.0 — 2026-12-12 晚（真实端到端验收）

### 变更

- **真实素材跑通 02→07**：用抖音真实视频 ASR（104.6 秒、1768 赞）作为输入，任务 `FDE-REAL-20261212-002`，记录 #38–#48；验收过程写进 `docs/真实端到端验收报告.md`。
- **闸门新增导流动作溯源**：`check-artifact.ps1` 拦「评论区/扣字/扫码/二维码/私信/主页/进群/加微/领取/点关注/点击链接」等上游没有的 CTA，堵住第一轮 04 自编导流的洞。
- **03 来源标注脚本兜底**：模型标了"原稿第 N 段"就自动补 `『来源：02 第 N 行』`；一处没标则追加「来源索引」逐条对应 02 表。
- **04 提示词删掉"CTA 必须放最后两镜"**：上游没号召动作就不许自己造。
- **07 标签参数化**：去掉「行政转项目」等旧域标签，改 FDE/AI 落地主题；第二候选标题优先用副标题。
- **探针数字归一**：`1 万` 与材料里的「一万个」视为同一事实，不再误判无来源。
- **闸门回归 fixture**：`scripts/tests/test-gates.ps1` + 4 个 fixture（合规分镜、自编导流、缺来源、有来源），已接进 `selftest.ps1` 第 4b 项。
- **运行时守护**：`scripts/watchdog.ps1`，健康静默、异常才重启 Gateway/Ollama，流水线在跑时跳过；计划任务 `FDE Watchdog` 每 15 分钟经 `%LOCALAPPDATA%\Tools\fde-watchdog.vbs` 隐藏运行，日志 `data/watchdog.log`。

### 修复

- 04 第一轮 8 项闸门全 PASS 但含两条编造 CTA；第二轮加上新规则后 04 PASS 且无导流镜头。
- 07 第一轮标签与本主题不符、两个标题重复；第二轮已修。

### 已知限制

- 无真出片、无平台 API 发布；06/07 只交清单与计划。
- 02 仍是模型生成，第三层与结尾覆盖不全；03 会自造年份、擅自"纠正" ASR 名词。
- 本地 4B 的格式依从依赖脚本兜底，内容判断力弱。

## 0.2.0 — 2026-12-12 下午

### 变更

- **工程化整理**：目录改为 `docs / scripts / data / dashboard / tasks / config / archive / _scratch`；脚本全部按 `$PSScriptRoot` 自解析根目录，不再写死 `%USERPROFILE%\FDE-data\root`；`runs.jsonl` 迁到 `data/`。
- **06 剪辑清单确定性生成**：`run-task.ps1` 新增 `Build-JianJi`，按 04 分镜表拼五段清单；闸门新增"镜数一致 / 时长上限 ≥ 分镜总时长 / 待补超限即 FAIL"。
- **07 发布计划确定性生成**：新增 `Build-Fabu`，标题取自 05、日期用真实星期、合规清单不含数字；闸门新增中文日期星期核对、百分比/倍数拦截、背书拦截。
- **06/07 保留模型入口**：加 `-JianJiModel` / `-FabuModel` 才走模型。

### 修复

- Gateway 启动失败 `AuthProfileStoreUnreadableError`：9 处 `agentDir` 从 D 盘改回 `%USERPROFILE%\.openclaw\agents\<id>\agent`。
- 长回答被中断（HTTP 500）：`models.providers.local.timeoutSeconds = 720`。
- Ollama 随计划任务被回收：改为 `Start-Process` 常驻。
- 网关失败被记成成功：错误识别补 `Agent run failed` / `request failed` / `provider internal error`。

### 归档

- 测试目录 `TEST-06` 已删除，对应记录 #30 标注"脚本自测用"。
- 旧的 `openclaw.json.bak*`、`%LOCALAPPDATA%\Tools` 过期日志迁入 `archive/`，只保留最近 3 份备份与最近 2 份日志。

## 0.1.0 — 2026-12-11

- 初始可运行版本：9 个 Agent 在册、Gateway 修复、main 三项调度测试通过、8 阶段流水线脚本与结构闸门落地。
