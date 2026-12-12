# 变更记录

## 0.3.0 — 2026-12-12 晚（真实端到端验收）

### 变更

- **真实素材跑通 02→07**：用抖音真实视频 ASR（104.6 秒、1768 赞）作为输入，任务 `FDE-REAL-20261212-002`，记录 #38–#48；验收过程写进 `docs/真实端到端验收报告.md`。
- **闸门新增导流动作溯源**：`check-artifact.ps1` 拦「评论区/扣字/扫码/二维码/私信/主页/进群/加微/领取/点关注/点击链接」等上游没有的 CTA，堵住第一轮 04 自编导流的洞。
- **03 来源标注脚本兜底**：模型标了"原稿第 N 段"就自动补 `『来源：02 第 N 行』`；一处没标则追加「来源索引」逐条对应 02 表。
- **04 提示词删掉"CTA 必须放最后两镜"**：上游没号召动作就不许自己造。
- **07 标签参数化**：去掉「行政转项目」等旧域标签，改 FDE/AI 落地主题；第二候选标题优先用副标题。
- **探针数字归一**：`1 万` 与材料里的「一万个」视为同一事实，不再误判无来源。
- **闸门回归 fixture**：`scripts/tests/test-gates.ps1` + 4 个 fixture（合规分镜、自编导流、缺来源、有来源），已接进 `selftest.ps1` 第 4b 项。
- **运行时守护**：`scripts/watchdog.ps1`，健康静默、异常才重启 Gateway/Ollama，流水线在跑时跳过；计划任务 `FDE Watchdog` 每 15 分钟经 `D:\develop\fde-watchdog.vbs` 隐藏运行，日志 `data/watchdog.log`。

### 修复

- 04 第一轮 8 项闸门全 PASS 但含两条编造 CTA；第二轮加上新规则后 04 PASS 且无导流镜头。
- 07 第一轮标签与本主题不符、两个标题重复；第二轮已修。

### 已知限制

- 无真出片、无平台 API 发布；06/07 只交清单与计划。
- 02 仍是模型生成，第三层与结尾覆盖不全；03 会自造年份、擅自"纠正" ASR 名词。
- 本地 4B 的格式依从依赖脚本兜底，内容判断力弱。

## 0.2.0 — 2026-12-12 下午

### 变更

- **工程化整理**：目录改为 `docs / scripts / data / dashboard / tasks / config / archive / _scratch`；脚本全部按 `$PSScriptRoot` 自解析根目录，不再写死 `D:\FDE-data\root`；`runs.jsonl` 迁到 `data/`。
- **06 剪辑清单确定性生成**：`run-task.ps1` 新增 `Build-JianJi`，按 04 分镜表拼五段清单；闸门新增"镜数一致 / 时长上限 ≥ 分镜总时长 / 待补超限即 FAIL"。
- **07 发布计划确定性生成**：新增 `Build-Fabu`，标题取自 05、日期用真实星期、合规清单不含数字；闸门新增中文日期星期核对、百分比/倍数拦截、背书拦截。
- **06/07 保留模型入口**：加 `-JianJiModel` / `-FabuModel` 才走模型。

### 修复

- Gateway 启动失败 `AuthProfileStoreUnreadableError`：9 处 `agentDir` 从 D 盘改回 `C:\Users\WYG\.openclaw\agents\<id>\agent`。
- 长回答被中断（HTTP 500）：`models.providers.local.timeoutSeconds = 720`。
- Ollama 随计划任务被回收：改为 `Start-Process` 常驻。
- 网关失败被记成成功：错误识别补 `Agent run failed` / `request failed` / `provider internal error`。

### 归档

- 测试目录 `TEST-06` 已删除，对应记录 #30 标注"脚本自测用"。
- 旧的 `openclaw.json.bak*`、`D:\develop` 过期日志迁入 `archive/`，只保留最近 3 份备份与最近 2 份日志。

## 0.1.0 — 2026-12-11

- 初始可运行版本：9 个 Agent 在册、Gateway 修复、main 三项调度测试通过、8 阶段流水线脚本与结构闸门落地。
