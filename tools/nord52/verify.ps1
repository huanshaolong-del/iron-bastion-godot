param(
    [ValidateSet('Review','Performance','Reel')][string]$Mode = 'Review',
    [string]$FFmpegPath
)
$ErrorActionPreference = 'Stop'
$godot = 'D:\Games\godot4\godot_console.exe'
$stage = 'D:\AGY_Workspace\_runtime\iron_bastion_bench\nord52'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
New-Item -ItemType Directory -Force -Path $stage | Out-Null

function Invoke-NordCheck {
    param([string]$ScriptName,[string]$LogName,[string]$Expected,[string]$Size,[string[]]$Options)
    $log = Join-Path $stage ($LogName + '.log')
    $file = 'res://tests/nord52_' + $ScriptName + '.gd'
    & $godot --path $project --rendering-driver d3d12 --resolution $Size --log-file $log --script $file --quit-after 5000 @Options
    if ($LASTEXITCODE -ne 0) { throw "Godot failed. See $log" }
    $report = Get-Content -LiteralPath $log -Raw
    if ($report -notmatch $Expected -or $report -match 'ERROR:|WARNING: ObjectDB|CHECK .* false') { throw "Verification failed. See $log" }
}
switch ($Mode) {
    Review {
        Invoke-NordCheck 'review' 'review' 'DONE failures=0' '1280x720'
        foreach ($file in Get-ChildItem -Path "$project\assets\nord52\*.jpg.import","$project\assets\nord52\*.png.import") {
            $source = Get-Content -LiteralPath $file.FullName -Raw
            if ($source -notmatch 'compress/mode=2' -or $source -notmatch 'mipmaps/generate=true' -or $source -notmatch '"vram_texture": true') {
                throw "VRAM import check failed for $($file.Name)"
            }
        }
    }
    Performance {
        Invoke-NordCheck 'perf' 'perf' 'SAMPLE marks .*marks=24' '1600x900'
        Invoke-NordCheck 'perf' 'formation' 'SAMPLE rank24 ' '1600x900' @('--','--formation')
    }
    Reel {
        if (!$FFmpegPath) {
            $FFmpegPath = (Get-ChildItem -Path "$stage\encoding\imageio_ffmpeg\binaries\ffmpeg*.exe" | Select-Object -First 1).FullName
        }
        if (!$FFmpegPath -or !(Test-Path -LiteralPath $FFmpegPath)) { throw 'Pass -FFmpegPath with the path of a local FFmpeg executable' }
        Invoke-NordCheck 'reel' 'reel' 'REEL_DONE 450' '1280x720' @('--fixed-fps','30')
        & $FFmpegPath -hide_banner -loglevel error -y -framerate 30 -start_number 0 -i "$stage\reel\frame%04d.jpg" -frames:v 450 -c:v libx264 -preset fast -pix_fmt yuv420p -crf 17 -movflags +faststart "$stage\Nord52-preview.mp4"
        if ($LASTEXITCODE -ne 0) { throw 'Encoding failed' }
    }
}
