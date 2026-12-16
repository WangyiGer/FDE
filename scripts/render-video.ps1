# render-video.ps1 — 用 05 封面图生成 06 竖版动态预览片（1080x1920 MP4）
#
# 用法：
#   pwsh -File "D:\WangyiGer\FDE\scripts\render-video.ps1" -Cover "D:\WangyiGer\FDE\tasks\<任务号>\05-cover.png"
#   pwsh -File "...\render-video.ps1" -Cover ... -Seconds 12 -Output ...\06-preview.mp4
#
# 说明：
#   - 只做“封面缓慢推近 + 淡入淡出”的动态预览，不是完整成片；完整剪辑仍需 06 的分镜素材。
#   - ffmpeg 路径来自 scripts\fde.config.json（tools.ffmpeg），找不到时回退 PATH 里的 ffmpeg。
#   - 无背景音乐时用 anullsrc 生成静音轨，保证 MP4 有音轨、平台可正常识别。

param(
    [Parameter(Mandatory = $true)][string]$Cover,
    [string]$Output = '',
    [int]$Seconds = 8,
    [int]$Fps = 30,
    [string]$Ffmpeg = ''
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'fde-env.ps1')
if (-not $Ffmpeg) { $Ffmpeg = [string](Resolve-FdeTool ffmpeg) }

if (-not (Test-Path -LiteralPath $Cover)) { throw "封面图不存在：$Cover" }
if ($Seconds -lt 3 -or $Seconds -gt 30) { throw "Seconds 必须在 3-30 之间" }
if ($Fps -notin @(24, 25, 30)) { throw 'Fps 只支持 24/25/30' }

if (-not $Output) {
    $Output = Join-Path (Split-Path -Parent $Cover) '06-preview.mp4'
}

if (-not $Ffmpeg -or -not (Test-Path -LiteralPath $Ffmpeg)) {
    throw '找不到 ffmpeg：检查 scripts\fde.config.json 的 tools.ffmpeg 或把 ffmpeg 加入 PATH'
}

$fps = $Fps
$frames = $Seconds * $fps
$zoomMax = 1.12
$rate = ($zoomMax - 1) / $frames

# 先放大到 1350x2400 再 zoompan，避免直接从 1080x1920 推近产生抖动
$vf = "scale=1350:2400,zoompan=z='min(zoom+$rate,$zoomMax)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${frames}:s=1080x1920:fps=$fps,fade=t=in:st=0:d=0.8,fade=t=out:st=$($Seconds - 0.8):d=0.8,format=yuv420p[v]"

$ffArgs = @(
    '-y',
    '-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000',
    '-i', $Cover,
    '-filter_complex', $vf,
    '-map', '[v]', '-map', '0:a',
    '-t', "$Seconds", '-r', "$fps",
    '-c:v', 'libx264', '-preset', 'medium', '-crf', '20',
    '-c:a', 'aac', '-b:a', '128k',
    '-movflags', '+faststart',
    $Output
)

& $Ffmpeg -hide_banner -loglevel error @ffArgs
if ($LASTEXITCODE -ne 0) { throw "ffmpeg 退出码 $LASTEXITCODE" }

$item = Get-Item -LiteralPath $Output
Write-Host ("预览片 {0}（{1:N1} MB，{2} 秒）" -f $item.FullName, ($item.Length / 1MB), $Seconds)
