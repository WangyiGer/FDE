# FDE AI 短视频获客数字员工团队

一套跑在本机的多 Agent 短视频生产流水线：main（AI 运营总监）调度 8 个角色 Agent，把「采集 → 拆解 → 策划 → 脚本 → 封面 → 剪辑 → 发布 → 复盘」串起来，产出落盘、结构可校验、质量可评分。

## 目录结构

```
.
├─ README.md               项目入口（本文件）
├─ CHANGELOG.md            变更记录
├─ .gitignore / .editorconfig
├─ docs/                   说明书
│  ├─ 架构说明.md          技术栈与实现细节
│  ├─ 团队总览.md          交付与验收总览（含历次演练结论）
│  ├─ 运维手册.md          启动、排障、迁移、改配置规矩
│  ├─ 运行位置与迁移记录.md 当前项目根、迁移历史与回滚步骤
│  ├─ 参考项目清单.md      外部参考仓库分析
│  └─ 角色能力训练清单.md  待补训练材料清单
├─ scripts/                可执行脚本（全部按脚本位置自解析路径，不写死盘符）
│  ├─ start-team.ps1       拉起 Ollama + Gateway + 校验 + 列 Agent
│  ├─ open-workbench.ps1   一键入口：确保运行时在线并打开看板（桌面快捷方式调它）
│  ├─ status.ps1           运行状态总览（盘/Git/运行时/计划任务/备份/账本，只读）
│  ├─ run-task.ps1         8 阶段流水线（含 05/06/07 脚本生成分支）
│  ├─ check-artifact.ps1   结构闸门（按阶段硬校验，退出码 0/1）
│  ├─ verify-acceptance.ps1 真实任务验收复核（产物+闸门+账本+回归+看板）
│  ├─ runlog.ps1           runs.jsonl 读写（被下面两个脚本引用）
│  ├─ rate-run.ps1         评分 / 备忘 / 补录
│  ├─ build-dashboard.ps1   生成看板
│  ├─ selftest.ps1         环境与文件自检
│  └─ *.cjs                运行时体检、状态校验、归档还原
├─ data/
│  └─ runs.jsonl           运行记录（唯一的评分数据源）
├─ dashboard/
│  ├─ template.html        看板模板（数据占位符）
│  └─ index.html           构建产物（已 gitignore）
├─ tasks/                  每个任务一个目录：01~08 产出 + .log/.gate.txt
├─ config/                 本机配置补丁（含凭据，gitignore）
├─ reference/              外部参考仓库（gitignore）
├─ archive/                旧备份与旧日志（gitignore，保留策略见下）
├─ _scratch/               临时验证目录（gitignore，可随时清空）
└─ workspace-<agent>/      9 个 Agent 的 workspace（gitignore）
```

## 快速开始

想直接看结果：双击桌面 **「FDE 数字员工团队」** 快捷方式，会自动确认 Ollama/Gateway 在线并打开线上看板（等价命令 `pwsh -File .\scripts\open-workbench.ps1`）。

只想知道“现在正不正常”：`pwsh -File .\scripts\status.ps1`（只读，一次打印项目盘、Git、Gateway/Ollama、计划任务、备份、账本、看板；关键项异常退出码 1）。

