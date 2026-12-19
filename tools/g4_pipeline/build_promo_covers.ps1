# Build extra high-impact promo covers (itch.io 630x500, Bilibili/YouTube 1920x1080, Steam Event 1920x622)
# using Round-2 G4 Z-Image-Turbo oil paintings + Source Han Serif SC Heavy metallic gold typography.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$SrcDir = 'D:\AGY_Workspace\03_草稿与临时产出\g4_r2_out\promo'
$OutDir = 'D:\Games\IronBastion3D\Steam_Store_Kit\promo_art'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$FontName = 'Source Han Serif SC Heavy'
$testColl = [System.Drawing.Text.InstalledFontCollection]::new()
if (-not ($testColl.Families | Where-Object { $_.Name -eq $FontName })) { $FontName = 'Noto Sans SC Black' }

function Draw-Cover {
    param([System.Drawing.Graphics]$G, [string]$Path, [int]$W, [int]$H, [double]$Fx = 0.5, [double]$Fy = 0.5)
    $src = [System.Drawing.Image]::FromFile($Path)
    try {
        $sa = $src.Width / [double]$src.Height; $da = $W / [double]$H
        if ($sa -gt $da) { $ch = $src.Height; $cw = [int][math]::Round($ch * $da); $cx = [int][math]::Round(($src.Width - $cw) * $Fx); $cy = 0 }
        else { $cw = $src.Width; $ch = [int][math]::Round($cw / $da); $cx = 0; $cy = [int][math]::Round(($src.Height - $ch) * $Fy) }
        $cx = [math]::Max(0, [math]::Min($src.Width - $cw, $cx)); $cy = [math]::Max(0, [math]::Min($src.Height - $ch, $cy))
        $G.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $G.DrawImage($src, [System.Drawing.Rectangle]::new(0, 0, $W, $H), [System.Drawing.Rectangle]::new($cx, $cy, $cw, $ch), [System.Drawing.GraphicsUnit]::Pixel)
    } finally { $src.Dispose() }
}

function Draw-GoldText {
    param([System.Drawing.Graphics]$G, [string]$Text, [float]$Em, [float]$Cx, [float]$Y, [float]$OutPx, [System.Drawing.Color]$T, [System.Drawing.Color]$B)
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $fam = [System.Drawing.FontFamily]::new($FontName)
    $sf = [System.Drawing.StringFormat]::new(); $sf.Alignment = [System.Drawing.StringAlignment]::Center; $sf.LineAlignment = [System.Drawing.StringAlignment]::Near
    $ps = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $ps.AddString($Text, $fam, [int][System.Drawing.FontStyle]::Bold, $Em, [System.Drawing.PointF]::new($Cx + $OutPx * 0.55, $Y + $OutPx * 0.85), $sf)
    $sp = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(175, 5, 4, 3), $OutPx * 2.1); $sp.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $G.DrawPath($sp, $ps); $sb = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(190, 5, 4, 3)); $G.FillPath($sb, $ps)
    $sp.Dispose(); $sb.Dispose(); $ps.Dispose()

    $p = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $p.AddString($Text, $fam, [int][System.Drawing.FontStyle]::Bold, $Em, [System.Drawing.PointF]::new($Cx, $Y), $sf)
    $bd = $p.GetBounds()
    $op = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(245, 18, 14, 10), $OutPx); $op.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $G.DrawPath($op, $p)
    $gr = [System.Drawing.RectangleF]::new($bd.X, $bd.Y - 2, [float][math]::Max(10, $bd.Width), $bd.Height + 6)
    $gb = [System.Drawing.Drawing2D.LinearGradientBrush]::new($gr, $T, $B, 90.0)
    $bl = [System.Drawing.Drawing2D.ColorBlend]::new(4)
    $bl.Positions = [float[]]@(0.0, 0.36, 0.56, 1.0)
    $bl.Colors = [System.Drawing.Color[]]@($T, [System.Drawing.Color]::FromArgb(255, 255, 240, 188), [System.Drawing.Color]::FromArgb(255, 206, 152, 68), $B)
    $gb.InterpolationColors = $bl
    $G.FillPath($gb, $p)
    $op.Dispose(); $gb.Dispose(); $p.Dispose(); $sf.Dispose(); $fam.Dispose()
}

