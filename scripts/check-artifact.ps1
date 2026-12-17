# check-artifact.ps1 — 产出结构闸门
# 借鉴 shiz81463/your-best-AIGC-end-to-end-Director 的 check_storyboard.js 思路：
# 不靠模型自觉，用脚本校验格式/完整性/时长，FAIL 就打回重做。
#
# 用法：
#   pwsh -File check-artifact.ps1 -Stage jiaoben -Path "tasks\XXX\04-jiaoben.md"
#   pwsh -File check-artifact.ps1 -Stage all -Path "tasks\XXX"
# 退出码：0 全通过；1 有失败项

param(
    [Parameter(Mandatory = $true)][ValidateSet('caiji','wenan','cehua','jiaoben','fengmain','jianji','fabu','all')][string]$Stage,
    [Parameter(Mandatory = $true)][string]$Path,
    [string]$Ref = '',   # 上一阶段产出：用来核对数字有没有出处
    [string]$Ref2 = ''  # 再上一阶段（04 需要同时看 02 原文和 03 策划）
)

$ErrorActionPreference = 'Continue'
$script:failed = 0

function Fail([string]$msg) { Write-Host ("  [FAIL] " + $msg) -ForegroundColor Red; $script:failed++ }
function Pass([string]$msg) { Write-Host ("  [ ok ] " + $msg) -ForegroundColor Green }

function Read-Text([string]$file) { if (Test-Path $file) { return (Get-Content $file -Raw) } else { return $null } }

# 阿拉伯数字 → 中文数字（1-99），用于核对"九十天"和"90天"是不是同一件事
function To-CnNum([int]$n) {
    if ($n -lt 10) { return [string]('一二三四五六七八九'[$n - 1]) }
    if ($n -lt 20) { if ($n -eq 10) { return '十' } return '十' + [string]('一二三四五六七八九'[$n - 11]) }
    if ($n -lt 100) {
        $t = [string]('一二三四五六七八九'[[math]::Floor($n / 10) - 1])
        $u = if ($n % 10 -eq 0) { '' } else { [string]('一二三四五六七八九'[($n % 10) - 1]) }
        return $t + '十' + $u
    }
    return [string]$n
}

