# render-cover.ps1 — 把 05 封面方案渲染成 1080x1920 PNG（离屏 System.Drawing，不弹窗）
# 用法： pwsh -NoProfile -File .\scripts\render-cover.ps1 -Artifact .\tasks\<id>\05-fengmain.md [-Output .\tasks\<id>\05-cover.png]
# 读取字段：主标题、副标题、配色（主色/背景色）；缺失时用品牌默认色

param(
    [Parameter(Mandatory = $true)][string]$Artifact,
    [string]$Output,
    [int]$Width = 1080,
    [int]$Height = 1920
)

Add-Type -AssemblyName System.Drawing

function Get-Field([string]$text, [string]$name) {
    $m = [regex]::Match($text, "(?m)^\s*$name\s*[：:]\s*(.+?)\s*$")
    if ($m.Success) { return $m.Groups[1].Value.Trim() }
    return ''
}

function Get-Hex([string]$text, [string]$name, [string]$fallback) {
    $m = [regex]::Match($text, "$name\s*(#[0-9A-Fa-f]{6})")
    if ($m.Success) { return $m.Groups[1].Value }
    return $fallback
}

function Wrap-Text([string]$text, $font, $graphics, [single]$maxWidth) {
    $lines = @(); $line = ''
    foreach ($ch in $text.ToCharArray()) {
        $test = $line + $ch
        if ($graphics.MeasureString($test, $font).Width -gt $maxWidth -and $line.Length -gt 0) {
            $lines += $line; $line = [string]$ch
        } else { $line = $test }
    }
    if ($line.Length -gt 0) { $lines += $line }
    return $lines
}

$artifactPath = (Resolve-Path -LiteralPath $Artifact).Path
$text = Get-Content -LiteralPath $artifactPath -Raw -Encoding UTF8
$title = Get-Field $text '主标题'
$subtitle = Get-Field $text '副标题'
if (-not $title) { throw "05 artifact has no 主标题: $artifactPath" }
if (-not $subtitle) { $subtitle = 'FDE 交付工程师' }

$accentHex = Get-Hex $text '主色' '#F5C451'
$bgHex = Get-Hex $text '背景色' '#0B1220'
$bg = [System.Drawing.ColorTranslator]::FromHtml($bgHex)
$bg2 = [System.Drawing.Color]::FromArgb(255, [math]::Min(255, $bg.R + 10), [math]::Min(255, $bg.G + 14), [math]::Min(255, $bg.B + 22))
$accent = [System.Drawing.ColorTranslator]::FromHtml($accentHex)

if (-not $Output) { $Output = Join-Path (Split-Path $artifactPath -Parent) '05-cover.png' }
$outFull = [IO.Path]::GetFullPath($Output)
if (-not (Test-Path (Split-Path $outFull -Parent))) { New-Item -ItemType Directory (Split-Path $outFull -Parent) -Force | Out-Null }

$bmp = New-Object System.Drawing.Bitmap($Width, $Height)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
$g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit

try {
    $rect = New-Object System.Drawing.Rectangle(0, 0, $Width, $Height)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $bg, $bg2, 90.0)
    $g.FillRectangle($grad, $rect)
    $grad.Dispose()

    # 左侧强调竖线
    $accentPen = New-Object System.Drawing.Pen($accent, 10)
    $g.DrawLine($accentPen, 88, 1120, 88, 1560)
    $accentPen.Dispose()

    # 顶部品牌标签
    $smallFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 34, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $accentBrush = New-Object System.Drawing.SolidBrush($accent)
    $g.DrawString('FDE · 短视频获客', $smallFont, $accentBrush, 90, 90)

    # 主标题（左下，优先整行；放不下再按宽度换行）
    $titleFontSize = 104
    $titleFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $titleFontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    while ($g.MeasureString($title, $titleFont).Width -gt 860 -and $titleFontSize -gt 68) {
        $titleFont.Dispose()
        $titleFontSize -= 4
        $titleFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $titleFontSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
    }
    $titleBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
    $titleLines = if ($g.MeasureString($title, $titleFont).Width -le 860) { @($title) } else { Wrap-Text $title $titleFont $g 860 }
    $lineHeight = [math]::Round($titleFontSize * 1.28)
    $titleTop = 1120 - (($titleLines.Count - 1) * $lineHeight)
    $y = $titleTop
    foreach ($line in $titleLines) {
        $g.DrawString($line, $titleFont, $titleBrush, 128, $y)
        $y += $lineHeight
    }

    # 副标题
    $subFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 46, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $subBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 255, 255, 255))
    $subLines = Wrap-Text $subtitle $subFont $g 820
    $sy = $y + 28
    foreach ($line in $subLines) {
        $g.DrawString($line, $subFont, $subBrush, 130, $sy)
        $sy += 64
    }

    # 底部信息条
    $footFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 28, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
    $footBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(150, 255, 255, 255))
    $g.DrawString('FDE 交付工程师 · 岗位能力拆解', $footFont, $footBrush, 90, 1780)

    $bmp.Save($outFull, [System.Drawing.Imaging.ImageFormat]::Png)
    Write-Host ("cover: {0} ({1}x{2}, {3:N1} KB)" -f $outFull, $Width, $Height, ((Get-Item $outFull).Length / 1KB))
} finally {
    $g.Dispose()
    $bmp.Dispose()
}