$wallArt = Join-Path $SrcDir 'promo_wall_clash_wide_s0.png'
$keepArt = Join-Path $SrcDir 'promo_keep_last_stand_wide_s0.png'
$gT = [System.Drawing.Color]::FromArgb(255, 255, 232, 162); $gB = [System.Drawing.Color]::FromArgb(255, 138, 92, 34)
$sT = [System.Drawing.Color]::FromArgb(255, 244, 224, 178); $sB = [System.Drawing.Color]::FromArgb(255, 166, 122, 58)

# 1. itch.io Cover (630x500)
$bmp = [System.Drawing.Bitmap]::new(630, 500)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-Cover -G $g -Path $wallArt -W 630 -H 500 -Fx 0.48 -Fy 0.50
$sr = [System.Drawing.Rectangle]::new(0, 0, 630, 210)
$sbr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($sr, [System.Drawing.Color]::FromArgb(165, 8, 10, 14), [System.Drawing.Color]::FromArgb(0, 8, 10, 14), 90.0)
$g.FillRectangle($sbr, $sr); $sbr.Dispose()
Draw-GoldText -G $g -Text 'IRON BASTION 3D' -Em 52 -Cx 315 -Y 22 -OutPx 6.0 -T $gT -B $gB
Draw-GoldText -G $g -Text '铁 壁 孤 城  3 D' -Em 32 -Cx 315 -Y 92 -OutPx 4.5 -T $sT -B $sB
$bmp.Save((Join-Path $OutDir 'itch_cover_630x500.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 2. Bilibili / YouTube 16:9 Key Art Cover (1920x1080)
$bmp = [System.Drawing.Bitmap]::new(1920, 1080)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-Cover -G $g -Path $wallArt -W 1920 -H 1080 -Fx 0.50 -Fy 0.50
$sr = [System.Drawing.Rectangle]::new(0, 0, 1920, 380)
$sbr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($sr, [System.Drawing.Color]::FromArgb(165, 8, 10, 14), [System.Drawing.Color]::FromArgb(0, 8, 10, 14), 90.0)
$g.FillRectangle($sbr, $sr); $sbr.Dispose()
Draw-GoldText -G $g -Text '铁 壁 孤 城  3 D' -Em 128 -Cx 960 -Y 42 -OutPx 13.0 -T $gT -B $gB
Draw-GoldText -G $g -Text 'IRON BASTION 3D  ·  FREE SIEGE DEMO' -Em 44 -Cx 960 -Y 204 -OutPx 6.0 -T $sT -B $sB
$bmp.Save((Join-Path $OutDir 'video_cover_1920x1080.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 3. Steam Event / Announcement Header (1920x622) using Inner Keep Last Stand art
$bmp = [System.Drawing.Bitmap]::new(1920, 622)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-Cover -G $g -Path $keepArt -W 1920 -H 622 -Fx 0.50 -Fy 0.48
$sr = [System.Drawing.Rectangle]::new(0, 0, 1920, 260)
$sbr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($sr, [System.Drawing.Color]::FromArgb(155, 8, 10, 14), [System.Drawing.Color]::FromArgb(0, 8, 10, 14), 90.0)
$g.FillRectangle($sbr, $sr); $sbr.Dispose()
Draw-GoldText -G $g -Text 'IRON BASTION 3D' -Em 92 -Cx 960 -Y 28 -OutPx 9.5 -T $gT -B $gB
Draw-GoldText -G $g -Text '铁 壁 孤 城  3 D' -Em 48 -Cx 960 -Y 148 -OutPx 6.0 -T $sT -B $sB
$bmp.Save((Join-Path $OutDir 'steam_event_header_1920x622.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# Copy raw text-free 16:9 paintings for future marketing reuse
Copy-Item -Force $wallArt (Join-Path $OutDir 'keyart_wall_clash_raw.png')
Copy-Item -Force $keepArt (Join-Path $OutDir 'keyart_keep_last_stand_raw.png')
Write-Output "PROMO_COVERS_BUILT_OK -> $OutDir"
