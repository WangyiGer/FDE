# build-dashboard.ps1 — 把运行记录和产出正文灌进模板，生成单文件看板
# 用法： pwsh -File "D:\FDE-data\root\scripts\build-dashboard.ps1"
# 产物： D:\FDE-data\root\dashboard\index.html（file:// 直接双击可用，不依赖 fetch）

param(
    [string]$Root = ''
)

$ErrorActionPreference = 'Stop'
if (-not $Root) { $Root = Split-Path $PSScriptRoot -Parent }
$tmpl = Join-Path $Root 'dashboard\template.html'
$outFile = Join-Path $Root 'dashboard\index.html'
$runsFile = Join-Path $Root 'data\runs.jsonl'

if (-not (Test-Path $tmpl)) { throw "模板不存在：$tmpl" }

# ---------- 运行记录 ----------
$runs = @()
if (Test-Path $runsFile) {
    foreach ($line in Get-Content $runsFile) {
        if (-not $line.Trim()) { continue }
        try { $runs += ($line | ConvertFrom-Json) } catch { }
    }
}
$runsJson = ConvertTo-Json -InputObject @($runs) -Depth 6 -Compress
if ($runsJson -eq 'null') { $runsJson = '[]' }

# ---------- 产出正文（只嵌有记录的文件，单份截断到 6000 字防止看板过大） ----------
$artifacts = [ordered]@{}
foreach ($r in $runs) {
    $p = $r.path
    if (-not $p -or $artifacts.Contains($p)) { continue }
    if (Test-Path -LiteralPath $p) {
        $raw = Get-Content -LiteralPath $p -Raw -ErrorAction SilentlyContinue
        if ($null -eq $raw) { continue }
        if ($raw.Length -gt 6000) { $raw = $raw.Substring(0, 6000) + "`n…（已截断）" }
        $artifacts[$p] = $raw
    }
}
$artJson = ConvertTo-Json -InputObject $artifacts -Depth 4 -Compress
if ($artJson -eq 'null') { $artJson = '{}' }

# ---------- 元信息 ----------
$meta = [ordered]@{
    generatedAt = (Get-Date -Format 'yyyy-MM-dd HH:mm')
    footnote    = '数据来自 data/runs.jsonl；评分请用 scripts/rate-run.ps1，改完记录后重跑 scripts/build-dashboard.ps1 刷新本页。'
    team        = @(
        @{ id = 'main';       role = 'AI 运营总监' },
        @{ id = 'ai-caiji';   role = '爆款采集员' },
        @{ id = 'ai-wenan';   role = '文案分析师' },
        @{ id = 'ai-cehua';   role = '内容策划师' },
        @{ id = 'ai-jiaoben'; role = '脚本设计师' },
        @{ id = 'ai-fengmain';role = '封面设计师' },
        @{ id = 'ai-jianji';  role = '视频剪辑师' },
        @{ id = 'ai-fabu';    role = '发布专员' },
        @{ id = 'ai-baobiao'; role = '数据分析师' }
    )
}
$metaJson = ConvertTo-Json -InputObject $meta -Depth 5 -Compress

# ---------- 注入 ----------
$html = Get-Content -LiteralPath $tmpl -Raw
$html = $html.Replace('__RUNS_JSON__', $runsJson).Replace('__ARTIFACTS_JSON__', $artJson).Replace('__META_JSON__', $metaJson)

[IO.File]::WriteAllText($outFile, $html, (New-Object System.Text.UTF8Encoding($false)))
Write-Host ("看板已生成：{0}（{1} 条记录，{2} 份产出，{3} KB）" -f $outFile, $runs.Count, $artifacts.Count, [math]::Round((Get-Item $outFile).Length / 1KB, 1))
