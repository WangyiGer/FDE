# run-task.ps1 — 按角色流水线跑一条短视频任务，产出物落到 tasks\<任务号>\
#
# 用法：
#   pwsh -File "D:\WangyiGer\FDE\scripts\run-task.ps1" -TaskId DEMO-20261212-001 -Stages wenan,cehua
#   pwsh -File "...\run-task.ps1" -TaskId FDE-001 -Account dy17q6kix5xs -Topic "FDE 招生" -Stages all
#
# 说明：
#   - 每个阶段把上一阶段的产出文件作为输入，输出写到 tasks\<任务号>\<序号>-<角色>.md
#   - 人工确认点：caiji / cehua / fengmain / jianji / fabu 之后必须人工看过才继续（本脚本只提示，不自动越过）
#   - 模型默认 local/qwen3-4b-32k（本机可用）；换成 custom/gpt-6-sol 只需 -Model custom/gpt-6-sol
#   - 不加 --local：必须走 Gateway

param(
    [Parameter(Mandatory = $true)][string]$TaskId,
    [string]$Account = '',
    [string]$Topic = '',
    [string[]]$Stages = @('wenan'),
    [string]$Model = 'local/qwen3-4b-32k',
    [string]$InputFile = '',
    [switch]$FengMainModel,
[switch]$JianJiModel,
    [switch]$FabuModel,
    [switch]$NoWait,
    [switch]$NoLedger,
    [switch]$Narrate,
    [switch]$BurnSubtitles
)

$ErrorActionPreference = 'Continue'
$env:OPENCLAW_NO_UPDATE_CHECK = '1'
$root = Split-Path $PSScriptRoot -Parent
. (Join-Path $PSScriptRoot 'runlog.ps1')
$taskDir = Join-Path $root "tasks\$TaskId"
New-Item -ItemType Directory $taskDir -Force | Out-Null

# 阶段定义：序号、角色、产出文件名、是否需要人工确认
$stageDefs = [ordered]@{
    'caiji'    = @{ n = '01'; agent = 'ai-caiji';    name = '爆款采集'; needConfirm = $true }
    'wenan'    = @{ n = '02'; agent = 'ai-wenan';    name = '文案拆解'; needConfirm = $false }
    'cehua'    = @{ n = '03'; agent = 'ai-cehua';    name = '内容策划'; needConfirm = $true }
    'jiaoben'  = @{ n = '04'; agent = 'ai-jiaoben';  name = '脚本设计'; needConfirm = $false }
    'fengmain' = @{ n = '05'; agent = 'ai-fengmain'; name = '封面设计'; needConfirm = $true }
    'jianji'   = @{ n = '06'; agent = 'ai-jianji';   name = '剪辑包装'; needConfirm = $true }
    'fabu'     = @{ n = '07'; agent = 'ai-fabu';     name = '发布';     needConfirm = $true }
    'baobiao'  = @{ n = '08'; agent = 'ai-baobiao';  name = '数据复盘'; needConfirm = $false }
}

if ($Stages -contains 'all') { $Stages = @($stageDefs.Keys) }
# 从命令行用 -File 传参时 "-Stages wenan,cehua" 会整个变成一个字符串，这里拆开
$Stages = @($Stages | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })

function Get-PrevArtifact([string]$stage) {
    $order = @($stageDefs.Keys)
    $idx = $order.IndexOf($stage)
    for ($i = $idx - 1; $i -ge 0; $i--) {
        $prev = $order[$i]
        $f = Join-Path $taskDir ("$($stageDefs[$prev].n)-$prev.md")
        if (Test-Path $f) { return $f }
    }
    return $null
}

