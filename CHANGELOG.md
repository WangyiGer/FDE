# 变更记录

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
