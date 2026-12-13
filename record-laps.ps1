param(
    [string]$Godot = (Join-Path $PSScriptRoot '../SomeSide/tools/runtime/Godot_v4.7.2-stable_win64.exe'),
    [string]$Ffmpeg = 'ffmpeg',
    [ValidateSet('libx264','h264_nvenc')][string]$Encoder = 'libx264',
    [string[]]$Recordings
)
$ErrorActionPreference = 'Stop'
$ff = (Get-Command $Ffmpeg -CommandType Application | Select-Object -First 1).Source
$dest = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot 'build/showcase')).FullName
$work = [IO.Directory]::CreateDirectory((Join-Path $PSScriptRoot ('build/laps-' + [Guid]::NewGuid().ToString('N')))).FullName
$names = @('Porto-Sole','Oasis-Rally','Sky-Falls')
$combined = 'SomeCar-Three-Laps.mp4'
if (!$Recordings) {
    $engine = (Get-Item -LiteralPath $Godot).FullName
    . (Join-Path $PSScriptRoot 'somevoxel/tests/background-window.ps1')
    & (Join-Path $PSScriptRoot 'tests/verify-boundary.ps1')
    $Recordings = @()
    foreach ($n in 1..3) {
        $dir = [IO.Directory]::CreateDirectory((Join-Path $work "$n")).FullName
        $log = Join-Path $dir 'filming.log'
        $flags = @('--path',$PSScriptRoot,'--log-file',$log,'--rendering-driver','vulkan',
            '--resolution','1920x1080','--fixed-fps','60','--disable-vsync',
            '--script','res://tests/capture-lap.gd','--',"--course=$n","--out=$dir")
        $code = Invoke-BackgroundLab -Executable $engine -Options $flags -TimeoutMs 900000
        if ($code -ne 0 -or (Select-String -LiteralPath $log -Pattern 'ERROR:|Parse Error:' -Quiet)) {
            throw "Failed to capture course $n. See $log"
        }
        $Recordings += $dir
    }
    Write-Host "Original recordings in $work"
}
if ($Recordings.Count -ne 3) { throw 'Expected three continuous recordings in course order.' }

function Invoke-ShowcaseEncoder([string[]]$Options) {
    & $ff -nostdin -hide_banner -loglevel error -xerror -y @Options
    if ($LASTEXITCODE -ne 0) { throw "FFmpeg failed with exit code $LASTEXITCODE." }
}

$codec = @('-c:v','libx264','-preset','veryfast','-crf','17','-threads','8')
if ($Encoder -eq 'h264_nvenc') {
    $codec = @('-c:v','h264_nvenc','-preset','p5','-rc','vbr','-cq','17','-b:v','14M')
}
$codec += @('-pix_fmt','yuv420p','-maxrate','26M','-bufsize','40M','-g','120',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709','-video_track_timescale','60000')
$audio = @('-c:a','aac','-b:a','160k','-ar','48000')
$inputs = @()
$chain = @()
$parts = @()
$playlist = @('ffconcat version 1.0')
$chapters = @(';FFMETADATA1','title=SomeCar | Three Laps','artist=SomeCar')
$duration = 0
$stats = @()
foreach ($i in 0..2) {
    $dir = (Get-Item -LiteralPath $Recordings[$i]).FullName
    $lap = Get-Content (Join-Path $dir 'lap.json') -Raw | ConvertFrom-Json
    if (!$lap.verified -or $lap.level -ne ($i+1) -or $lap.resets -ne 0 -or
            $lap.times.Count -ne 1 -or $lap.fps -ne 60 -or $lap.crossed -le 0) {
        throw "Incomplete or invalid race in $dir"
    }
    $wav = Join-Path $dir 'race.wav'
    $video = Join-Path $dir 'race.mjpg'
    $name = 'SomeCar-0' + ($i+1) + '-' + $names[$i] + '.mp4'
    $seconds = ($lap.frames/60.0).ToString('F9',[Globalization.CultureInfo]::InvariantCulture)
    $samples = [int]$lap.frames * 800
    $af = "aresample=48000,apad=whole_len=$samples,atrim=end_sample=$samples,afade=t=in:ss=0:ns=1920,afade=t=out:ss=$($samples-12000):ns=12000"
    $vf = 'scale=in_range=full:out_range=tv:in_color_matrix=bt601:out_color_matrix=bt709,format=yuv420p,setsar=1'
    $options = @('-f','mjpeg','-framerate','60','-i',$video,'-i',$wav,'-map','0:v:0','-map','1:a:0',
        '-vf',$vf,'-af',$af,'-metadata',('title=SomeCar | '+$names[$i].Replace('-',' ')))
    Invoke-ShowcaseEncoder ($options + $codec + $audio + @('-movflags','+faststart',(Join-Path $work $name)))
    # MP4 audio starts with a negative AAC priming packet. The concat
    # demuxer would shift the first picture forward by one packet.
    $picture = Join-Path $work "picture-$i.mp4"
    Invoke-ShowcaseEncoder @('-i',(Join-Path $work $name),'-map','0:v:0','-c:v','copy',$picture)
    $playlist += @("file 'picture-$i.mp4'","duration $seconds")
    $inputs += @('-i',$wav)
    $chain += ('[' + ($i+1) + ':a]' + $af + '[s' + $i + ']')
    $chapters += @('[CHAPTER]','TIMEBASE=1/60',"START=$duration",('END='+($duration+$lap.frames)),('title='+$names[$i].Replace('-',' ')))
    $duration += $lap.frames
    $parts += $name
    $stats += $lap
    Write-Host "Encoded $name ($seconds s)"
}
$chain += '[s0][s1][s2]concat=n=3:v=0:a=1[audio]'
$list = Join-Path $work 'laps.ffconcat'
$meta = Join-Path $work 'courses.ffmeta'
$playlist | Set-Content -LiteralPath $list -Encoding ascii
$chapters | Set-Content -LiteralPath $meta -Encoding ascii
$movie = Join-Path $work $combined
# Encode the combined audio once from the original PCM.
$options = @('-f','concat','-safe','1','-i',$list) + $inputs + @('-f','ffmetadata','-i',$meta,
    '-filter_complex',($chain -join ';'),'-map','0:v:0','-map','[audio]','-map_metadata','4',
    '-map_chapters','4','-c:v','copy')
Invoke-ShowcaseEncoder ($options + $audio + @('-movflags','+faststart',$movie))
$progress = Join-Path $work 'decode.log'
Invoke-ShowcaseEncoder @('-threads','6','-i',$movie,'-map','0:v:0','-map','0:a:0',
    '-fps_mode','passthrough','-progress',$progress,'-f','null','-')
if (!(Select-String -LiteralPath $progress -Pattern "^frame=$duration$" -Quiet) -or
        (Select-String -LiteralPath $progress -Pattern '^(dup|drop)_frames=[1-9]' -Quiet)) {
    throw "Unexpected decoded frame count. See $progress"
}
foreach ($name in ($parts + $combined)) {
    Move-Item -LiteralPath (Join-Path $work $name) -Destination (Join-Path $dest $name) -Force
}
foreach ($i in 0..2) { Remove-Item -LiteralPath (Join-Path $work "picture-$i.mp4") }
$stats | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $dest 'laps.json') -Encoding ascii
Write-Host "Verified $duration frames in $dest"