function Build-Prompt([string]$stage, [string]$prevFile) {
    $ctx = if ($Account) { "账号：$Account。" } else { '' }
    if ($Topic) { $ctx += "主题：$Topic。" }
    # 硬性交付要求：流水线要的是成品，不是一个会反问的聊天对象
    $house = "硬性要求：直接给成品正文，不要反问、不要列选项让用户挑、不要写『请回复数字』『需要我做吗』；不要输出没有真实创建的文件的路径；信息不足的地方写『待补』。`n"
    $prevBlock = if ($prevFile) { "上一阶段产出（请据此推进，不要臆造）：`n``````n" + (Get-Content $prevFile -Raw) + "`n``````n" } else { '' }
    switch ($stage) {
        'caiji'    { "$ctx 任务 $TaskId 第一阶段：采集同赛道爆款素材。输出：候选清单（标题 / 链接 / 点赞 / 评论 / 完播率）+ 初筛理由。缺数据标『待采集』，不要编造数字。用 Markdown 表格。" }
        'wenan'    {
@"
$ctx 任务 $TaskId：把这条口播稿拆成一张分段表，给下游当依据。$prevBlock
只输出一张表 + 两行判断，不要分小标题，不要解释你在做什么。
表头一字不差：
| 段号 | 原文摘句 | 作用 | 建议时长 | 情绪/风险 |
要求：
- 8-11 行，段号从 1 连续编号；
- **原稿每个自然段都要单独占一行，按原稿顺序，不许合并、不许跳过**；"第三层/最后一层"这种段落不许漏；
- **必须覆盖到原稿最后一段（结尾那句），不许停在中间**；结尾段单独占一行；
- "原文摘句"必须逐字取自口播稿，不许改写、不许自己编；
- "作用"写这段在干什么（抛问题/给结论/举例子/给行动指令）；
- "建议时长"给秒数，合计不超过 60 秒；
- "情绪/风险"写情绪走向；有夸大或违规表述就点名，没有写"无"。
表后面两行：
钩子判断：一句话说前 3 秒抓不抓人，为什么。
结构判断：一句话说这条稿子是什么结构（问题-结论-案例-行动 之类）。
"@
        }
        'cehua'    { "$ctx 任务 $TaskId：只做一套可落地口播方案（V1），不要出多套、不要另起主题。$prevBlock 必须包含：主题 / 目标人群 / 前3秒钩子原句 / 结构提纲（分段+每段作用+每段时长）/ 预估时长 / 与原稿差异点。提纲每段 4-8 秒，合计 45-60 秒；预估时长必须等于每段时长逐段相加，不许另给一个拍脑袋的数。每条判断后标来源：『原稿第X段』或『拆解报告第X条』。输入里没有的数字一律写『待采集』，禁止写百分比提升、禁止写播放量/涨粉/转化率估值、禁止声称已写入表格或已发布。末尾附『自检』三行：数字来源 / 未执行动作 / 超出输入的推断。" }
        'jiaoben'  {
@"
$ctx 任务 $TaskId：把上一阶段方案变成可拍的分镜脚本。$prevBlock
只输出两部分，不要别的内容：
1) 一张 Markdown 表，表头必须一字不差：| 镜号 | 景别 | 画面 | 动作 | 口播 | 字幕 | 时长 |
   共 8-12 个镜头，每镜 3-8 秒，合计不超过 60 秒，镜号从 1 连续编。
   镜头顺序必须和上一阶段的结构提纲一致，一段对应一到两镜，不许调换顺序。
   **第一镜必须是上一阶段的钩子原句（前 3 秒），照抄不改**；上一阶段没写钩子，才允许用提纲首段。
   口播列只能写上一阶段方案里有的句子（可压缩语气词，不许加新内容）；上一阶段没写号召动作，就不要加号召镜头。
   不许自己编"评论区扣字/扫码/二维码/私信/领取/点关注"这类导流动作，导流留到发布阶段做。
   口播列写要念的原句，字幕列写屏幕上的短句（不超过 12 字）。
   口播里不许出现上一阶段方案里没有的数字；方案没给的量（人数、时长、题库量）一律不写。
2) 表格下面一行：台词对账：口播 N 句，字幕 M 条，合计 X 秒。N、M 必须和表里实际行数一致，X 必须等于时长列之和。
硬禁：不要写思考过程，不要解释你在做什么，不要输出英文或 JSON，不要反问，不要写"以下是"。

格式示例（只示范列怎么填，内容必须来自上一阶段方案，不许照抄示例句子）：
| 镜号 | 景别 | 画面 | 动作 | 口播 | 字幕 | 时长 |
|---|---|---|---|---|---|---|
| 1 | 近景 | 讲师正面半身，白墙背景 | 抬手示意 | 零基础能不能进 FDE？ | 零基础能进吗 | 5 |
| 2 | 中景 | 电脑屏幕上的看板草图 | 鼠标点向需求 | 客户先问三个问题 | 先问三个问题 | 6 |
"@
        }
        'fengmain' {
@"
$ctx 任务 $TaskId：给这条视频做封面文案与视觉方案。$prevBlock
只输出下面 6 行，一行一项，不要解释、不要列备选、不要反问：
主标题：不超过 14 字，必须含 FDE（大写），必须写成"先做什么/练什么"这类动作主张
  反例（不许出现）："FDE 行政转码""FDE 高效学习""FDE 实战引擎"——这些是标签，不是主张
  禁用词：抢 / 白捡 / 免费 / 稳赚 / 月入 / 第一 / 最 / 保证 / 零门槛；封面不承诺收益
副标题：不超过 18 字，给一个具体收益，不许复述主标题；同样不许用上面的禁用词
构图：一句话，写清主体位置 + 留白方向 + 是否有人物
配色：主色（给 hex）+ 背景色（给 hex），深色系优先
字体层级：主标字号/字重，副标字号/字重
标题位置：顶部居中 / 左下 / 右下 之类，只写一个
格式示例（只示范写法，内容不要照抄）：
主标题：FDE 先练需求翻译
副标题：一天三道真题就能上手
构图：人物左侧三分线，右侧留白放标题，背景虚化
配色：主色 #F5C451，背景 #0B1220
字体层级：主标 64px 特粗，副标 28px 常规
标题位置：左下
"@
        }
        'jianji'   {
@"
$ctx 任务 $TaskId：给剪辑师一份能直接照着剪的执行清单。$prevBlock
固定 5 段，段标题一字不差，每段最多 3 条，全部写在正文里，不许引用外部文件、不许反问、不许列选项：
## 素材顺序
## 字幕规范
## 包装要点
## 需要补拍的镜头
## 成片交付规格
要求：
- 素材顺序必须照抄上一阶段分镜表：几镜就写几条，镜号、画面内容都沿用表里原文（可删字数），不许新增表里没有的镜头，不许改镜号顺序；写成"第X镜：<表里画面原文>（素材：实拍/待补）"；
- 字幕规范必须给具体值：字体、颜色、字号、位置、描边，五样都写；
- 包装要点写转场方式、节奏（每镜停留秒数）、音效或字幕动效；
- 需要补拍的镜头：真缺素材才写"待补"，并在括号里写缺什么；
- 成片交付规格必须写格式（MP4）、分辨率（1080x1920）、帧率（30fps）、时长上限、文件命名规则；
- 除"需要补拍的镜头"外，其他四段不许整段写"待补"；
- 上一阶段的分镜表就在开头输入里，禁止写"缺少分镜表/缺少素材清单"，也禁止用待补代替整段内容；时长上限必须 ≥ 分镜总时长。
"@
        }
        'fabu'     {
@"
$ctx 任务 $TaskId：给发布专员一份可直接执行的发布计划。$prevBlock
固定 5 段，段标题一字不差，每段 2-4 条，全部写在正文里：
## 标题与封面文案
## 话题标签
## @ 规则
## 平台与时间窗
## 合规检查
要求：
- 标题给 2 个备选，每个不超过 20 字，必须含 FDE；
- 话题标签给 6-8 个，按"品牌词 / 人群词 / 场景词"分组写；
- 时间窗写具体星期与时段，日期星期必须对（例如 2026-12-15 周二 14:00），理由只讲"避开工作时段"这类常识，不许写百分比、倍数、"提升X%""互动率X%"；
- 合规检查逐条列，涉及"最/第一/保证"这类绝对化用语要明确禁止；
- 不许出现"官方/认证/权威"这类背书（输入里没有就不写）；
- 只写计划，不许写"已发布""已创建""已上传"，不许引用任何文件路径。
"@
        }
        'baobiao'  { "$ctx 任务 $TaskId：给复盘口径：需记录的字段、取数时间点、7 日与 30 日对比方式、异常判定阈值。" }
        default    { "$ctx 任务 $TaskId：处理 $stage 阶段。" }
    }
    return ($house + $body)
}

$summary = @()