```powershell
# 1. 拉齐依赖（Ollama、Gateway、配置校验、Agent 清单）
pwsh -File .\scripts\start-team.ps1

# 2. 跑一条流水线（默认本地 qwen3-4b-32k）
pwsh -File .\scripts\run-task.ps1 -TaskId FDE-20261212-002 -Stages wenan,cehua,jiaoben,fengmain,jianji,fabu

# 2b. 手动重渲染封面（run-task 在 05 过闸后会自动出图）
pwsh -File .\scripts\render-cover.ps1 -Artifact .\tasks\<id>\05-fengmain.md

# 2c. 06 分镜动画（run-task 在 06 过闸后自动出；优先按 04 分镜，缺分镜时退回封面预览）
pwsh -File .\scripts\render-storyboard.ps1 -TaskDir .\tasks\<id>
pwsh -File .\scripts\render-storyboard.ps1 -TaskDir .\tasks\<id> -Narrate   # 中文旁白版 → 06-storyboard-voice.mp4
pwsh -File .\scripts\render-storyboard.ps1 -TaskDir .\tasks\<id> -MediaDir .\tasks\<id>\media   # 有实拍/外部片段时优先用片段
pwsh -File .\scripts\render-storyboard.ps1 -TaskDir .\tasks\<id> -MediaDir .\tasks\<id>\media -BurnSubtitles   # 片段模式烧录 SRT → *-subbed.mp4
pwsh -File .\scripts\render-video.ps1 -Cover .\tasks\<id>\05-cover.png   # 只出 8 秒封面预览

> 片段约定：`tasks\<id>\media\SN-01.mp4`、`SN-02.mp4`…；也接受 `shot-01.mp4`、`01.mp4`。有片段的镜按 04 时长裁剪/循环，没片段的镜继续用信息卡；片段原声默认丢弃，由旁白轨或静音轨统一出声。`-BurnSubtitles` 只对含外部片段的成片生效，信息卡本身已有字幕，自动跳过烧录。默认输出 30fps，和 06 交付规格一致；可用 `-Fps 24/25/30` 覆盖。

# 2d. 发布包（07 过闸后 run-task 自动出；也可单独重建）
pwsh -File .\scripts\build-publish-package.ps1 -TaskDir .\tasks\<id>
# → tasks\<id>\publish\ 与 FDE_<id>_publish.zip（视频/封面/SRT/发布说明/manifest）

# 3. 单独校验某段产出
pwsh -File .\scripts\check-artifact.ps1 -Stage jianji -Path .\tasks\<id>\06-jianji.md -Ref .\tasks\<id>\04-jiaoben.md

# 4. 评分与周报
pwsh -File .\scripts\rate-run.ps1 -Action list
pwsh -File .\scripts\rate-run.ps1 -Action rate -Id 31 -Stars 3 -Note "结构可信，包装偏模板"
pwsh -File .\scripts\rate-run.ps1 -Action memo

# 5. 刷新看板并发布
pwsh -File .\scripts\build-dashboard.ps1
Set-Location .\dashboard; lark-cli apps +deploy --file-path ./index.html --app-id app_17kt2p02fb3

# 6. 验收复核（产物齐全、逐段过闸、账本有最终版且 ≥3★、12 个回归用例、33 项看板/媒体/运行时检查）
pwsh -File .\scripts\verify-acceptance.ps1

# 6b. 媒体链路冒烟（05 封面 + 06 分镜，不写账本，测完自动清理）
pwsh -File .\scripts\smoke-test.ps1

# 7. 项目文件镜像到 D 盘（计划任务 FDE Backup 每 6 小时自动跑）
pwsh -File .\scripts\backup-project.ps1
pwsh -File .\scripts\backup-project.ps1 -SecondaryDestination K:\FDE-backup   # 可选：同时镜像到外接盘/异地盘（本机已在 config\fde.local.json 配置，计划任务自动双写）
pwsh -File .\scripts\verify-backup.ps1 -Quick                                  # 抽查备份
pwsh -File .\scripts\verify-backup.ps1 -Backup K:\FDE-backup -Quick            # 抽查离盘备份
```

> 长任务用计划任务拉起时，**不要留未来的触发器**：建任务时把 `/st` 设成已过去的时刻（如 `/sc once /st 00:00 /sd 2000-01-01`），只靠 `schtasks /run` 手动触发，跑完 `schtasks /delete /tn "<任务名>" /f`。否则到点会自动复跑并往账本写脏记录。

## 工程约定

- **路径不写死盘符**：脚本用 `$PSScriptRoot` 推导项目根；本机路径（备份目录、git/ffmpeg/ollama 路径、Gateway 启动器与锁目录、URL、Ollama 显存参数）集中在 `scripts/fde.config.json`，由 `scripts/fde-env.ps1` 的 `Get-FdeConfig` 读取。换机器时不改入库文件，只写本机覆盖 `config/fde.local.json`（不入库，深度合并），或用 `FDE_CONFIG` 环境变量指向另一份配置。
- **临时文件只进 `_scratch/`**：验证性运行放这里，用完即删；不再用假任务号污染 `tasks/` 与 `runs.jsonl`。
- **失败留档不覆盖**：同一阶段重跑时，旧产出若要保留，移动到 `tasks/<id>/attempts/<stage>-<HHmmss>.md`。
- **闸门先于人工**：`check-artifact.ps1` 不过就不往下游传；人工只处理"过了闸但内容不对"的情况。
- **评分只认真人**：模型不自评；`runs.jsonl` 的 `stars` 只由 `rate-run.ps1` 写入。
- **配置改动必留备份**：`openclaw.json` 改动前备份，`archive/config-backups/` 只保留最近 3 份 + 1 份里程碑。
- **敏感文件不入库**：`config/`、`reference/`、`workspace-*/`、`archive/`、`_scratch/` 全部 gitignore。

## 当前状态

