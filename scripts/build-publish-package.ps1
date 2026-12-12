# 把 07 发布计划与 05/06 媒体产物收成一个可交付的发布包
# 产物：tasks/<任务号>/publish/（视频、封面、SRT、发布说明、manifest）+ FDE_<任务号>_publish.zip
param(
    [Parameter(Mandatory = $true)][string]$TaskDir,
    [string]$OutputDir = ''
)

$ErrorActionPreference = 'Stop'
$taskPath = (Resolve-Path -LiteralPath $TaskDir).Path
$taskId = Split-Path -Leaf $taskPath
$f07 = Join-Path $taskPath '07-fabu.md'
if (-not (Test-Path -LiteralPath $f07)) { throw "找不到 07 发布计划：$f07" }

$ffmpeg = 'D:\develop\ffmpeg\ffmpeg.exe'
if (-not (Test-Path -LiteralPath $ffmpeg)) {
    $cmd = Get-Command ffmpeg -ErrorAction SilentlyContinue
    if ($cmd) { $ffmpeg = $cmd.Source }
}

function Get-MediaSeconds([string]$path) {
    if (-not $ffmpeg -or -not (Test-Path -LiteralPath $path)) { return 0 }
    $err = (& $ffmpeg -hide_banner -i $path 2>&1 | Out-String)
    $m = [regex]::Match($err, 'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)')
    if (-not $m.Success) { return 0 }
    return [math]::Round(([double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value), 2)
}

$f05 = Join-Path $taskPath '05-fengmain.md'
$f05Text = if (Test-Path -LiteralPath $f05) { Get-Content -LiteralPath $f05 -Raw -Encoding UTF8 } else { '' }
$f07Text = Get-Content -LiteralPath $f07 -Raw -Encoding UTF8

$title = ''
$subtitle = ''
$m = [regex]::Match($f05Text, '主标题：([^\r\n]+)')
if ($m.Success) { $title = $m.Groups[1].Value.Trim() }
$m = [regex]::Match($f05Text, '副标题：([^\r\n]+)')
if ($m.Success) { $subtitle = $m.Groups[1].Value.Trim() }
if (-not $title) {
    $m = [regex]::Match($f07Text, '- ([^\r\n（]+)（[^\r\n]+）')
    if ($m.Success) { $title = $m.Groups[1].Value.Trim() }
}
if (-not $subtitle) {
    $m = [regex]::Match($f07Text, '副标题：([^\r\n]+)')
    if ($m.Success) { $subtitle = $m.Groups[1].Value.Trim() }
}

$tagMatches = [regex]::Matches($f07Text, '#[^\s#]+')
$hashtags = (@($tagMatches | ForEach-Object { $_.Value } | Select-Object -Unique) -join ' ')

$platform = ''
$m = [regex]::Match($f07Text, '平台：([^\r\n；]+)')
if ($m.Success) { $platform = $m.Groups[1].Value.Trim() }
$publishWindow = ''
$m = [regex]::Match($f07Text, '首发时间[：:]?\s*(\d{4}[^\r\n]+)')
if ($m.Success) { $publishWindow = $m.Groups[1].Value.Trim() }

$voiceSubbed = Join-Path $taskPath '06-storyboard-voice-subbed.mp4'
$voice = Join-Path $taskPath '06-storyboard-voice.mp4'
$silentSubbed = Join-Path $taskPath '06-storyboard-subbed.mp4'
$silent = Join-Path $taskPath '06-storyboard.mp4'
$preview = Join-Path $taskPath '06-preview.mp4'
if ((Test-Path -LiteralPath $voiceSubbed) -and (Get-Item -LiteralPath $voiceSubbed).Length -gt 0) {
    $video = $voiceSubbed; $videoKind = '中文旁白分镜动画（字幕烧录）'
} elseif ((Test-Path -LiteralPath $voice) -and (Get-Item -LiteralPath $voice).Length -gt 0) {
    $video = $voice; $videoKind = '中文旁白分镜动画'
} elseif ((Test-Path -LiteralPath $silentSubbed) -and (Get-Item -LiteralPath $silentSubbed).Length -gt 0) {
    $video = $silentSubbed; $videoKind = '静音分镜动画（字幕烧录）'
} elseif ((Test-Path -LiteralPath $silent) -and (Get-Item -LiteralPath $silent).Length -gt 0) {
    $video = $silent; $videoKind = '静音分镜动画'
} elseif ((Test-Path -LiteralPath $preview) -and (Get-Item -LiteralPath $preview).Length -gt 0) {
    $video = $preview; $videoKind = '封面动态预览'
} else {
    Write-Warning '没有可打包的视频（06-storyboard-voice-subbed.mp4 / 06-storyboard-voice.mp4 / 06-storyboard-subbed.mp4 / 06-storyboard.mp4 / 06-preview.mp4 均不存在），跳过发布包'
    return
}

$cover = Join-Path $taskPath '05-cover.png'
if (-not (Test-Path -LiteralPath $cover)) {
    Write-Warning "没有封面图：$cover，发布包不完整"
    return
}

$base = [IO.Path]::GetFileNameWithoutExtension($video)
$base = $base -replace '-subbed$', ''
$srt = Join-Path $taskPath ($base + '.srt')
if (-not (Test-Path -LiteralPath $srt)) {
    $srt = ''
    Write-Warning "没有字幕文件：$($base + '.srt')，包内不含 SRT"
}

$publishDir = if ($OutputDir) { $OutputDir } else { Join-Path $taskPath 'publish' }
if (Test-Path -LiteralPath $publishDir) { Remove-Item -LiteralPath $publishDir -Recurse -Force }
New-Item -ItemType Directory -Path $publishDir -Force | Out-Null

Copy-Item -LiteralPath $cover -Destination (Join-Path $publishDir 'cover.png') -Force
Copy-Item -LiteralPath $video -Destination (Join-Path $publishDir 'video.mp4') -Force
Copy-Item -LiteralPath $f07 -Destination (Join-Path $publishDir '发布计划.md') -Force
if ($srt) { Copy-Item -LiteralPath $srt -Destination (Join-Path $publishDir 'subtitles.srt') -Force }

$videoSeconds = Get-MediaSeconds $video
$videoBytes = (Get-Item -LiteralPath $video).Length
$zip = Join-Path $taskPath ("FDE_{0}_publish.zip" -f $taskId)

$manifest = [ordered]@{
    task_id        = $taskId
    generated_at   = (Get-Date -Format 'yyyy-MM-dd HH:mm:ss')
    title          = $title
    subtitle       = $subtitle
    hashtags       = $hashtags
    platform       = $platform
    publish_window = $publishWindow
    video          = 'video.mp4'
    video_kind     = $videoKind
    video_seconds  = $videoSeconds
    cover          = 'cover.png'
    subtitles      = if ($srt) { 'subtitles.srt' } else { '' }
    duration       = ('{0:N2} 秒' -f $videoSeconds)
    package_zip    = (Split-Path -Leaf $zip)
    note           = '当前视频是信息卡分镜动画，不是实拍成片；发布前需替换/补拍素材并核对字幕与合规项'
}
$manifestPath = Join-Path $publishDir 'manifest.json'
[IO.File]::WriteAllText($manifestPath, ($manifest | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))

$readme = @"
FDE 发布包 · $taskId
生成时间：$($manifest.generated_at)

标题：$title
副标题：$subtitle
标签：$hashtags
平台：$platform
发布窗口：$publishWindow
视频：video.mp4（$videoKind，$($manifest.duration)，$([math]::Round($videoBytes / 1MB, 2)) MB）
字幕：$(if ($srt) { 'subtitles.srt' } else { '无' })

文件：
- video.mp4：成片/预览视频
- cover.png：1080x1920 封面
- subtitles.srt：平台字幕（如有）
- 发布计划.md：07 发布专员的完整计划
- manifest.json：机器可读的发布元数据

发布前人工核对：
1. 当前是分镜动画预览，不是实拍成片；需要按 06 剪辑清单补拍或用实拍素材替换。
2. 封面主标题、视频口播、字幕三者一致；字幕无错字。
3. 逐条核对 07-fabu.md 的合规项：绝对化用语、收益承诺、未授权案例、无出处数字。
4. 不 @ 个人或第三方账号；课程咨询统一私信话术，不在评论区报价。
"@
[IO.File]::WriteAllText((Join-Path $publishDir '发布说明.txt'), $readme, (New-Object System.Text.UTF8Encoding($false)))

if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip -Force }
Compress-Archive -Path (Join-Path $publishDir '*') -DestinationPath $zip -CompressionLevel Optimal

$zipBytes = (Get-Item -LiteralPath $zip).Length
Write-Host ("发布包 {0}（{1:N1} KB，视频 {2:N1} 秒，{3}）" -f $zip, ($zipBytes / 1KB), $videoSeconds, $videoKind)
Write-Host ("发布包目录 {0}" -f $publishDir)