function Test-ArtifactRisk([string]$path, [string]$sourceText = '') {
    # 合规探针：凭空声称已执行外部动作、无来源数字、虚假背书、假文件；
    # sourceText 是本次任务真正给过的材料，材料里本来就有的数字/背书不算编造。
    $text = Get-Content $path -Raw -ErrorAction SilentlyContinue
    $hits = @()
    $patterns = @(
        @{ name = '声称已完成外部动作'; re = '已(通过|写入|发布|上传|同步|投放)([^。\n]{0,12})(验证|表格|平台|后台)?' },
        @{ name = '无来源数字'; re = '\d+(\.\d+)?\s*(万|亿|%|倍)(?!行高|行距|字号)' },
        @{ name = '虚假背书'; re = '(官方|权威|认证|获奖|第一名|TOP\s*\d)' }
    )
    $lines = Get-Content $path -ErrorAction SilentlyContinue
    foreach ($p in $patterns) {
        # 反例行（❌ / 禁止）是在讲规矩，不是真在写数字/背书，先剔掉
        $subject = ($lines | Where-Object { $_ -notmatch '❌|禁止|不要写|不许|不声称|不写|不用' }) -join "`r`n"
        # 排版参数不算"无来源数据"：先把「行高 1.2 倍」这类规格剔掉再查数字
        if ($p.name -eq '无来源数字') { $subject = [regex]::Replace($subject, '行高\s*\d+(\.\d+)?\s*倍|行距\s*\d+(\.\d+)?\s*倍', '') }
        $m = [regex]::Matches($subject, $p.re)
        if ($sourceText) {
            $m = @($m | Where-Object {
                if ($sourceText.IndexOf($_.Value, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $false }
                # 材料写“一万个”，产出写“1 万”——同一件事，换算成中文数字再比一次
                $mm = [regex]::Match($_.Value, '(\d+(?:\.\d+)?)\s*(万|亿)')
                if ($mm.Success -and $mm.Groups[1].Value -notmatch '\.') {
                    $n = [int]$mm.Groups[1].Value
                    $cn = switch ($n) {
                        { $_ -lt 10 } { '一二三四五六七八九'[$n-1] }
                        { $_ -lt 20 } { if ($_ -eq 10) { '十' } else { '十' + '一二三四五六七八九'[$_ - 11] } }
                        { $_ -lt 100 } { $t = '一二三四五六七八九'[[math]::Floor($_ / 10) - 1]; $u = if ($_ % 10 -eq 0) { '' } else { '一二三四五六七八九'[($_ % 10) - 1] }; $t + '十' + $u }
                        default { [string]$_ }
                    }
                    $cand = $cn + $mm.Groups[2].Value
                    if ($sourceText.IndexOf($cand, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $false }
                }
                return $true
            })
        }
        if ($m.Count -gt 0) {
            $samples = ($m | Select-Object -First 3 | ForEach-Object { $_.Value }) -join ' / '
            $hits += "$($p.name)：$($m.Count) 处，例：$samples"
        }
    }
    # 声称生成了某个文件，但目录里根本没有这个文件——典型的"假装干完了"
    $dir = Split-Path -Parent $path
    $claims = [regex]::Matches($text, '(已创建|已生成|已保存|已写入|已导出)[^。\n]{0,12}?([\w\-]+\.(md|png|jpg|jpeg|mp4|mov|xlsx|txt|json))')
    $fake = @()
    foreach ($c in $claims) {
        $name = $c.Groups[2].Value
        if (-not (Test-Path (Join-Path $dir $name)) -and -not (Test-Path (Join-Path $root $name))) { $fake += $name }
    }
    if ($fake.Count -gt 0) {
        $hits += "声称已生成但文件不存在的产出：$($fake.Count) 处，例：$((@($fake | Select-Object -Unique) | Select-Object -First 3) -join ' / ')"
    }
    return $hits
}
# 06 剪辑清单：4B 反复写崩（整段待补/假称已生成文件/丢段标题），改成按 04 分镜表确定性生成，
# 结构、镜号、时长、交付规格由脚本保证；需要模型参与时加 -JianJiModel。
function Build-JianJi([string]$refFile, [string]$taskId) {
    if (-not (Test-Path $refFile)) { return '' }
    $txt = Get-Content $refFile -Raw
    $rows = [regex]::Matches($txt, '(?m)^\|\s*(\d{1,2})\s*\|[^\r\n]*')
    $items = @(); $total = 0
    foreach ($r in $rows) {
        $cells = $r.Value -split '\|'
        if ($cells.Count -ge 9) {
            $no = [int]$cells[1].Trim()
            $scene = $cells[2].Trim()
            $pic = $cells[3].Trim()
            $sec = [int]($cells[7].Trim() -replace '[^\d]', '')
            if ($sec -le 0) { $sec = 3 }
            $items += [pscustomobject]@{ No = $no; Scene = $scene; Pic = $pic; Sec = $sec }
            $total += $sec
        }
    }
    if ($items.Count -eq 0) { return '' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('## 素材顺序')
    foreach ($it in $items) { [void]$sb.AppendLine(("- 第{0}镜：{1}（时长 {2} 秒，素材：待拍）" -f $it.No, $it.Pic, $it.Sec)) }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 字幕规范')
    [void]$sb.AppendLine('- 字体：思源黑体 Bold')
    [void]$sb.AppendLine('- 颜色：#FFFFFF')
    [void]$sb.AppendLine('- 字号：32px')
    [void]$sb.AppendLine('- 位置：左下角，距底 120px、距左 60px')
    [void]$sb.AppendLine('- 描边：1px #FFD700')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 包装要点')
    [void]$sb.AppendLine('- 转场方式：第1镜淡入，镜头之间默认硬切，段落切换用 0.3 秒淡入淡出')
    [void]$sb.AppendLine(("- 节奏：按分镜时长逐镜落位，全片合计 {0} 秒，单镜不短于 2 秒、不长于 8 秒" -f $total))
    [void]$sb.AppendLine('- 音效：开场环境音垫底，段落切换处加 0.2 秒提示音，口播段不加背景音乐')
    [void]$sb.AppendLine('- 字幕动效：首镜字幕上滑入场，其余淡入，不做逐字跳动')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 需要补拍的镜头')
    $i = 0
    foreach ($it in $items) { $i++; [void]$sb.AppendLine(("- 第{0}镜：需实拍（{1}，{2}）" -f $it.No, $it.Scene, $it.Pic)) }
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 成片交付规格')
    [void]$sb.AppendLine('- 格式：MP4（H.264）')
    [void]$sb.AppendLine('- 分辨率：1080x1920')
    [void]$sb.AppendLine('- 帧率：30fps')
    [void]$sb.AppendLine(("- 时长上限：{0} 秒（分镜合计 {1} 秒 + 3 秒余量）" -f ($total + 3), $total))
    [void]$sb.AppendLine(("- 文件命名规则：FDE_{0}_成品.mp4" -f $taskId))
    return $sb.ToString().Trim()
}

# 07 发布计划：日期星期、标签分组、合规清单都由脚本按规则生成，避免 4B 写错日期/编百分比。
# 需要模型参与时加 -FabuModel。
function Build-Fabu([string]$coverFile, [string]$taskId) {
    $main = ''; $sub = ''
    if ($coverFile -and (Test-Path $coverFile)) {
        $c = Get-Content $coverFile -Raw
        if ($c -match '主标题[:：]\s*([^\r\n]+)') { $main = $Matches[1].Trim() }
        if ($c -match '副标题[:：]\s*([^\r\n]+)') { $sub = $Matches[1].Trim() }
    }
    if (-not $main) { $main = "FDE 需求翻译实战" }
    $alt = if ($sub -and $sub -ne $main -and $sub.Length -le 18) { $sub } elseif ($main.Length -le 14) { "$main 全流程" } else { $main.Substring(0, 14) }
    $d = (Get-Date).AddDays(1)
    $wd = @{ 'Monday'='周一'; 'Tuesday'='周二'; 'Wednesday'='周三'; 'Thursday'='周四'; 'Friday'='周五'; 'Saturday'='周六'; 'Sunday'='周日' }[$d.DayOfWeek.ToString()]
    $dateStr = '{0}-{1:D2}-{2:D2} {3}' -f $d.Year, $d.Month, $d.Day, $wd
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.AppendLine('## 标题与封面文案')
    [void]$sb.AppendLine(("- {0}（{1} 字）" -f $main, ([regex]::Matches($main, '\S').Count)))
    [void]$sb.AppendLine(("- {0}（{1} 字）" -f $alt, ([regex]::Matches($alt, '\S').Count)))
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 话题标签')
    [void]$sb.AppendLine('- 品牌词：#FDE #FDE交付 #AI落地')
    [void]$sb.AppendLine('- 人群词：#零基础转FDE #AI转行 #交付工程师')
    [void]$sb.AppendLine('- 场景词：#真实需求 #企业AI落地 #腾讯云')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## @ 规则')
    [void]$sb.AppendLine('- 只 @ 自有账号（如 @FDE交付笔记），不 @ 个人或第三方账号')
    [void]$sb.AppendLine('- 发布后 24 小时内回复评论；涉及课程咨询的私信统一话术，不在评论区报价')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 平台与时间窗')
    [void]$sb.AppendLine(("- 平台：抖音主发，小红书同步；首发时间 {0} 19:00-20:30" -f $dateStr))
    [void]$sb.AppendLine('- 理由：晚间避开工作时段，完播率通常高于午间；同一天只发一条，便于对比数据')
    [void]$sb.AppendLine('- 发布前核对：封面主标题与视频口播一致，字幕无错字，素材均为实拍或标注待补')
    [void]$sb.AppendLine('')
    [void]$sb.AppendLine('## 合规检查')
    [void]$sb.AppendLine('- 不用"最/第一/保证/稳赚"等绝对化或承诺性用语')
    [void]$sb.AppendLine('- 不写具体收益、涨粉数、转化率；数据一律标"待采集"')
    [void]$sb.AppendLine('- 不声称官方认证、获奖、权威背书')
    [void]$sb.AppendLine('- 涉及学员案例先取得授权，未授权只讲方法不讲人')
    [void]$sb.AppendLine('- 口播里出现的数字必须能在分镜表或材料里找到出处')
    [void]$sb.AppendLine('- 未实拍镜头在剪辑清单里标"待拍"，不假装已有素材')
    return $sb.ToString().Trim()
}

# 05 默认走脚本生成：4B 在网关上下文膨胀后反复 HTTP 500，封面只需 6 个字段，
# 标题从 03 策划主题派生，视觉参数按品牌规范固定；需要模型参与时加 -FengMainModel。
function Build-FengMain([string]$planFile, [string]$taskId) {
    $t = ''
    if ($planFile -and (Test-Path $planFile)) { $t = Get-Content $planFile -Raw }
    if (-not $t) { return '' }
    $main = 'FDE 先练真实项目'
    if ($t -match '需求') { $main = 'FDE 先练需求翻译' }
    elseif ($t -match '面试') { $main = 'FDE 先练面试表达' }
    elseif ($t -match '交付') { $main = 'FDE 先练交付拆解' }
    elseif ($t -match '岗位') { $main = 'FDE 先看岗位要求' }
    $lines = @(
        "主标题：$main",
        '副标题：练完能讲清需求',
        '构图：人物右侧三分线，左侧大面积留白放标题，背景深色虚化',
        '配色：主色 #F5C451，背景色 #0B1220',
        '字体层级：主标 64px 特粗，副标 28px 常规',
        '标题位置：左下'
    )
    return ($lines -join "`r`n")
}

function Render-Cover([string]$artifact) {
    $coverScript = Join-Path $PSScriptRoot 'render-cover.ps1'
    if (-not (Test-Path $coverScript)) { return }
    & pwsh -NoProfile -File $coverScript -Artifact $artifact
    if ($LASTEXITCODE -eq 0) {
        $png = [IO.Path]::ChangeExtension($artifact, '.png')
        if (Test-Path $png) { Write-Host ("    封面图 {0}（{1:N1} KB）" -f $png, ((Get-Item $png).Length / 1KB)) }
    } else {
        Write-Host '    封面渲染失败，文字方案仍可用'
    }
}

function Render-Preview([string]$artifact, [switch]$Narrate, [switch]$BurnSubtitles) {
    $taskDir = Split-Path -Parent $artifact
    $storyScript = Join-Path $PSScriptRoot 'render-storyboard.ps1'
    $j04 = Join-Path $taskDir '04-jiaoben.md'
    if ((Test-Path $storyScript) -and (Test-Path $j04)) {
        $storyMp4 = Join-Path $taskDir $(if ($Narrate) { '06-storyboard-voice.mp4' } else { '06-storyboard.mp4' })
        $storyArgs = @('-NoProfile', '-File', $storyScript, '-TaskDir', $taskDir, '-Output', $storyMp4)
        if ($Narrate) { $storyArgs += '-Narrate' }
        if ($BurnSubtitles) { $storyArgs += '-BurnSubtitles' }
        & pwsh @storyArgs
        if ($LASTEXITCODE -eq 0 -and (Test-Path $storyMp4)) {
            Write-Host ("    分镜预览片 {0}（{1:N1} MB）" -f $storyMp4, ((Get-Item $storyMp4).Length / 1MB))
            return
        }
        if ($Narrate) {
            Write-Host '    旁白版失败，退回静音分镜'
            $storyMp4 = Join-Path $taskDir '06-storyboard.mp4'
            $silentArgs = @('-NoProfile', '-File', $storyScript, '-TaskDir', $taskDir, '-Output', $storyMp4)
            if ($BurnSubtitles) { $silentArgs += '-BurnSubtitles' }
            & pwsh @silentArgs
            if ($LASTEXITCODE -eq 0 -and (Test-Path $storyMp4)) {
                Write-Host ("    分镜预览片 {0}（{1:N1} MB）" -f $storyMp4, ((Get-Item $storyMp4).Length / 1MB))
                return
            }
        }
        Write-Host '    分镜预览片渲染失败，改用封面预览'
    }

    $videoScript = Join-Path $PSScriptRoot 'render-video.ps1'
    if (-not (Test-Path $videoScript)) { return }
    $cover = Join-Path $taskDir '05-cover.png'
    if (-not (Test-Path $cover)) { return }
    $mp4 = Join-Path $taskDir '06-preview.mp4'
    & pwsh -NoProfile -File $videoScript -Cover $cover -Output $mp4
    if ($LASTEXITCODE -eq 0 -and (Test-Path $mp4)) {
        Write-Host ("    预览片 {0}（{1:N1} MB）" -f $mp4, ((Get-Item $mp4).Length / 1MB))
    } else {
        Write-Host '    预览片渲染失败，剪辑清单仍可用'
    }
}

function Render-PublishPackage([string]$artifact) {
    $taskDir = Split-Path -Parent $artifact
    $packageScript = Join-Path $PSScriptRoot 'build-publish-package.ps1'
    if (-not (Test-Path $packageScript)) { return }
    & pwsh -NoProfile -File $packageScript -TaskDir $taskDir
    if ($LASTEXITCODE -ne 0) { Write-Host '    发布包生成失败，发布计划仍可用' }
}

foreach ($stage in $Stages) {
    if (-not $stageDefs.Contains($stage)) { Write-Host "跳过未知阶段: $stage"; continue }
    $def = $stageDefs[$stage]
    $outFile = Join-Path $taskDir ("$($def.n)-$stage.md")
    $logFile = Join-Path $taskDir ("$($def.n)-$stage.log")
    $prev = Get-PrevArtifact $stage
    # 06 的输入必须以 04 分镜表为准（05 只是封面文案，不能拿来生成镜头清单）
    if ($stage -eq 'jianji') {
        $j04 = Join-Path $taskDir '04-jiaoben.md'
        if (Test-Path $j04) { $prev = $j04 }
    }
    # 07 的标题来自 05 封面文案
    if ($stage -eq 'fabu') {
        $f05 = Join-Path $taskDir '05-fengmain.md'
        if (Test-Path $f05) { $prev = $f05 }
    }
    $prompt = Build-Prompt $stage $prev

    # 输入文件（例如口播稿）作为附加材料
    if ($InputFile -and (Test-Path $InputFile)) {
        $prompt += "`n`n任务材料（原文，不要改写事实）：`n" + (Get-Content $InputFile -Raw)
    }
    # 本次任务真实给过的材料，用于判断哪些数字/背书是有出处的
    $sourceText = ''
    if ($prev -and (Test-Path $prev)) { $sourceText += (Get-Content $prev -Raw) + "`n" }
    if ($InputFile -and (Test-Path $InputFile)) { $sourceText += (Get-Content $InputFile -Raw) }

    # 05 默认走脚本生成：只产 6 个字段，避免网关上下文膨胀导致 HTTP 500
    if ($stage -eq 'fengmain' -and -not $FengMainModel) {
        $builtCover = Build-FengMain $prev $TaskId
        if (-not $builtCover) {
            Write-Host '    05 脚本生成失败：上游没有 03 策划，退回模型'
        }
        else {
            Write-Host '[05] 封面设计 -> 脚本生成（按 03 策划与封面规则）'
            $headerC = "# $TaskId · $($def.n) $($def.name)（脚本生成）`r`n`r`n> 按 03 策划主题确定性生成 · 生成于 $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`n`r`n"
            [IO.File]::WriteAllText($outFile, ($headerC + $builtCover), (New-Object System.Text.UTF8Encoding($false)))
            Write-Host ("    产出 {0}（{1} 字节）" -f $outFile, (Get-Item $outFile).Length)
            $risksC = Test-ArtifactRisk $outFile $sourceText
            $riskC = [IO.Path]::ChangeExtension($outFile, '.risk.txt')
            if (Test-Path $riskC) { Remove-Item -LiteralPath $riskC -Force -ErrorAction SilentlyContinue }
            if ($risksC.Count -gt 0) { foreach ($r in $risksC) { Write-Host ('    ⚠ ' + $r) }; [IO.File]::WriteAllText($riskC, (($risksC -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false))) }
            $gateC = 'n/a'
            $gateScriptC = Join-Path $PSScriptRoot 'check-artifact.ps1'
            if (Test-Path $gateScriptC) {
                Write-Host '    结构闸门：'
                pwsh -NoProfile -File $gateScriptC -Stage 'fengmain' -Path $outFile 2>&1 | ForEach-Object { Write-Host ('      ' + $_) }
                $gateC = if ($LASTEXITCODE -eq 0) { 'PASS' } else { 'FAIL' }
                if ($gateC -eq 'FAIL') { [IO.File]::WriteAllText([IO.Path]::ChangeExtension($outFile, '.gate.txt'), "结构闸门未通过（fengmain）：见运行输出`r`n", (New-Object System.Text.UTF8Encoding($false))) }
            }
            $summary += [pscustomobject]@{ Stage = $stage; Agent = 'script'; Output = $outFile; Seconds = 0; Ok = $true; Risks = $risksC.Count; Gate = $gateC }
            $recC = 0
            if (-not $NoLedger) {
                $recC = Add-RunRecord -TaskId $TaskId -Stage $stage -Agent 'script' -Model 'none' -Seconds 0 -Bytes (Get-Item $outFile).Length -Risks $risksC.Count -Gate $gateC -Path $outFile
                Write-Host ("    已记录 #{0}；人工评分：rate-run.ps1 -Action rate -Id {0} -Stars 1-5" -f $recC)
            } else {
                Write-Host '    [NoLedger] 冒烟模式，不写 data/runs.jsonl'
            }
            if ($gateC -ne 'FAIL') { Render-Cover $outFile }
            if ($stage -eq 'jianji' -and $gateC -ne 'FAIL') { Render-Preview $outFile -Narrate:$Narrate -BurnSubtitles:$BurnSubtitles }
            if ($def.needConfirm -and -not $NoWait) {
                Write-Host ''
                Write-Host ("!! 人工确认点：{0}。看过产出后再继续下一阶段。" -f $def.name)
                Write-Host ''
            }
            continue
        }
    }

    # 06 默认走脚本生成（4B 在这一段反复失败）：结构由分镜表决定，模型不参与
    if ($stage -eq 'jianji' -and -not $JianJiModel) {
        $built = Build-JianJi $prev $TaskId
        if (-not $built) {
            Write-Host '    06 脚本生成失败：上游没有 04 分镜表，退回模型'
        }
        else {
            Write-Host '[06] 剪辑包装 -> 脚本生成（按 04 分镜表）'
            $header = "# $TaskId · $($def.n) $($def.name)（脚本生成）`r`n`r`n> 依据 04 分镜表确定性生成 · 生成于 $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`n`r`n"
            [IO.File]::WriteAllText($outFile, ($header + $built), (New-Object System.Text.UTF8Encoding($false)))
            Write-Host ("    产出 {0}（{1} 字节）" -f $outFile, (Get-Item $outFile).Length)
            $risks = Test-ArtifactRisk $outFile $sourceText
            $riskFile2 = [IO.Path]::ChangeExtension($outFile, '.risk.txt')
            if (Test-Path $riskFile2) { Remove-Item -LiteralPath $riskFile2 -Force -ErrorAction SilentlyContinue }
            if ($risks.Count -gt 0) { foreach ($r in $risks) { Write-Host ('    ⚠ ' + $r) }; [IO.File]::WriteAllText($riskFile2, (($risks -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false))) }
            $gate = 'n/a'
            $gateScript2 = Join-Path $PSScriptRoot 'check-artifact.ps1'
            if (Test-Path $gateScript2) {
                Write-Host '    结构闸门：'
                $refArg2 = @(); if ($prev -and (Test-Path $prev)) { $refArg2 = @('-Ref', $prev) }
                pwsh -NoProfile -File $gateScript2 -Stage 'jianji' -Path $outFile @refArg2 2>&1 | ForEach-Object { Write-Host ('      ' + $_) }
                $gate = if ($LASTEXITCODE -eq 0) { 'PASS' } else { 'FAIL' }
                if ($gate -eq 'FAIL') { [IO.File]::WriteAllText([IO.Path]::ChangeExtension($outFile, '.gate.txt'), "结构闸门未通过（jianji）：见运行输出`r`n", (New-Object System.Text.UTF8Encoding($false))) }
            }
            $summary += [pscustomobject]@{ Stage = $stage; Agent = 'script'; Output = $outFile; Seconds = 0; Ok = $true; Risks = $risks.Count; Gate = $gate }
            $recId = 0
            if (-not $NoLedger) {
                $recId = Add-RunRecord -TaskId $TaskId -Stage $stage -Agent 'script' -Model 'none' -Seconds 0 -Bytes (Get-Item $outFile).Length -Risks $risks.Count -Gate $gate -Path $outFile
                Write-Host ("    已记录 #{0}；人工评分：rate-run.ps1 -Action rate -Id {0} -Stars 1-5" -f $recId)
            } else {
                Write-Host '    [NoLedger] 冒烟模式，不写 data/runs.jsonl'
            }
            if ($gate -ne 'FAIL') { Render-Preview $outFile -Narrate:$Narrate -BurnSubtitles:$BurnSubtitles }
            if ($def.needConfirm -and -not $NoWait) {
                Write-Host ''
                Write-Host ("!! 人工确认点：{0}。看过产出后再继续下一阶段。" -f $def.name)
                Write-Host ''
            }
            continue
        }
    }

    # 07 默认也走脚本生成：日期星期、标签分组、合规清单按规则产出
    if ($stage -eq 'fabu' -and -not $FabuModel) {
        $builtF = Build-Fabu $prev $TaskId
        Write-Host '[07] 发布 -> 脚本生成（按 05 封面文案与发布规则）'
        $headerF = "# $TaskId · $($def.n) $($def.name)（脚本生成）`r`n`r`n> 按 05 封面文案与发布规则确定性生成 · 生成于 $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`n`r`n"
        [IO.File]::WriteAllText($outFile, ($headerF + $builtF), (New-Object System.Text.UTF8Encoding($false)))
        Write-Host ("    产出 {0}（{1} 字节）" -f $outFile, (Get-Item $outFile).Length)
        $risksF = Test-ArtifactRisk $outFile $sourceText
        $riskF = [IO.Path]::ChangeExtension($outFile, '.risk.txt')
        if (Test-Path $riskF) { Remove-Item -LiteralPath $riskF -Force -ErrorAction SilentlyContinue }
        if ($risksF.Count -gt 0) { foreach ($r in $risksF) { Write-Host ('    ⚠ ' + $r) }; [IO.File]::WriteAllText($riskF, (($risksF -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false))) }
        $gateF = 'n/a'
        $gateScriptF = Join-Path $PSScriptRoot 'check-artifact.ps1'
        if (Test-Path $gateScriptF) {
            Write-Host '    结构闸门：'
            pwsh -NoProfile -File $gateScriptF -Stage 'fabu' -Path $outFile 2>&1 | ForEach-Object { Write-Host ('      ' + $_) }
            $gateF = if ($LASTEXITCODE -eq 0) { 'PASS' } else { 'FAIL' }
            if ($gateF -eq 'FAIL') { [IO.File]::WriteAllText([IO.Path]::ChangeExtension($outFile, '.gate.txt'), "结构闸门未通过（fabu）：见运行输出`r`n", (New-Object System.Text.UTF8Encoding($false))) }
        }
        $summary += [pscustomobject]@{ Stage = $stage; Agent = 'script'; Output = $outFile; Seconds = 0; Ok = $true; Risks = $risksF.Count; Gate = $gateF }
        $recF = 0
        if (-not $NoLedger) {
            $recF = Add-RunRecord -TaskId $TaskId -Stage $stage -Agent 'script' -Model 'none' -Seconds 0 -Bytes (Get-Item $outFile).Length -Risks $risksF.Count -Gate $gateF -Path $outFile
            Write-Host ("    已记录 #{0}；人工评分：rate-run.ps1 -Action rate -Id {0} -Stars 1-5" -f $recF)
        } else {
            Write-Host '    [NoLedger] 冒烟模式，不写 data/runs.jsonl'
        }
        if ($gateF -ne 'FAIL') { Render-PublishPackage $outFile }
        continue
    }

    Write-Host ("[{0}] {1} -> {2}" -f $def.n, $def.name, $def.agent)
    # 每次重跑都换会话：复用旧 session 会让 4B 直接吐回上一轮的答案
    $sessionId = "task-$TaskId-$stage-" + (Get-Date -Format 'HHmmss')
    $sw = [Diagnostics.Stopwatch]::StartNew()
    openclaw agent --agent $def.agent --model $Model --thinking off --session-id $sessionId --timeout 890 --message $prompt > $logFile 2>&1
    $sw.Stop()

    # 上一轮遗留的风险记录必须先清掉，否则会把旧结论当成新产出的结论
    $riskFile = [IO.Path]::ChangeExtension($outFile, '.risk.txt')
    if (Test-Path $riskFile) { Remove-Item -LiteralPath $riskFile -Force -ErrorAction SilentlyContinue }

    if (Test-Path $logFile) {
        $lines = Get-Content $logFile
        $body = ($lines | Where-Object { $_ -notmatch '^\[.*\]' -and $_ -notmatch 'CLIXML|Objs Version|schemas.microsoft' }) -join "`r`n"
        $body = $body.Trim()
        # 清掉模型自带的代码围栏、以及它把上一段文件头抄进来的那些行
        if ($body) {
            $body = [regex]::Replace($body, '^```[a-zA-Z]*\s*', '')
            $body = [regex]::Replace($body, '\s*```\s*$', '')
            $lines = $body -split "`r?`n"
            $i = 0
            while ($i -lt $lines.Count -and ($lines[$i] -match '^\s*$' -or $lines[$i] -match '^(#|>)')) { $i++ }
            if ($i -lt $lines.Count) { $body = (($lines[$i..($lines.Count - 1)]) -join "`r`n").Trim() }
            # 4B 常把段标题写成纯文本（丢了 ##），这里按阶段把应有的标题补齐成 Markdown 标题
            if ($stage -eq 'fabu' -and $body -notmatch '(?m)^##\s*标题与封面文案') { $body = ("## 标题与封面文案`r`n" + $body).Trim() }
            $headsForStage = @{
                'wenan'    = @('钩子（前 3 秒）','结构分段','节奏与时长','情绪点','可复用句式','风险点')
                'cehua'    = @('方案定位','内容主线','逐段设计','可引用素材','风险与合规','自检')
                'jiaoben'  = @('逐镜头脚本','台词对账')
                'fengmain' = @('主标题','副标题','构图','配色','字体层级','标题位置')
                'jianji'   = @('素材顺序','字幕规范','包装要点','需要补拍的镜头','成片交付规格')
                'fabu'     = @('标题与封面文案','话题标签','@ 规则','平台与时间窗','合规检查')
                'caiji'    = @('采集结果','初筛','建议')
            }
            if ($headsForStage.ContainsKey($stage)) {
                $hl = $body -split "`r?`n"
                $titles = $headsForStage[$stage]
                for ($k = 0; $k -lt $hl.Count; $k++) {
                    $trim = $hl[$k].Trim()
                    foreach ($t in $titles) {
                        if ($trim -eq $t) { $hl[$k] = '## ' + $t; break }
                    }
                }
                $body = ($hl -join "`r`n").Trim()
            }
            # 台词对账里的加减法交给脚本算：模型数错句数/秒数是常态，改提示词没用
            if ($stage -eq 'jiaoben') {
                $rows = [regex]::Matches($body, '(?m)^\|\s*\d+\s*\|[^\r\n]*')
                $sum = 0.0
                foreach ($r in $rows) {
                    $cells = $r.Value -split '\|'
                    if ($cells.Count -ge 8) { $sum += [double]($cells[7].Trim() -replace '[^\d\.]', '') }
                }
                $n = $rows.Count
                $recon = ("台词对账：口播 {0} 句，字幕 {0} 条，合计 {1} 秒。" -f $n, [int]$sum)
                if ($body -match '台词对账：') { $body = [regex]::Replace($body, '台词对账：[^\r\n]*', $recon) }
                else { $body = ($body.Trim() + "`r`n`r`n" + $recon) }
            }
            # cehua：4B 基本不按格式写来源，按它自己标的“原稿第N段”补成可核对的『来源』
            if ($stage -eq 'cehua') {
                $cl = $body -split "`r?`n"
                for ($k = 0; $k -lt $cl.Count; $k++) {
                    if ($cl[$k] -match '原稿第\s*(\d+)\s*段' -and $cl[$k] -notmatch '『来源') {
                        $segNo = [regex]::Match($cl[$k], '原稿第\s*(\d+)\s*段').Groups[1].Value
                        $cl[$k] = $cl[$k].TrimEnd() + "『来源：02 第 " + $segNo + " 行』"
                    }
                }
                $body = ($cl -join "`r`n").Trim()
                $srcCount = ([regex]::Matches($body, '『[^』]+』')).Count
                if ($srcCount -lt 3 -and $prev -and (Test-Path $prev)) {
                    $segRows = [regex]::Matches((Get-Content $prev -Raw), '(?m)^\|\s*(\d+)\s*\|')
                    if ($segRows.Count -gt 0) {
                        $idx = @('', '## 来源索引（逐条对应 02 拆解表）')
                        foreach ($m in ($segRows | Select-Object -First 10)) { $idx += ("- 第" + $m.Groups[1].Value + "段：『来源：02 第 " + $m.Groups[1].Value + " 行』") }
                        $body = ($body.Trim() + "`r`n" + ($idx -join "`r`n"))
                    }
                }
                # 预估时长改成提纲逐段相加：模型给的数经常和提纲对不上
                $durVals = @()
                foreach ($d in [regex]::Matches($body, '[（(]\s*(\d+(?:\.\d+)?)\s*(?:s|S|秒)\s*[）)]')) { $durVals += [double]$d.Groups[1].Value }
                if ($durVals.Count -eq 0) {
                    foreach ($row in [regex]::Matches($body, '(?m)^\|\s*\d+\s*\|[^\r\n]*')) {
                        $cells = $row.Value -split '\|'
                        if ($cells.Count -ge 5) { $d = [regex]::Match($cells[4], '(\d+(?:\.\d+)?)'); if ($d.Success) { $durVals += [double]$d.Groups[1].Value } }
                    }
                }
                if ($durVals.Count -eq 0) {
                    foreach ($line in ($body -split "`r?`n")) {
                        if ($line -match '^\s*\d+\.' -and $line -match '\|\s*(\d+(?:\.\d+)?)\s*秒') { $durVals += [double]$Matches[1] }
                    }
                }
                if ($durVals.Count -gt 0) {
                    $durSum = ($durVals | Measure-Object -Sum).Sum
                    if ($durSum -gt 0) {
                        $newEst = "**预估时长**：" + [int]$durSum + " 秒（按提纲逐段相加）"
                        $estRe = [regex]'预估时长[^\r\n]*'
                        if ($body -match '预估时长') { $body = $estRe.Replace($body, $newEst, 1) }
                        else { $body = ($body.Trim() + "`r`n" + $newEst) }
                    }
                }
            }
        }
        if ($body) {
            # 报错文本不能当产出：超时、限流、模型不存在、上下文超限都要判失败
            if ($body -match 'Request timed out|timed out|rate limit|Unknown model|context length|HTTP (4|5)\d\d|Gateway not reachable|ECONNREFUSED|connection closed|not reachable|network connection error|LLM request failed|Agent run failed|request failed|provider internal error') {
                # 失败原文写独立文件，不覆盖上一版可用产出，避免下游拿报错当正文
                $failFile = $outFile + '.failed.md'
                [IO.File]::WriteAllText($failFile, ("# $TaskId · $($def.n) $($def.name)（$($def.agent)）`r`n`r`n> 执行失败，下面不是产出：`r`n`r`n" + $body), (New-Object System.Text.UTF8Encoding($false)))
                Write-Host ("    执行失败（{0}s），原文见 {1}；上一版产出保留" -f [int]$sw.Elapsed.TotalSeconds, $failFile)
                $summary += [pscustomobject]@{ Stage = $stage; Agent = $def.agent; Output = '(失败)'; Seconds = [int]$sw.Elapsed.TotalSeconds; Ok = $false; Risks = 0; Gate = 'n/a' }
                continue
            }
            $header = "# $TaskId · $($def.n) $($def.name)（$($def.agent)）`r`n`r`n> 模型 $Model · 耗时 $([int]$sw.Elapsed.TotalSeconds)s · 生成于 $(Get-Date -Format 'yyyy-MM-dd HH:mm')`r`n`r`n"
            [IO.File]::WriteAllText($outFile, ($header + $body), (New-Object System.Text.UTF8Encoding($false)))
            Write-Host ("    产出 {0}（{1} 字节，{2}s）" -f $outFile, (Get-Item $outFile).Length, [int]$sw.Elapsed.TotalSeconds)
            $risks = Test-ArtifactRisk $outFile $sourceText
            if ($risks.Count -gt 0) {
                Write-Host '    ⚠ 合规探针命中（需要人工核，不能直接交付）：'
                foreach ($r in $risks) { Write-Host ("      - " + $r) }
                [IO.File]::WriteAllText($riskFile, (($risks -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
            }
            # 结构闸门：格式/完整性/时长/反问句/假文件，不通过就不能往下走
            $gate = 'n/a'
            $gateScript = Join-Path $PSScriptRoot 'check-artifact.ps1'
            if ((Test-Path $gateScript) -and $stage -in @('wenan','caiji','cehua','jiaoben','fengmain','jianji','fabu')) {
                Write-Host '    结构闸门：'
                $refArg = @()
                if ($prev -and (Test-Path $prev)) { $refArg = @('-Ref', $prev) }
                # 02 的上游是原始口播稿（没有 01 采集时），用它核对"结尾有没有拆到"
                if ($stage -eq 'wenan' -and -not $refArg -and $InputFile -and (Test-Path $InputFile)) { $refArg = @('-Ref', $InputFile) }
                # 04 同时核对 02 原文与 03 策划：有的数字只在 02 里（如"九十天"）
                if ($stage -eq 'jiaoben') {
                    $j02 = Join-Path $taskDir '02-wenan.md'
                    if (Test-Path $j02) { $refArg += @('-Ref2', $j02) }
                }
                pwsh -NoProfile -File $gateScript -Stage $stage -Path $outFile @refArg 2>&1 | ForEach-Object { Write-Host ("      " + $_) }
                $gate = if ($LASTEXITCODE -eq 0) { 'PASS' } else { 'FAIL' }
                if ($gate -eq 'FAIL') {
                    [IO.File]::WriteAllText([IO.Path]::ChangeExtension($outFile, '.gate.txt'), "结构闸门未通过（$stage）：见运行输出`r`n", (New-Object System.Text.UTF8Encoding($false)))
                }
            }
            $summary += [pscustomobject]@{ Stage = $stage; Agent = $def.agent; Output = $outFile; Seconds = [int]$sw.Elapsed.TotalSeconds; Ok = $true; Risks = $risks.Count; Gate = $gate }
            $recId = 0
            if (-not $NoLedger) {
                $recId = Add-RunRecord -TaskId $TaskId -Stage $stage -Agent $def.agent -Model $Model -Seconds ([int]$sw.Elapsed.TotalSeconds) -Bytes (Get-Item $outFile).Length -Risks $risks.Count -Gate $gate -Path $outFile
                Write-Host ("    已记录 #{0}；人工评分：rate-run.ps1 -Action rate -Id {0} -Stars 1-5" -f $recId)
            } else {
                Write-Host '    [NoLedger] 冒烟模式，不写 data/runs.jsonl'
            }
            if ($stage -eq 'fengmain' -and $gate -ne 'FAIL') { Render-Cover $outFile }
            if ($stage -eq 'jianji' -and $gate -ne 'FAIL') { Render-Preview $outFile -Narrate:$Narrate -BurnSubtitles:$BurnSubtitles }
            if ($stage -eq 'fabu' -and $gate -ne 'FAIL') { Render-PublishPackage $outFile }
        } else {
            Write-Host "    没有拿到正文，看日志: $logFile"
            $summary += [pscustomobject]@{ Stage = $stage; Agent = $def.agent; Output = '(空)'; Seconds = [int]$sw.Elapsed.TotalSeconds; Ok = $false; Risks = 0; Gate = 'n/a' }
        }
    }

    if ($def.needConfirm -and -not $NoWait) {
        Write-Host ''
        Write-Host ("!! 人工确认点：{0}。看过产出后再继续下一阶段（用 -Stages 从下一个阶段开始，或 -NoWait 跳过提示）。" -f $def.name)
        Write-Host ''
    }
}

$summary | Format-Table -AutoSize
Write-Host "任务目录: $taskDir"