function Check-Caiji([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    if ($t -notmatch 'Markdown|表|链接') { }
    $rows = ([regex]::Matches($t, 'https?://')).Count
    if ($rows -lt 3) { Fail "真实链接少于 3 条（$rows），像没采到东西" } else { Pass "链接 $rows 条" }
    $cols = @('标题','链接','点赞','评论','完播率')
    foreach ($c in $cols) { if ($t -notmatch [regex]::Escape($c)) { Fail "缺字段：$c" } }
    if ($t -match '完播率') {
        $pending = ([regex]::Matches($t, '待采集')).Count
        if ($pending -ge 1) { Pass "缺失指标标了待采集（$pending 处）" } else { Fail "完播率没有一处『待采集』，可能编了数" }
    }
}

function Check-CeHua([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    $need = @('主题','目标人群','钩子','结构提纲','预估时长','差异')
    $missing = @($need | Where-Object { $t -notmatch [regex]::Escape($_) })
    if ($missing.Count -gt 0) { Fail ("缺要素：" + ($missing -join '、')) } else { Pass '六要素齐全' }
    $marks = ([regex]::Matches($t, '『[^』]+』')).Count
    if ($marks -lt 3) { Fail "来源标注只有 $marks 处（要求 ≥3）" } else { Pass "来源标注 $marks 处" }
    # 预估时长必须等于提纲逐段相加，别拍脑袋给个和提纲对不上的数
    $est = [regex]::Match($t, '预估时长[^\d]{0,8}(\d+(?:\.\d+)?)\s*秒')
    $durs = [regex]::Matches($t, '[（(]\s*(\d+(?:\.\d+)?)\s*(?:s|S|秒)\s*[）)]')
    $sum = 0.0
    $durVals = @()
    foreach ($d in [regex]::Matches($t, '[（(]\s*(\d+(?:\.\d+)?)\s*(?:s|S|秒)\s*[）)]')) { $durVals += [double]$d.Groups[1].Value }
    if ($durVals.Count -eq 0) {
        # 提纲写成表格时，时长在第 4 列（3s / 5 秒）
        foreach ($row in [regex]::Matches($t, '(?m)^\|\s*\d+\s*\|[^\r\n]*')) {
            $cells = $row.Value -split '\|'
            if ($cells.Count -ge 5) {
                $d = [regex]::Match($cells[4], '(\d+(?:\.\d+)?)')
                if ($d.Success) { $durVals += [double]$d.Groups[1].Value }
            }
        }
    }
    if ($durVals.Count -eq 0) {
        # 提纲写成编号行：1. xxx | 12秒 | ...
        foreach ($line in ($t -split "`r?`n")) {
            if ($line -match '^\s*\d+\.' -and $line -match '\|\s*(\d+(?:\.\d+)?)\s*秒') { $durVals += [double]$Matches[1] }
        }
    }
    if ($durVals.Count -gt 0) { $sum = ($durVals | Measure-Object -Sum).Sum }
    if ($est.Success -and $sum -gt 0) {
        $e = [double]$est.Groups[1].Value
        $tol = [math]::Max(3, 0.1 * $sum)
        if ([math]::Abs($e - $sum) -gt $tol) { Fail "预估时长 ${e}s 与提纲逐段相加 ${sum}s 相差超过容差（±$([math]::Round($tol,1))s）" }
        else { Pass "预估时长与提纲一致（${sum}s）" }
    }
    if ($t -match '\d+\s*%') {
        if ($t -match '待采集') { Pass '出现百分比但同时有待采集，需人工核' } else { Fail '出现百分比且无待采集标注' }
    }
}

function Check-JiaoBen([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    # 1. 思维泄漏：正文出现英文推理或"我需要/用户想要/工具调用"就判死
    if ($t -match 'Okay|let me|Let me|用户想要|工具调用|我需要检查|function call') { Fail '正文混入思维过程/工具调用，不是成品' }
    # 2. 必须是表格，且列齐
    $head = @('镜号','景别','画面','动作','口播','字幕','时长')
    $missing = @($head | Where-Object { $t -notmatch [regex]::Escape($_) })
    if ($missing.Count -gt 0) { Fail ("表头缺列：" + ($missing -join '、')) } else { Pass '表头七列齐全' }
    # 3. 行数（按行首的镜号数，别把时长列的 "| 3 |" 也数进去）
    $rows = ([regex]::Matches($t, '(?m)^\|\s*\d+\s*\|')).Count
    if ($rows -lt 8) { Fail "镜头行只有 $rows 行（要求 8-12）" } elseif ($rows -gt 12) { Fail "镜头行 $rows 行（超过 12）" } else { Pass "镜头 $rows 行" }
    # 4. 总时长 ≤ 60 秒
    $secs = 0
    foreach ($m in [regex]::Matches($t, '(?m)^\|\s*\d+\s*\|.*\|\s*(\d+(?:\.\d+)?)\s*(?:s|S|秒)?\s*\|')) { $secs += [double]$m.Groups[1].Value }
    if ($secs -le 0) { Fail '无法从表格读出时长' } elseif ($secs -gt 60) { Fail "合计时长 ${secs}s 超过 60s" } else { Pass "合计时长 ${secs}s" }
    # 单镜不超过 8 秒：一个镜头挂 12-15 秒，观众早划走了
    $longShots = @()
    foreach ($row in [regex]::Matches($t, '(?m)^\|\s*\d+\s*\|[^\r\n]*')) {
        $cells = $row.Value -split '\|'
        if ($cells.Count -ge 8) {
            $d = [regex]::Match($cells[7], '(\d+(?:\.\d+)?)')
            if ($d.Success -and [double]$d.Groups[1].Value -gt 8) { $longShots += ("第" + ([regex]::Match($row.Value, '^\|\s*(\d+)').Groups[1].Value) + "镜 " + $d.Groups[1].Value + "s") }
        }
    }
    if ($longShots.Count -gt 0) { Fail ("有单镜超过 8 秒：" + ($longShots -join '、')) } else { Pass '单镜时长都在 8 秒以内' }
    # 5. 台词对账必须和表里一致（模型经常报错数）
    $rec = [regex]::Match($t, '台词对账：?[^\n]*口播\s*(\d+)\s*句[^\n]*字幕\s*(\d+)\s*条[^\n]*合计\s*(\d+(?:\.\d+)?)\s*秒')
    if ($rec.Success) {
        $n = [int]$rec.Groups[1].Value; $m2 = [int]$rec.Groups[2].Value; $x = [double]$rec.Groups[3].Value
        if ($n -ne $rows) { Fail "对账说口播 $n 句，表里 $rows 行" } else { Pass "口播句数与表一致（$n）" }
        if ($m2 -ne $rows) { Fail "对账说字幕 $m2 条，表里 $rows 行" } else { Pass "字幕条数与表一致（$m2）" }
        if ([math]::Abs($x - $secs) -gt 1) { Fail "对账合计 ${x}s，实际时长列合计 ${secs}s" } else { Pass "合计时长与表一致（${x}s）" }
    } else { Fail '没有台词对账行或格式不对' }
    # 6. 口播里的数字必须有出处（上一阶段方案里出现过）
    if ($Ref -and (Test-Path $Ref)) {
        $refText = Get-Content $Ref -Raw
        if ($Ref2 -and (Test-Path $Ref2)) { $refText += "`r`n" + (Get-Content $Ref2 -Raw) }
        # "第10段"里的 10 是段号，不是数据，先剔掉，免得把编的数字蒙混过去
        $refText = [regex]::Replace($refText, '第\s*\d+\s*段', '')
        # 提纲行首的 "10. " 也只是序号，不是数据
        $refText = [regex]::Replace($refText, '(?m)^\s*\d+\.\s*', '')
        $claims = [regex]::Matches($t, '(?m)^\|\s*\d+\s*\|[^\n]*') | ForEach-Object { $_.Value }
        $bad = @()
        foreach ($line in $claims) {
            $shotNo = [int]([regex]::Match($line, '^\|\s*(\d+)\s*\|').Groups[1].Value)
            $cols = $line -split '\|'
            $spoken = if ($cols.Count -ge 7) { $cols[5] + ' ' + $cols[6] } else { '' }
            foreach ($num in [regex]::Matches($spoken, '\d+(\.\d+)?(?=[\s万亿%+秒天个块年人镜道条门])')) {
                $v = $num.Value
                if ([double]$v -eq $shotNo) { continue }   # 镜号不是数据
                $found = $refText -match [regex]::Escape($v)
                if (-not $found -and $v -match '^\d{1,2}$') {
                    # 上游写"九十天"，口播写"90 天"，换算成中文再比一次
                    if ($refText -match [regex]::Escape((To-CnNum ([int]$v)))) { $found = $true }
                }
                if (-not $found) { $bad += "$v（第 $shotNo 镜）" }
            }
        }
        if ($bad.Count -gt 0) { Fail ("口播里有上一阶段没有的数字：" + (($bad | Select-Object -Unique) -join '、')) } else { Pass '口播数字都能在上游找到' }
        # 7. 口播里不许凭空长出来 CTA（评论区/扫码/领取等），上游没有就是编的
        $ctaWords = @('评论区','扣字','扣1','扫码','二维码','私信','主页','进群','加微','领取','点关注','点击链接')
        $fakeCta = @()
        $rowsSpoken = [regex]::Matches($t, '(?m)^\|\s*\d+\s*\|[^\n]*')
        foreach ($line in $rowsSpoken) {
            $cols2 = $line.Value -split '\|'
            $spoken2 = if ($cols2.Count -ge 7) { $cols2[5] } else { '' }
            foreach ($w in $ctaWords) {
                if ($spoken2 -match [regex]::Escape($w) -and $refText -notmatch [regex]::Escape($w)) { $fakeCta += "$w（第 $([regex]::Match($line.Value,'^\|\s*(\d+)\s*\|').Groups[1].Value) 镜）" }
            }
        }
        if ($fakeCta.Count -gt 0) { Fail ("口播出现上游没有的导流动作：" + (($fakeCta | Select-Object -Unique) -join '、')) } else { Pass '口播没有凭空新增的导流动作' }
        # 8. 第一镜必须是钩子：短视频前 3 秒不抛钩子，后面全白拍
        $hookM = [regex]::Match($refText, '钩子原句[：:]\s*([^\r\n]+)')
        if ($hookM.Success) {
            $hookN = [regex]::Replace($hookM.Groups[1].Value, '[^\p{L}\p{N}]', '').ToLower()
            $firstRow = [regex]::Match($t, '(?m)^\|\s*1\s*\|[^\r\n]*')
            if ($firstRow.Success) {
                $fc = $firstRow.Value -split '\|'
                $firstSpoken = if ($fc.Count -ge 7) { [regex]::Replace($fc[5], '[^\p{L}\p{N}]', '').ToLower() } else { '' }
                $head = if ($hookN.Length -ge 10) { $hookN.Substring(0, 10) } else { $hookN }
                if ($firstSpoken -notmatch [regex]::Escape($head)) { Fail '第一镜没有用上游钩子句（前 3 秒抓不住人）' } else { Pass '第一镜用了钩子句' }
            }
        }
        # 9. 总时长要和上游策划的预估对得上（偏差 ≤ 50%）：别把 60 秒的策划压成 20 秒，节奏和内容都会走样
        $estM = [regex]::Match($refText, '预估时长[^\d]{0,12}(\d+(?:\.\d+)?)\s*秒')
        if ($estM.Success) {
            $est = [double]$estM.Groups[1].Value
            $diff = [math]::Abs($secs - $est)
            if ($est -le 0) { Fail '上游预估时长无效（≤0 秒）' }
            elseif ($diff -gt 0.5 * $est) { Fail ("总时长 ${secs}s 与上游预估 ${est}s 偏差 $([math]::Round($diff / $est * 100))%（要求 ≤50%）") }
            else { Pass ("总时长 ${secs}s 与上游预估 ${est}s 偏差 $([math]::Round($diff / $est * 100))%") }
        }
    }
}

function Check-FengMian([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    $need = @('主标题','副标题','构图','配色','字体','位置')
    $missing = @($need | Where-Object { $t -notmatch [regex]::Escape($_) })
    if ($missing.Count -gt 0) { Fail ("缺要素：" + ($missing -join '、')) } else { Pass '封面六要素齐全' }
    if ($t -notmatch 'FDE') { Fail '没有出现 FDE（品牌词必须大写出现）' } else { Pass 'FDE 已出现' }
    $title = ($t -split "`n" | Where-Object { $_ -match '主标题' } | Select-Object -First 1)
    if ($title -and $title.Length -gt 40) { Fail "主标题过长（$($title.Length) 字），封面放不下" } else { Pass '主标题长度合理' }
    # 标题不许用"抢/白捡/免费/稳赚"这类诱导词，封面是承诺位
    $titleText = if ($title -match '[:：]\s*(.*)$') { $Matches[1] } else { '' }
    if ($titleText -match '白捡|抢|免费|稳赚|月入|第一|最|保证|零门槛') { Fail "主标题用了诱导/承诺词：$titleText" } else { Pass '主标题没有诱导词' }
}

function Check-JianJi([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    $need = @('素材顺序','字幕规范','包装要点','需要补拍的镜头','成片交付规格')
    $missing = @($need | Where-Object { $t -notmatch ('##\s*' + [regex]::Escape($_)) })
    if ($missing.Count -gt 0) { Fail ("缺段落标题：" + ($missing -join '、')) } else { Pass '五段标题齐全' }
    # 待补过多说明没干活；字幕/交付字段不许写待补
    $daiCount = ([regex]::Matches($t, '待补')).Count
    if ($daiCount -gt 3) { Fail "全文『待补』$daiCount 处，明显没干活" } else { Pass "待补数量可控（$daiCount 处）" }
    if ($t -match '(字体|颜色|字号|位置|描边|格式|分辨率|帧率|时长上限|命名规则)\s*[:：]\s*待补') { Fail '字幕或交付字段直接写待补' } else { Pass '字幕/交付字段给了具体值' }
    if ($t -match '请回复|需要我|要不要|请选择|1️⃣|2️⃣') { Fail '结尾在反问/要用户选，不是成品' } else { Pass '没有反问句' }
    if ($t -match '```') { Fail '正文带代码围栏，是把原文/上一段抄进来了' } else { Pass '没有代码围栏' }
    # 不能整段敷衍：除"补拍"外，其它段不能只有一句"待补"
    $sections = [regex]::Split($t, '(?m)^##\s*') | Where-Object { $_.Trim() }
    $empty = 0
    foreach ($s in $sections) {
        $name = ($s -split "`r?`n")[0].Trim()
        $bodyText = (($s -split "`r?`n") | Select-Object -Skip 1) -join ' '
        if ($name -notmatch '补拍' -and $bodyText.Trim() -match '^[-*]?\s*待补\s*$') { $empty++ }
    }
    if ($empty -ge 1) { Fail "$empty 段正文只有『待补』，等于没干活" } else { Pass '各段都有实质内容' }
    # 字幕五项、交付四项必须给具体值
    $sub = @('字体','颜色','字号','位置','描边')
    $missSub = @($sub | Where-Object { $t -notmatch [regex]::Escape($_) })
    if ($missSub.Count -gt 0) { Fail ("字幕规范缺：" + ($missSub -join '、')) } else { Pass '字幕五项齐全' }
    $del = @('MP4','1080','30fps','命名')
    $missDel = @($del | Where-Object { $t -notmatch [regex]::Escape($_) })
    if ($missDel.Count -gt 0) { Fail ("交付规格缺：" + ($missDel -join '、')) } else { Pass '交付规格四项齐全' }
    if ($t -match '[^\s]+\.md') {
        $refs = [regex]::Matches($t, '([\w\-]+\.md)') | ForEach-Object { $_.Groups[1].Value } | Select-Object -Unique
        $dir = Split-Path -Parent $file
        $bad = @($refs | Where-Object { -not (Test-Path (Join-Path $dir $_)) })
        if ($bad.Count -gt 0) { Fail ("引用了不存在的文件：" + ($bad -join '、')) } else { Pass '引用的文件都存在' }
    }
    # 素材顺序必须跟 04 分镜表对得上：镜数一致、镜号连续
    if ($Ref -and (Test-Path $Ref)) {
        $refText = Get-Content $Ref -Raw
        $refShots = @([regex]::Matches($refText, '(?m)^\|\s*(\d{1,2})\s*\|') | ForEach-Object { [int]$_.Groups[1].Value } | Select-Object -Unique)
        $myShots = @([regex]::Matches($t, '第\s*(\d{1,2})\s*镜') | ForEach-Object { [int]$_.Groups[1].Value } | Select-Object -Unique)
        if ($refShots.Count -gt 0) {
            if ($myShots.Count -ne $refShots.Count) { Fail ("素材顺序镜数与分镜表不符：表 $($refShots.Count) 镜，清单 $($myShots.Count) 镜") }
            else { Pass ("素材顺序与分镜表一致（$($refShots.Count) 镜）") }
            $maxRef = ($refShots | Measure-Object -Maximum).Maximum
            $over = @($myShots | Where-Object { $_ -gt $maxRef })
            if ($over.Count -gt 0) { Fail ("出现分镜表里没有的镜号：" + ($over -join '、')) } else { Pass '镜号没有越界' }
        }
        # 时长上限必须放得下分镜总时长
        $durs = @([regex]::Matches($refText, '(?m)^\|\s*\d{1,2}\s*\|.*?\|\s*(\d{1,2})\s*\|') | ForEach-Object { [int]$_.Groups[1].Value })
        if ($durs.Count -gt 0) {
            $total = ($durs | Measure-Object -Sum).Sum
            if ($t -match '时长上限\s*[:：]\s*(\d{1,3})\s*秒') {
                $cap = [int]$Matches[1]
                if ($cap -lt $total) { Fail ("时长上限 $cap 秒，放不下分镜总时长 $total 秒") } else { Pass "时长上限 $cap 秒 ≥ 分镜总时长 $total 秒" }
            } else { Fail '交付规格没写时长上限（秒）' }
        }
    }
}

function Check-FaBu([string]$file) {
    $t = Read-Text $file
    if (-not $t) { Fail "文件不存在：$file"; return }
    # 五段标题必须一字不差、按顺序出现
    $heads = @('## 标题与封面文案','## 话题标签','## @ 规则','## 平台与时间窗','## 合规检查')
    $pos = -1; $orderOk = $true
    foreach ($h in $heads) {
        $idx = $t.IndexOf($h)
        if ($idx -lt 0) { Fail "缺段落标题：$h"; $orderOk = $false }
        elseif ($idx -lt $pos) { Fail "段落顺序错：$h 出现在前面"; $orderOk = $false }
        else { $pos = $idx }
    }
    if ($orderOk) { Pass '五段标题齐全且顺序正确' }
    if ($t.Length -lt 400) { Fail "正文只有 $($t.Length) 字节，发布计划不可能这么短" } else { Pass "正文 $($t.Length) 字节" }
    # 标题同样不许用诱导/承诺词（它继承 05 的封面文案）
    $titleBlock = [regex]::Match($t, '## 标题与封面文案([\s\S]*?)## 话题标签')
    if ($titleBlock.Success) {
        $badTitles = @()
        foreach ($line in ($titleBlock.Groups[1].Value -split "`r?`n")) {
            if ($line -match '^\s*-\s*(.+?)（') {
                $v = $Matches[1]
                if ($v -match '白捡|抢|免费|稳赚|月入|第一|最|保证|零门槛') { $badTitles += $v }
            }
        }
        if ($badTitles.Count -gt 0) { Fail ("标题用了诱导/承诺词：" + ($badTitles -join '、')) } else { Pass '标题没有诱导词' }
    }
    if ($t -match '已创建|已发布|已上传|已同步') { Fail '声称已执行发布动作（未获人工批准不许）' } else { Pass '没有声称已发布' }
    # 日期与星期必须对得上（模型经常写"12月15日 周四"，其实是周二）
    $dateChecks = @(
        @{ re = '(20\d{2})-(\d{2})-(\d{2})\s*((?:周|星期)[一二三四五六日天])'; y = 1; m = 2; d = 3; w = 4 },
        @{ re = '(20\d{2})年(\d{1,2})月(\d{1,2})日（?((?:周|星期)[一二三四五六日天])'; y = 1; m = 2; d = 3; w = 4 }
    )
    foreach ($dc in $dateChecks) {
        $m = [regex]::Match($t, $dc.re)
        if (-not $m.Success) { continue }
        try {
            $y = [int]$m.Groups[$dc.y].Value; $mo = [int]$m.Groups[$dc.m].Value; $da = [int]$m.Groups[$dc.d].Value
            $d = Get-Date -Year $y -Month $mo -Day $da
            $wd = $m.Groups[$dc.w].Value
            $map = @{ '周一'='Monday'; '周二'='Tuesday'; '周三'='Wednesday'; '周四'='Thursday'; '周五'='Friday'; '周六'='Saturday'; '周日'='Sunday'; '周天'='Sunday';
                      '星期一'='Monday'; '星期二'='Tuesday'; '星期三'='Wednesday'; '星期四'='Thursday'; '星期五'='Friday'; '星期六'='Saturday'; '星期日'='Sunday'; '星期天'='Sunday' }
            $claim = $map[$wd]
            if ($d.DayOfWeek.ToString() -ne $claim) { Fail ("日期与星期不符：" + $m.Value + "，实际是 " + $d.DayOfWeek) } else { Pass ("日期星期一致：" + $m.Value) }
        } catch { Fail ("日期无法解析：" + $m.Value) }
        break
    }
    # 发布计划里不许有材料之外的百分比/提升数字（4B 最爱编"停留时长提升40%"）
    if ($t -match '\d+(\.\d+)?\s*%|\d+\s*倍') { Fail '发布计划里出现无来源的百分比/倍数（要写就写待采集）' } else { Pass '没有无来源百分比' }
    # "官方"这种背书只在反例里出现才算合规
    $endorse = @(($t -split "`r?`n") | Where-Object { $_ -match '官方|认证|权威' -and $_ -notmatch '禁止|❌|不许|不声称|不写|不用' })
    if ($endorse.Count -gt 0) { Fail "正文出现未证实的背书说法 $($endorse.Count) 处" } else { Pass '没有未证实的背书' }
}

$targets = @{ caiji = '01-caiji.md'; wenan = '02-wenan.md'; cehua = '03-cehua.md'; jiaoben = '04-jiaoben.md'; fengmain = '05-fengmain.md'; jianji = '06-jianji.md'; fabu = '07-fabu.md' }
$stages = if ($Stage -eq 'all') { @('caiji','wenan','cehua','jiaoben','fengmain','jianji','fabu') } else { @($Stage) }

foreach ($s in $stages) {
    $file = if (Test-Path $Path -PathType Container) { Join-Path $Path $targets[$s] } else { $Path }
    Write-Host ("[{0}] {1}" -f $s, $file)
    switch ($s) {
        'caiji'    { Check-Caiji $file }
        'wenan'    {
            $t = Read-Text $file
            if (-not $t) { Fail '文件不存在' } else {
                if ($t -notmatch '\| 段号 \| 原文摘句 \| 作用 \| 建议时长 \| 情绪/风险 \|') { Fail '表头不对或没表' } else { Pass '分段表表头正确' }
                $rows = ([regex]::Matches($t, '(?m)^\| *\d+ *\|')).Count
                if ($rows -lt 6) { Fail "表只有 $rows 行（要求 ≥6）" } else { Pass "表 $rows 行" }
                if ($t -notmatch '钩子判断') { Fail '缺"钩子判断"一行' } else { Pass '钩子判断在' }
                if ($t -notmatch '结构判断') { Fail '缺"结构判断"一行' } else { Pass '结构判断在' }
                if ($t.Length -lt 700) { Fail "正文只有 $($t.Length) 字节，拆解太薄" } else { Pass "正文 $($t.Length) 字节" }
                # 结尾必须覆盖：原稿最后 12 个字要在产出里出现，防止拆到一半就停
                if ($Ref -and (Test-Path $Ref)) {
                    $norm = { param($s) ($s -replace '[^\p{L}\p{N}]', '').ToLower() }
                    $refN = & $norm (Get-Content $Ref -Raw)
                    if ($refN.Length -ge 12) {
                        $tail = $refN.Substring($refN.Length - 12)
                        if ((& $norm $t) -notmatch [regex]::Escape($tail)) { Fail '结尾段没进表：原稿最后一句在产出里找不到' } else { Pass '结尾段已覆盖' }
                    }
                    # 逐段覆盖：每个自然段都要有对应行，不能只拆前几段就跳结论
                    $paras = (Get-Content $Ref -Raw) -split "`r?`n" | Where-Object { $_.Trim().Length -ge 20 -and $_ -notmatch '^\s*(#|>|-|\||！|【)' }
                    if ($paras.Count -ge 4) {
                        $outN = & $norm $t
                        $hit = 0
                        foreach ($p in $paras) {
                            $pn = & $norm $p
                            if ($pn.Length -ge 10) { $head = $pn.Substring(0, 10); if ($outN.Contains($head)) { $hit++ } }
                            elseif ($outN.Contains($pn)) { $hit++ }
                        }
                        $ratio = $hit / $paras.Count
                        if ($ratio -lt 0.9) { Fail ("只覆盖 $hit/$($paras.Count) 个自然段（要求 ≥90%），有整段被跳过") } else { Pass "自然段覆盖 $hit/$($paras.Count)" }
                    }
                }
            }
        }
        'cehua'    { Check-CeHua $file }
        'jiaoben'  { Check-JiaoBen $file }
        'fengmain' { Check-FengMian $file }
        'jianji'   { Check-JianJi $file }
        'fabu'     { Check-FaBu $file }
    }
}

Write-Host ''
if ($script:failed -gt 0) { Write-Host ("结果：FAIL（$script:failed 项）") -ForegroundColor Red; exit 1 }
Write-Host '结果：PASS' -ForegroundColor Green
exit 0
