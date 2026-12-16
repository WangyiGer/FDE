# render-storyboard.ps1 — 用 04 分镜表生成 06 分镜动画预览片（1080x1920 MP4）
#
# 用法：
#   pwsh -File "D:\WangyiGer\FDE\scripts\render-storyboard.ps1" -TaskDir "D:\WangyiGer\FDE\tasks\<任务号>"
#   pwsh -File "...\render-storyboard.ps1" -TaskDir ... -Output ...\06-storyboard.mp4 -KeepFrames
#
# 说明：
#   - 解析 04-jiaoben.md 的七列表格（镜号/景别/画面/动作/口播/字幕/时长），每镜生成一张信息卡；
#   - 片头用 05-cover.png（没有就用纯色标题卡），按每镜时长拼接成 animatic（分镜动画），不是实拍成片；
#   - 依赖 ffmpeg：路径来自 scripts\fde.config.json（tools.ffmpeg），找不到回退 PATH；
#   - 临时帧放在 %TEMP%，默认生成后删除，不往项目里留垃圾。

param(
    [Parameter(Mandatory = $true)][string]$TaskDir,
    [string]$Output = '',
    [string]$Ffmpeg = '',
    [switch]$Narrate,
    [switch]$NoFitNarration,
    [string]$Voice = 'Microsoft Huihui Desktop',
    [int]$Rate = 6,
    [int]$Volume = 100,
    [string]$MediaDir = '',
    [switch]$ForceCards,
    [switch]$BurnSubtitles,
    [int]$Fps = 30,
    [switch]$KeepFrames
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
. (Join-Path $PSScriptRoot 'fde-env.ps1')
if (-not $Ffmpeg) { $Ffmpeg = [string](Resolve-FdeTool ffmpeg) }

$taskPath = (Resolve-Path -LiteralPath $TaskDir).Path
if ($Fps -notin @(24, 25, 30)) { throw 'Fps 只支持 24/25/30' }
$j04 = Join-Path $taskPath '04-jiaoben.md'
$cover = Join-Path $taskPath '05-cover.png'
if (-not (Test-Path -LiteralPath $j04)) { throw "找不到 04 分镜表：$j04" }
if (-not $Output) {
    $Output = Join-Path $taskPath $(if ($Narrate) { '06-storyboard-voice.mp4' } else { '06-storyboard.mp4' })
}

if (-not $Ffmpeg -or -not (Test-Path -LiteralPath $Ffmpeg)) {
    throw '找不到 ffmpeg：检查 scripts\fde.config.json 的 tools.ffmpeg 或把 ffmpeg 加入 PATH'
}

$synth = $null
if ($Narrate) {
    Add-Type -AssemblyName System.Speech
    $synth = New-Object System.Speech.Synthesis.SpeechSynthesizer
    $voices = @($synth.GetInstalledVoices() | Where-Object { $_.Enabled } | ForEach-Object { $_.VoiceInfo.Name })
    if ($voices -notcontains $Voice) {
        $synth.Dispose()
        throw ("找不到语音 {0}；可用：{1}" -f $Voice, ($voices -join '、'))
    }
    $synth.SelectVoice($Voice)
    $synth.Rate = $Rate
    $synth.Volume = $Volume
    Write-Host ("旁白音色：{0}，Rate={1}" -f $Voice, $Rate)
}

$W = 1080; $H = 1920
$accent = [System.Drawing.ColorTranslator]::FromHtml('#F5C451')
$bg = [System.Drawing.ColorTranslator]::FromHtml('#0B1220')
$bg2 = [System.Drawing.Color]::FromArgb(255, 18, 28, 46)
$muted = [System.Drawing.Color]::FromArgb(190, 255, 255, 255)
$faint = [System.Drawing.Color]::FromArgb(120, 255, 255, 255)
$mutedBrush = New-Object System.Drawing.SolidBrush($muted)
$faintBrush = New-Object System.Drawing.SolidBrush($faint)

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

function Get-WavDuration([string]$path, [string]$ffmpeg) {
    $err = (& $ffmpeg -hide_banner -i $path 2>&1 | Out-String)
    $m = [regex]::Match($err, 'Duration:\s*(\d+):(\d+):(\d+(?:\.\d+)?)')
    if ($m.Success) {
        return ([double]$m.Groups[1].Value * 3600 + [double]$m.Groups[2].Value * 60 + [double]$m.Groups[3].Value)
    }
    return 0
}

function Get-AtempoChain([double]$speed) {
    if ($speed -le 1.001) { return '' }
    $parts = @()
    while ($speed -gt 2.0) {
        $parts += 'atempo=2.0'
        $speed = $speed / 2.0
    }
    $parts += ('atempo={0:0.###}' -f $speed)
    return ($parts -join ',')
}

function ConvertTo-SrtTime([double]$seconds) {
    $ms = [int][math]::Round($seconds * 1000)
    $h = [int][math]::Floor($ms / 3600000)
    $ms = $ms % 3600000
    $m = [int][math]::Floor($ms / 60000)
    $ms = $ms % 60000
    $s = [int][math]::Floor($ms / 1000)
    $ms = $ms % 1000
    return ("{0:D2}:{1:D2}:{2:D2},{3:D3}" -f $h, $m, $s, $ms)
}

function New-VideoSegment([string]$source, [double]$seconds, [string]$out, [string]$ffmpeg, [int]$fps, [switch]$Still) {
    $dur = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.###}', $seconds)
    $vf = "scale=1080:1920:force_original_aspect_ratio=increase,crop=1080:1920,setsar=1,fps=$fps"
    $ffArgs = @('-y', '-hide_banner', '-loglevel', 'error')
    if ($Still) { $ffArgs += @('-loop', '1', '-i', $source, '-t', $dur) }
    else { $ffArgs += @('-stream_loop', '-1', '-i', $source, '-t', $dur) }
    $ffArgs += @('-vf', $vf, '-an', '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', $out)
    & $ffmpeg @ffArgs
    if ($LASTEXITCODE -ne 0) { throw "片段编码失败：$source" }
}

function New-TitleSegment([string]$source, [double]$seconds, [string]$out, [string]$ffmpeg, [int]$fps) {
    $dur = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.###}', $seconds)
    $frames = [int][math]::Round($seconds * $fps)
    $zoomMax = 1.06
    $rate = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.####}', (($zoomMax - 1) / $frames))
    $fadeOut = [string]::Format([Globalization.CultureInfo]::InvariantCulture, '{0:0.###}', ($seconds - 0.4))
    $vf = "scale=1350:2400:force_original_aspect_ratio=increase,crop=1350:2400,zoompan=z='min(zoom+$rate,$zoomMax)':x='iw/2-(iw/zoom/2)':y='ih/2-(ih/zoom/2)':d=${frames}:s=1080x1920:fps=$fps,fade=t=in:st=0:d=0.4,fade=t=out:st=$fadeOut:d=0.4,format=yuv420p"
    & $ffmpeg -y -hide_banner -loglevel error -i $source -vf $vf -t $dur -frames:v $frames -r "$fps" -an -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p -movflags '+faststart' $out
    if ($LASTEXITCODE -ne 0) { throw "片头编码失败：$source" }
}

function Find-ShotClip([string]$dir, [int]$no) {
    $exts = @('.mp4', '.mov', '.m4v', '.mkv', '.webm')
    $names = @(('SN-{0:D2}' -f $no), ('shot-{0:D2}' -f $no), ('{0:D2}' -f $no), ([string]$no))
    foreach ($name in $names) {
        foreach ($ext in $exts) {
            $path = Join-Path $dir ($name + $ext)
            if (Test-Path -LiteralPath $path) { return $path }
        }
    }
    return ''
}

function New-BaseCanvas {
    $bmp = New-Object System.Drawing.Bitmap($W, $H)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $rect = New-Object System.Drawing.Rectangle(0, 0, $W, $H)
    $grad = New-Object System.Drawing.Drawing2D.LinearGradientBrush($rect, $bg, $bg2, 90.0)
    $g.FillRectangle($grad, $rect)
    $grad.Dispose()
    return @{ Bitmap = $bmp; Graphics = $g }
}

function New-ShotCard($shot, [int]$idx, [int]$count, [string]$path) {
    $canvas = New-BaseCanvas
    $bmp = $canvas.Bitmap; $g = $canvas.Graphics
    try {
        $brandFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 30, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $goldBrush = New-Object System.Drawing.SolidBrush($accent)
        $g.DrawString('FDE · 分镜动画预览', $brandFont, $goldBrush, 84, 80)

        $snFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 60, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $whiteBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::White)
        $g.DrawString(("SN {0:D2} / {1:D2}" -f $idx, $count), $snFont, $whiteBrush, 80, 140)

        $sceneFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 34, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString($shot.Scene, $sceneFont, $goldBrush, 700, 168)

        $pen = New-Object System.Drawing.Pen($accent, 8)
        $g.DrawLine($pen, 84, 250, 300, 250)
        $pen.Dispose()

        # 画面描述
        $labelFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 30, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString('画面', $labelFont, $goldBrush, 84, 300)

        $visualSize = 52
        $visualFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $visualSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $visualLines = Wrap-Text $shot.Visual $visualFont $g 900
        while ($visualLines.Count -gt 5 -and $visualSize -gt 36) {
            $visualFont.Dispose(); $visualSize -= 4
            $visualFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $visualSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            $visualLines = Wrap-Text $shot.Visual $visualFont $g 900
        }
        $y = 360
        foreach ($line in $visualLines) {
            $g.DrawString($line, $visualFont, $whiteBrush, 84, $y)
            $y += [math]::Round($visualSize * 1.4)
        }

        # 动作
        $actionFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 34, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString('动作', $labelFont, $goldBrush, 84, 780)
        $actionLines = Wrap-Text $shot.Action $actionFont $g 900
        $ay = 830
        foreach ($line in $actionLines) {
            $g.DrawString($line, $actionFont, $mutedBrush, 84, $ay)
            $ay += 48
        }

        # 字幕（最醒目的信息）
        $g.DrawString('字幕', $labelFont, $goldBrush, 84, 1000)
        $subSize = 64
        $subFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $subSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
        $subLines = Wrap-Text $shot.Subtitle $subFont $g 920
        while ($subLines.Count -gt 3 -and $subSize -gt 42) {
            $subFont.Dispose(); $subSize -= 4
            $subFont = New-Object System.Drawing.Font('Microsoft YaHei UI', $subSize, [System.Drawing.FontStyle]::Bold, [System.Drawing.GraphicsUnit]::Pixel)
            $subLines = Wrap-Text $shot.Subtitle $subFont $g 920
        }
        $sy = 1070
        foreach ($line in $subLines) {
            $g.DrawString($line, $subFont, $goldBrush, 84, $sy)
            $sy += [math]::Round($subSize * 1.35)
        }

        # 口播
        $narFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 28, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $g.DrawString('口播', $labelFont, $goldBrush, 84, 1370)
        $narLines = Wrap-Text $shot.Narration $narFont $g 900
        $ny = 1415
        foreach ($line in ($narLines | Select-Object -First 4)) {
            $g.DrawString($line, $narFont, $mutedBrush, 84, $ny)
            $ny += 40
        }

        # 底部时长与品牌
        $footFont = New-Object System.Drawing.Font('Microsoft YaHei UI', 26, [System.Drawing.FontStyle]::Regular, [System.Drawing.GraphicsUnit]::Pixel)
        $footSec = if ($shot.PSObject.Properties['RenderSeconds']) { $shot.RenderSeconds } else { $shot.Seconds }
        $g.DrawString(("时长 {0}s · FDE 交付工程师" -f $footSec), $footFont, $faintBrush, 84, 1790)

        $bmp.Save($path, [System.Drawing.Imaging.ImageFormat]::Png)
    } finally {
        $g.Dispose(); $bmp.Dispose()
    }
}

