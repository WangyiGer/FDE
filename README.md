# FDE · AI 短视频获客数字员工团队

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](./LICENSE)
[![PowerShell 7+](https://img.shields.io/badge/PowerShell-7%2B-5391FE?logo=powershell&logoColor=white)](https://github.com/PowerShell/PowerShell)
[![Platform: Windows](https://img.shields.io/badge/Platform-Windows-0078D4?logo=windows&logoColor=white)](./README.md)
[![Ollama](https://img.shields.io/badge/Local%20LLM-Ollama-000000)](https://ollama.com/)
[![CI](https://img.shields.io/badge/CI-GitHub%20Actions-2088FF?logo=githubactions&logoColor=white)](./.github/workflows/ci.yml)

一套跑在本机的多 Agent 短视频生产流水线：`main`（AI 运营总监）调度 8 个角色 Agent，把「采集 → 文案 → 策划 → 脚本 → 封面 → 剪辑 → 发布 → 复盘」串起来，产出落盘、结构可校验、质量可评分。

## 功能特性

- **多 Agent 协作**：`main` 与 8 个角色 Agent（采集、文案、策划、脚本、封面、剪辑、发布、复盘）按阶段协作，统一产出与状态记录落盘。
- **确定性交付**：05 封面、06 分镜动画、07 发布包支持按上游表格/规则脚本生成，也支持切回模型生成；分镜支持中文旁白、外部素材片段与 SRT 字幕烧录。
- **结构闸门**：每个阶段通过 `check-artifact.ps1` 硬校验后才进入下游；附带 12 个 fixture 回归用例。
- **可评分与可追踪**：`data/runs.jsonl` 作为唯一评分账本，`rate-run.ps1` 负责评分与备忘，`dashboard/` 生成极简运营看板——首屏只保留核心状态带与节点连线流水线画布（直接展示每步最终产物摘要、过闸状态与最新执行位置高亮），任务/运行明细精简列数并按需切换，评分队列、环境与媒体参数统一收入默认折叠区。
- **本机优先与隐私隔离**：默认使用本地 Ollama 模型；`config/`、`workspace-*/`、`reference/`、`archive/`、`_scratch/` 等敏感或运行时目录被 gitignore 排除。
- **CI 守护**：`.github/workflows/ci.yml` 在 `windows-latest` 上运行闸门回归与无运行时自检。
- **运行时守护与自动备份校验（Windows 本机可选）**：`install-scheduled-tasks.ps1` 一键幂等安装/修复 `OpenClaw Gateway`（自动纠正回官方 `~\.openclaw\gateway.vbs`）与 `FDE Watchdog`（5 分钟巡检，`IgnoreNew` + 10 分钟超时上限 + 互斥锁 + 双探测防误杀，统一走无 Ctrl+C 的 `/F` 进程树清理避免 `终止批处理操作吗(Y/N)?` 僵尸壳）、`FDE Backup`（镜像 + `quick(200)` 抽样校验 + 互斥锁）与每日 `04:40` `FDE Backup Verify`（全量 SHA256）。`scripts/launchers/*.vbs` 全部 `Run(..., 0, True)` 等待真实退出码，杜绝 `False` 假完成导致的多实例并发。
- **演示与讲解套件（0.7.0）**：根目录 `演示一键启动.cmd`（中文菜单，免敲命令）、`项目架构展示.html`（离线可视化讲解页：5 层架构、9 员工工位、带退回回边与真实产物的流水线画布，可跑 `node scripts/build-showcase.cjs` 从真实产物和账本重建）、`项目介绍与演示指南.md`（面向外行的架构/分工/联调/演示剧本讲解）。

## 工作流

| 阶段 | 角色 | 主要产出 | 说明 |
| --- | --- | --- | --- |
| 01 采集 | 采集 | `input*.md` / 采集资料 | 输入选题、链接、素材或 ASR 文本 |
| 02 文案 | 文案 | `02-wenan.md` | 文案结构、钩子与表达拆解 |
| 03 策划 | 策划 | `03-cehua.md` | 选题策划与风险提示 |
| 04 脚本 | 脚本 | `04-jiaoben.md` | 分镜、台词、时长与 CTA |
| 05 封面 | 封面 | `05-cover.png`、`05-fengmain.md` | 封面脚本与封面图渲染 |
| 06 剪辑 | 剪辑 | `06-storyboard*.mp4`、`06-jianji.md` | 分镜动画、旁白版、外部片段混剪与字幕 |
| 07 发布 | 发布 | `publish/`、`*_publish.zip` | 发布说明、视频/封面/SRT/manifest 打包 |
| 08 复盘 | 复盘 | 复盘记录 | 当前按需求暂停，保留接口与文档 |

## 技术栈

- **编排与脚本**：PowerShell 7（`pwsh`）、Node.js（`.cjs` 自检/校验脚本）
- **模型运行**：OpenClaw Gateway + Ollama 本地模型（可切换兼容网关）
- **媒体处理**：ffmpeg / ffprobe、本地 TTS 与 SRT/封面渲染脚本
- **数据与展示**：Markdown / JSONL 账本、HTML 看板模板
- **CI**：GitHub Actions（`windows-latest`）

## 目录结构

```text
FDE/
├── README.md                 # 项目说明
├── CHANGELOG.md              # 更新记录
├── .github/workflows/ci.yml  # 静态检查与闸门回归 CI
├── docs/                     # 架构、运维、团队与迁移文档
├── scripts/                  # 可执行脚本（按脚本位置自解析路径）
│   ├── start-team.ps1        # 拉起并检查 Ollama + Gateway + Agent 清单
│   ├── open-workbench.ps1    # 确保运行时在线并打开看板
│   ├── status.ps1            # 只读运行状态总览
│   ├── run-task.ps1          # 8 阶段流水线
│   ├── check-artifact.ps1    # 分阶段结构闸门
│   ├── verify-acceptance.ps1 # 验收复核
│   ├── rate-run.ps1          # 评分与备忘
│   ├── build-dashboard.ps1   # 生成看板
│   ├── selftest.ps1          # 环境与文件自检
│   └── tests/                # 闸门回归 fixture 与测试脚本
├── data/
│   └── runs.jsonl            # 运行与评分记录
├── dashboard/
│   ├── template.html         # 看板模板
│   └── index.html            # 构建产物（gitignore）
├── tasks/                    # 示例与运行任务目录（每任务一个目录）
├── config/                   # 本机配置覆盖（gitignore，含凭据）
└── workspace-<agent>/        # Agent 工作区（gitignore）
```

## 环境要求

- Windows 10/11 + PowerShell 7（`pwsh`）
- Node.js 18+（运行 `scripts/*.cjs`）
- Ollama（本地模型；默认模型可在本机配置中修改）
- OpenClaw Gateway（`start-team.ps1` 会拉起并检查 `/health`）
- ffmpeg / ffprobe（封面图与分镜视频渲染；路径可在配置中指定）

## 快速开始

```powershell
git clone https://github.com/WangyiGer/FDE.git
cd FDE

# 1. 拉齐依赖并检查运行时（Ollama、Gateway、配置校验、Agent 清单）
pwsh -File .\scripts\start-team.ps1

# 2. 查看运行状态（只读）
pwsh -File .\scripts\status.ps1

# 3. 跑一条流水线示例
pwsh -File .\scripts\run-task.ps1 -TaskId DEMO-0001 -Stages wenan,cehua,jiaoben,fengmain,jianji,fabu

# 4. 验收复核
pwsh -File .\scripts\verify-acceptance.ps1
```

首次使用请先按本机环境准备 Ollama 模型与 ffmpeg，并在本机覆盖配置中设置路径/模型；不要把密钥或本机绝对路径写入入库文件。

## 常用命令

| 命令 | 作用 |
| --- | --- |
| `pwsh -File .\scripts\start-team.ps1` | 拉起 Ollama、Gateway，校验配置并列出 Agent |
| `pwsh -File .\scripts\open-workbench.ps1` | 确保运行时在线并打开看板 |
| `pwsh -File .\scripts\status.ps1` | 打印项目盘、Git、运行时、计划任务、账本与看板状态 |
| `pwsh -File .\scripts\run-task.ps1 -TaskId <id> -Stages wenan,cehua,jiaoben,fengmain,jianji,fabu` | 运行流水线阶段 |
| `pwsh -File .\scripts\check-artifact.ps1 -Stage <stage> -Path <file>` | 单独校验某阶段产出 |
| `pwsh -File .\scripts\render-cover.ps1 -Artifact <05-fengmain.md>` | 重渲染封面图 |
| `pwsh -File .\scripts\render-storyboard.ps1 -TaskDir <taskDir>` | 渲染分镜动画（可加 `-Narrate`、`-MediaDir`、`-BurnSubtitles`） |
| `pwsh -File .\scripts\build-publish-package.ps1 -TaskDir <taskDir>` | 构建发布包与 manifest |
| `pwsh -File .\scripts\rate-run.ps1 -Action list` | 查看/写入评分与备忘 |
| `pwsh -File .\scripts\build-dashboard.ps1` | 刷新看板 |
| `.\演示一键启动.cmd` | 打开中文一键演示菜单（讲解页/离线看板/秒级出片/体检/验收） |
| `pwsh -File .\scripts\demo-showcase.ps1 -Action MediaDemo -Narrate` | 非交互跑现场秒级带旁白出片（05 封面 + 06 旁白视频 + 07 发布 ZIP，不写账本） |
| `node .\scripts\build-showcase.cjs` | 从真实产物、账本和 `check-artifact.ps1` 实跑结果重建根目录 `项目架构展示.html` |
| `pwsh -File .\scripts\selftest.ps1 -SkipRuntime` | 无运行时静态自检（CI 同款） |
| `pwsh -File .\scripts\tests\test-gates.ps1` | 运行 12 个闸门回归 fixture |
| `pwsh -File .\scripts\install-scheduled-tasks.ps1 -DryRun` | 预览/一键幂等重建与修复计划任务和启动器（去掉 `-DryRun` 实际执行） |
| `pwsh -File .\scripts\watchdog.ps1 -DryRun` | 查看 Gateway/Ollama 健康与看门狗将执行的动作（不动进程） |

## 配置说明

- `scripts/fde.config.json`：纳入版本库的基础配置（路径、模型、备份等默认值，不含密钥）。
- `config/fde.local.json`：本机覆盖配置，已被 gitignore 忽略；支持深度合并，用于保存本机路径、模型与个人配置。
- `FDE_CONFIG` 环境变量：可指向另一份配置文件。
- 脚本通过 `$PSScriptRoot` 推导项目根，不写死盘符；敏感配置与凭据不进入仓库。
- `scripts/fde.config.json` 支持 `%USERPROFILE%` / `%LOCALAPPDATA%` 环境变量与 `%FDE_ROOT%`（自动展开为当前仓库根目录）占位符；本机私有路径（备份目录、工具绝对路径、`urls.dashboard` 链接、`launchers.openclawEntry` 等）建议写入不入库的 `config/fde.local.json` 覆盖。

## 测试与质量门禁

```powershell
pwsh -NoProfile -File .\scripts\tests\test-gates.ps1
pwsh -NoProfile -File .\scripts\selftest.ps1 -SkipRuntime
pwsh -File .\scripts\verify-acceptance.ps1
```

- 闸门回归：12 个 fixture 覆盖 02–07 结构、时长、标题诱导词与发布包校验。
- 自检：环境、脚本 BOM/语法、配置与目录结构检查。
- 验收复核：产物齐全、逐段过闸、账本最终版 ≥3★、12 个回归用例与看板/媒体/运行时检查。
- CI 在 `windows-latest` 上运行上述静态检查与闸门回归。

## 安全与隐私

- 不提交任何 API Key、飞书凭据或本机配置；真实值只放环境变量或 `config/fde.local.json`。
- `config/`、`reference/`、`workspace-*/`、`archive/`、`_scratch/` 已被 gitignore 排除。
- 发布前请人工检查生成的脚本、封面与视频内容；自动评分只由 `rate-run.ps1` 写入，模型不自评。

## 已知限制

- 08 复盘阶段当前暂停，仅保留目录与说明。
- 平台 API 自动发布尚未接入；发布包需按目标平台人工上传或二次集成。
- 外部素材片段混剪支持 `SN-01.mp4` / `shot-01.mp4` 等约定，但完整实拍项目的素材与画质仍需按实际场景验收。
- 默认使用本地模型与 Windows 脚本；跨平台运行需要自行适配 PowerShell/ffmpeg 路径。

## 文档

- [`docs/架构说明.md`](docs/架构说明.md)：技术栈与实现细节
- [`docs/团队总览.md`](docs/团队总览.md)：交付与验收总览
- [`docs/运维手册.md`](docs/运维手册.md)：启动、排障、迁移与改配置
- [`scripts/README.md`](scripts/README.md)：脚本接口说明
- [`CHANGELOG.md`](CHANGELOG.md)：更新记录

## 贡献

欢迎通过 Issue 反馈问题或提交 Pull Request。提交前请运行 `test-gates.ps1` 与 `selftest.ps1 -SkipRuntime`，并在 PR 中说明改动范围与验证结果；请勿在提交中包含任何密钥或本机隐私路径。

## License

本项目采用 [MIT License](./LICENSE)，Copyright (c) 2026 WangyiGer。
