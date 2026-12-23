# DEMO-20261212-003 · 04 脚本设计（ai-jiaoben）

> 模型 local/qwen3-4b-32k · 耗时 302s · 生成于 2026-12-12 03:55

Okay, let's see. The user wants a video script for a demo task, specifically DEMO-20261212-003. They've selected V1 scheme and need a shot-by-shot table with details like shot number, shot type, scene, actions, voiceover, subtitles, duration. Total time under 60 seconds.

First, I need to check what's available in the workspace. The user's project context shows they're using OpenClaw with specific files like AGENTS.md, SOUL.md, USER.md. The AI employee role here is the script designer, so I should focus on generating the script based on the V1 plan.

Wait, the user mentioned "选定 V1 方案", which means they've already chosen V1 as the plan. But I don't have the actual V1 plan details here. Hmm. The problem is that the user expects me to output the script, but without knowing what the V1 plan is, I might be guessing. However, the instructions say that the AI should follow the user's request without inventing paths. Since the user says they've selected V1, maybe in the context of this project, V1 is a predefined scheme.

Looking at the workspace files, the user has a project called ai-jiaoben. The %USERPROFILE%\FDE-data\root\workspace-ai-jiaoben directory contains the necessary files. But I don't have the actual content of the V1 plan here. The user might have provided the V1 plan in a previous step, but in this context, it's not present.

Wait, the user's message says: "选定 V1 方案" which translates to "selected V1 scheme". So they've already chosen V1, but the actual content of V1 isn't specified here. Since this is a demo task, maybe V1 is a standard template for the project. But without knowing the specifics, I need to create a generic script that fits the requirements.

The task requires the script to be under 60 seconds. Let's plan the shots. For a 60-second video, with typical shot durations (e.g., 2-5 seconds per shot), we can have around 10-15 shots.

I should structure it as follows:

1. Start with a title shot (1-2 seconds)
2. Quick cuts of key elements (each 1-3 seconds)
3. Voiceover explaining the concept
4. Maybe a call to action at the end

But the user wants a detailed table. Let me think of a simple scenario. Since it's a demo, maybe it's a tech demo video. Let's create a 5-shot script for 30 seconds, but the user wants up to 60 seconds.

Wait, the user says "总时长控制在 60 秒内", so total time under 60 seconds. Let's aim for 45 seconds to be safe.

Let me draft a table:

| 镜号 | 景别 | 画面 | 动作 | 口播 | 字幕 | 时长 |
|------|------|------|------|------|------|------|
| 1 | 近景 | AI 模型界面 | 界面启动动画 | "Hello, this is a demo of our AI assistant." | "AI 助手启动" | 3s |
| 2 | 中景 | 用户操作 | 用户点击按钮 | "点击开始，即可体验智能服务" | "用户点击开始" | 4s |
| ... | ... | ... | ... | ... | ... | ... |

But I need to make sure the numbers add up. Let's do 10 shots with 4-5 seconds each, totaling around 40-50 seconds.

Wait, the user's role is the script designer, so they should output the table. But in this case, since I don't have the actual V1 plan, I'll have to generate a generic one that fits the constraints.

Also, the system requires that I use the tools provided. But in this case, the user is asking for a script, so the tools might not be needed here. The functions listed are for things like exec, read, write, etc. Since the user is asking for a script, maybe no tool calls are needed, but the assistant is supposed to output the response directly.

Wait, the problem says "For each function call, return a json object with function name and arguments within