- **项目根位于 `D:\WangyiGer\FDE`**（2026-12-16 从 `D:\FDE-data\backup-current` 恢复到 D 盘；E 盘已不在系统中）：9 个 Agent workspace、启动脚本（`D:\develop\fde-*.vbs`）和计划任务都已指向新路径；`D:\FDE-data\root` 保留为旧回滚副本，`D:\FDE-data\backup-current` 继续做每 6 小时镜像。**K 盘（外接 Seagate Expansion USB，独立物理盘）2026-12-17 重新接入**，已启用 `K:\FDE-backup` 作为离盘备份第二目标；旧 `K:\FDE`（0.6.1 历史副本）保持原样不参与运行，详见 `docs\运行位置与迁移记录.md`。
- 9 个 Agent 全在册，Gateway `/health` 返回 live，模型统一 `local/qwen3-4b-32k`（Ollama 本地）。Ollama 已启用 Flash Attention + `q8_0` KV 缓存：`qwen3-4b-32k` 以 32k 上下文加载后 5.7 GB、`100% GPU`（改前 7.9 GB、13%/87% CPU/GPU），短请求 eval 56.5 tok/s（改前 27）；环境变量由 `fde-env.ps1` 注入。
- **运行时自愈与托管（0.6.8，2026-12-23）**：根治 Gateway 每 15 分钟被旧看门狗误杀/看门狗互相残杀——恢复 `OpenClaw Gateway` 官方计划任务托管（`--task-supervisor` 由任务计划程序持有，`LogonTrigger` + `IgnoreNew` 生效，`openclaw gateway status` 显示 `Scheduled Task (registered)` / `Runtime: running`）；启动器 VBS 全部收进 `scripts/launchers/` 并统一 `True` 等待 + 透传退出码（杜绝“假完成”）；`watchdog.ps1` 增加跨进程互斥锁 `Local\FDE.Watchdog.Mutex`、双探测健康检查、240s 冷启动窗口和强制 `/F` 进程树清理（杜绝 `终止批处理操作吗(Y/N)?` 僵尸壳），并以 **5 分钟巡检**（任务自带 10 分钟超时上限防占槽）实现假 `Running`/偶发掉线的 5 分钟内自愈；`install-scheduled-tasks.ps1` 会自动纠偏 `OpenClaw Gateway` 的 Action 回官方 `~\.openclaw\gateway.vbs`；`FDE Ollama Serve` 改用幂等 `start-ollama-serve.ps1` 消除与 `Ollama.lnk` 抢端口（结果码由 `0xC000013A` 恢复为 0）。计划任务/启动器可用 `pwsh -File .\scripts\install-scheduled-tasks.ps1` 一键幂等重建。`openclaw.json` 已显式注册 `local/qwen3-4b-32k`（context 33k / maxTokens 4096），与 Ollama `num_ctx 32768` 对齐。
- 项目备份 `D:\FDE-data\backup-current` + 离盘备份 `K:\FDE-backup`：计划任务 `FDE Backup` 每 6 小时通过 `config/fde.local.json`（不入库）的 `backup.secondaryDir` 自动双写；0.6.8 起备份脚本带互斥锁防并发，主镜像后自动做 `quick(200)` 抽样哈希 + 全量清单校验，另有每日 `04:40` 计划任务 `FDE Backup Verify` 跑全量 SHA256（2026-12-23 实测 1641 文件全量 `diff=0`）。外置 K 盘未接入时 `status.ps1` 仅显示提醒，不影响主服务健康判定（exit 0）。
- 流水线 01–07 已跑通；05 封面、06 剪辑、07 发布改为按上游表格/规则**脚本生成**（05/06/07 可用 `-FengMainModel`/`-JianJiModel`/`-FabuModel` 切回模型），闸门稳定 PASS。
- **真实素材端到端已验收**：`tasks/FDE-REAL-20261212-002`（真实抖音 ASR 输入），02→07 全链跑通，最终版记录 #55/#61/#66/#73/#70/#74；过程与缺陷修复见 `docs/真实端到端验收报告.md`。
- 闸门回归测试已落地：`scripts/tests/test-gates.ps1`（**12 个 fixture**），`selftest.ps1` 第 4b 项自动跑；含 05/07 标题诱导词拦截与 04 总时长对上游预估的 ≤50% 偏差校验。
- 08 复盘按需求暂停；生产模型 `custom/gpt-6-sol` 仍缺 Key。已能出封面图、带片头动效的 48 秒静音分镜动画、48 秒中文旁白版（`06-storyboard-voice.mp4`，按 04 计划压缩到 49 秒内）和带 SRT/manifest 的发布包，但还没有接入实拍素材的完整成片；平台 API 发布未接。
- 质量数据见 `data/runs.jsonl`（**75 条**）与看板。
- **远端仓库**：`https://github.com/WangyiGer/FDE`（private）；本机 `origin` 用 SSH `git@github.com:WangyiGer/FDE.git`，`master` 跟踪 `origin/master`；`config/`、`workspace-*/`、`reference/` 等敏感目录不入库。
- **看板**新增“运行环境”快照（项目盘健康/剩余、主备份时效、离盘备份状态与时效、ffmpeg 配置路径、Git 远端）和“媒体与发布”面板（最近任务的旁白/静音分镜、封面/字幕、发布包）；盘符由脚本动态识别，换盘不用改代码；`.github/workflows/ci.yml` 在 `windows-latest` 跑静态自检。