# 1. 解析 04 七列表格
$text = Get-Content -LiteralPath $j04 -Raw -Encoding UTF8
$shots = @()
foreach ($line in ($text -split "`r?`n")) {
    if ($line -notmatch '^\s*\|') { continue }
    $cells = @(($line.Trim().Trim('|') -split '\|') | ForEach-Object { $_.Trim() })
    if ($cells.Count -lt 7) { continue }
    if ($cells[0] -notmatch '^\d+$') { continue }
    $sec = 0.0
    $m = [regex]::Match($cells[6], '(\d+(?:\.\d+)?)')
    if ($m.Success) { $sec = [double]$m.Groups[1].Value }
    if ($sec -le 0) { continue }
    $shots += [pscustomobject]@{
        No = [int]$cells[0]; Scene = $cells[1]; Visual = $cells[2]; Action = $cells[3]
        Narration = $cells[4]; Subtitle = $cells[5]; Seconds = $sec
    }
}
if ($shots.Count -eq 0) { throw "04 分镜表没有解析到镜头行：$j04" }

# 2. 生成每镜卡片到临时目录
$framesDir = Join-Path $env:TEMP ("fde-storyboard-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $framesDir -Force | Out-Null
try {
    $i = 0
    foreach ($shot in $shots) {
        $i++
        $renderSec = [double]$shot.Seconds
        $shot | Add-Member -NotePropertyName RenderSeconds -NotePropertyValue $renderSec -Force
        if ($Narrate -and $shot.Narration.Trim()) {
            $wav = Join-Path $framesDir ("shot-{0:D2}.wav" -f $i)
            $synth.SetOutputToWaveFile($wav)
            $synth.Speak($shot.Narration)
            $synth.SetOutputToNull()
            $audioSec = Get-WavDuration $wav $Ffmpeg
            if ($audioSec -gt 0) {
                if (-not $NoFitNarration) {
                    $target = [math]::Max(1.0, [double]$shot.Seconds - 0.2)
                    $fitSpeed = 1.0
                    if ($audioSec -gt $target) {
                        $fitSpeed = $audioSec / $target
                        $chain = Get-AtempoChain $fitSpeed
                        $fitWav = Join-Path $framesDir ("shot-{0:D2}-fit.wav" -f $i)
                        & $Ffmpeg -y -hide_banner -loglevel error -i $wav -filter:a $chain -ar 48000 -ac 2 $fitWav
                        if ($LASTEXITCODE -ne 0) { throw ("第 {0} 镜旁白压缩失败" -f $i) }
                        $wav = $fitWav
                        $audioSec = Get-WavDuration $wav $Ffmpeg
                    }
                    $renderSec = [double]$shot.Seconds
                    if ($fitSpeed -gt 1.001) {
                        Write-Host ("  旁白 SN {0:D2}：压缩 {1:N2}x，画面按 {2:N1}s" -f $i, $fitSpeed, $renderSec)
                    } else {
                        Write-Host ("  旁白 SN {0:D2}：{1:N1}s（画面按 {2:N1}s）" -f $i, $audioSec, $renderSec)
                    }
                } else {
                    $renderSec = [math]::Max([double]$shot.Seconds, [math]::Round($audioSec + 0.4, 1))
                    Write-Host ("  旁白 SN {0:D2}：{1:N1}s（画面按 {2:N1}s，未压缩）" -f $i, $audioSec, $renderSec)
                }
                $shot.RenderSeconds = $renderSec
            }
            $shot | Add-Member -NotePropertyName AudioSeconds -NotePropertyValue $audioSec -Force
            $shot | Add-Member -NotePropertyName WavPath -NotePropertyValue $wav -Force
        }
        New-ShotCard $shot $i $shots.Count (Join-Path $framesDir ("shot-{0:D2}.png" -f $i))
    }

    # 3. 拼 concat 清单：片头 2 秒 + 每镜按 04/旁白时长
    $listPath = Join-Path $framesDir 'concat.txt'
    $lines = New-Object System.Collections.Generic.List[string]
    $total = 0.0
    $titleImage = if (Test-Path -LiteralPath $cover) { $cover } else { $null }
    if ($titleImage) {
        $lines.Add("file '$titleImage'")
        $lines.Add('duration 2')
        $total = 2.0
    }
    foreach ($shot in $shots) {
        $img = Join-Path $framesDir ("shot-{0:D2}.png" -f $shot.No)
        $lines.Add("file '$img'")
        $lines.Add("duration $($shot.RenderSeconds)")
        $total += $shot.RenderSeconds
    }
    # concat demuxer 要求最后一张重复一次，否则末镜可能不出帧
    $lastImg = Join-Path $framesDir ("shot-{0:D2}.png" -f $shots[$shots.Count - 1].No)
    $lines.Add("file '$lastImg'")
    [IO.File]::WriteAllLines($listPath, $lines, (New-Object System.Text.UTF8Encoding($false)))

    # 3a. 有外部镜头片段时优先用片段：按镜找 media/SN-01.mp4 等，缺失的镜仍用信息卡
    $mediaPath = ''
    if ($MediaDir) {
        $mediaPath = (Resolve-Path -LiteralPath $MediaDir).Path
    } elseif (Test-Path -LiteralPath (Join-Path $taskPath 'media')) {
        $mediaPath = Join-Path $taskPath 'media'
    }
    $clipCount = 0
    if ($mediaPath -and -not $ForceCards) {
        foreach ($shot in $shots) {
            if (Find-ShotClip $mediaPath $shot.No) { $clipCount++ }
        }
    }
    if ($clipCount -gt 0) {
        Write-Host ("  素材模式：{0} 个镜头用外部片段，{1} 个用信息卡" -f $clipCount, ($shots.Count - $clipCount))
        $segLines = New-Object System.Collections.Generic.List[string]
        if ($titleImage) {
            $titleSeg = Join-Path $framesDir 'seg-title.mp4'
            New-TitleSegment $titleImage 2 $titleSeg $Ffmpeg $Fps
            $segLines.Add("file '$titleSeg'")
        }
        foreach ($shot in $shots) {
            $card = Join-Path $framesDir ("shot-{0:D2}.png" -f $shot.No)
            $clip = if ($mediaPath -and -not $ForceCards) { Find-ShotClip $mediaPath $shot.No } else { '' }
            $seg = Join-Path $framesDir ("seg-{0:D2}.mp4" -f $shot.No)
            if ($clip) {
                New-VideoSegment $clip $shot.RenderSeconds $seg $Ffmpeg $Fps
                Write-Host ("  SN {0:D2} 用片段 {1}" -f $shot.No, (Split-Path -Leaf $clip))
            } else {
                New-VideoSegment $card $shot.RenderSeconds $seg $Ffmpeg $Fps -Still
            }
            $segLines.Add("file '$seg'")
        }
        $listPath = Join-Path $framesDir 'concat-segments.txt'
        [IO.File]::WriteAllLines($listPath, $segLines, (New-Object System.Text.UTF8Encoding($false)))
    } elseif ($mediaPath) {
        Write-Host ("  media 目录没有匹配的镜头片段：{0}" -f $mediaPath)
    }

    # 3b. 导出 SRT 字幕（时间轴按实际画面时长，片头有封面时从第 2 秒开始）
    $srtPath = [IO.Path]::ChangeExtension($Output, '.srt')
    $srtLines = New-Object System.Collections.Generic.List[string]
    $cursor = if ($titleImage) { 2.0 } else { 0.0 }
    $srtNo = 0
    foreach ($shot in $shots) {
        $srtNo++
        $end = $cursor + [double]$shot.RenderSeconds
        $srtText = if ($shot.Subtitle.Trim()) { $shot.Subtitle } else { $shot.Narration }
        $srtLines.Add([string]$srtNo)
        $srtLines.Add((ConvertTo-SrtTime $cursor) + ' --> ' + (ConvertTo-SrtTime $end))
        $srtLines.Add($srtText)
        $srtLines.Add('')
        $cursor = $end
    }
    [IO.File]::WriteAllLines($srtPath, $srtLines, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("  字幕 {0}" -f $srtPath)

    # 4. 旁白轨：片头静音 + 每镜用 apad 补到画面时长，再拼成一条 WAV
    $audioInput = @()
    if ($Narrate) {
        $audioLines = New-Object System.Collections.Generic.List[string]
        if ($titleImage) {
            $titleWav = Join-Path $framesDir 'title.wav'
            & $Ffmpeg -y -hide_banner -loglevel error -f lavfi -i 'anullsrc=channel_layout=stereo:sample_rate=48000' -t 2 -ar 48000 -ac 2 $titleWav
            if ($LASTEXITCODE -ne 0) { throw "片头静音轨生成失败" }
            $audioLines.Add("file '$titleWav'")
        }
        foreach ($shot in $shots) {
            $padded = Join-Path $framesDir ("audio-{0:D2}.wav" -f $shot.No)
            if ($shot.AudioSeconds -gt 0) {
                $pad = [math]::Max(0.1, [double]$shot.RenderSeconds - [double]$shot.AudioSeconds)
                & $Ffmpeg -y -hide_banner -loglevel error -i $shot.WavPath -af "apad=pad_dur=$pad" -t $shot.RenderSeconds -ar 48000 -ac 2 $padded
            } else {
                & $Ffmpeg -y -hide_banner -loglevel error -f lavfi -i 'anullsrc=channel_layout=stereo:sample_rate=48000' -t $shot.RenderSeconds -ar 48000 -ac 2 $padded
            }
            if ($LASTEXITCODE -ne 0) { throw ("第 {0} 镜旁白轨生成失败" -f $shot.No) }
            $audioLines.Add("file '$padded'")
        }
        $audioList = Join-Path $framesDir 'audio-concat.txt'
        [IO.File]::WriteAllLines($audioList, $audioLines, (New-Object System.Text.UTF8Encoding($false)))
        $narration = Join-Path $framesDir 'narration.wav'
        & $Ffmpeg -y -hide_banner -loglevel error -f concat -safe 0 -i $audioList -c:a pcm_s16le $narration
        if ($LASTEXITCODE -ne 0) { throw '旁白总轨拼接失败' }
        $audioInput = @('-i', $narration)
    } else {
        $audioInput = @('-f', 'lavfi', '-i', 'anullsrc=channel_layout=stereo:sample_rate=48000')
    }

    # 5. ffmpeg 合成
    $ffArgs = @('-y', '-f', 'concat', '-safe', '0', '-i', $listPath) + $audioInput + @(
        '-t', "$total", '-r', "$Fps",
        '-c:v', 'libx264', '-preset', 'medium', '-crf', '20', '-pix_fmt', 'yuv420p',
        '-c:a', 'aac', '-b:a', '160k',
        '-movflags', '+faststart', '-shortest',
        $Output
    )
    & $Ffmpeg -hide_banner -loglevel error @ffArgs
    if ($LASTEXITCODE -ne 0) { throw "ffmpeg 退出码 $LASTEXITCODE" }

    $item = Get-Item -LiteralPath $Output
    $label = if ($Narrate) { '旁白分镜' } else { '分镜预览' }
    Write-Host ("{0} {1}（{2:N1} MB，{3:N1} 秒，{4} 镜）" -f $label, $item.FullName, ($item.Length / 1MB), $total, $shots.Count)

    # 6. 可选字幕烧录：信息卡本身已有字幕，只在有外部片段时做，避免叠字
    if ($BurnSubtitles) {
        if ($clipCount -le 0) {
            Write-Warning '本次没有外部片段，信息卡已含字幕，跳过字幕烧录'
        } else {
            $baseName = [IO.Path]::GetFileNameWithoutExtension($Output)
            $subbed = Join-Path (Split-Path -Parent $Output) ($baseName + '-subbed.mp4')
            $srtFilter = $srtPath.Replace('\', '/').Replace(':', '\:')
            $subVf = "subtitles='$srtFilter':force_style='FontName=Microsoft YaHei,FontSize=18,PrimaryColour=&H00FFFFFF,OutlineColour=&H00000000,Outline=1,Shadow=0,MarginV=40'"
            & $Ffmpeg -y -hide_banner -loglevel error -i $Output -vf $subVf -c:v libx264 -preset medium -crf 20 -pix_fmt yuv420p -c:a copy -movflags +faststart $subbed
            if ($LASTEXITCODE -ne 0) { Write-Warning "字幕烧录失败：$subbed" }
            else { Write-Host ("  字幕烧录版 {0}（{1:N1} MB）" -f $subbed, ((Get-Item -LiteralPath $subbed).Length / 1MB)) }
        }
    }
} finally {
    if ($synth) { $synth.Dispose() }
    if (-not $KeepFrames) { Remove-Item -LiteralPath $framesDir -Recurse -Force -ErrorAction SilentlyContinue }
    else { Write-Host "帧保留：$framesDir" }
}
