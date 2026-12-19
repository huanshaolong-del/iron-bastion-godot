# Build all 7 official Steamworks Store & Library Capsules for Iron Bastion 3D
# Uses 100% commercial-safe G4 Z-Image-Turbo key art + SIL OFL 1.1 Source Han Serif SC Heavy typography.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing

$SrcDir = 'G:\我的云端硬盘\H3_Batch\IronBastion_G4\04_steam_art_out\steam'
$OutDir = 'D:\Games\IronBastion3D\Steam_Store_Kit\capsules'
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

$FontName = 'Source Han Serif SC Heavy'
$testColl = [System.Drawing.Text.InstalledFontCollection]::new()
if (-not ($testColl.Families | Where-Object { $_.Name -eq $FontName })) {
    $FontName = 'Noto Sans SC Black'
}
Write-Output "Using commercial-safe font: $FontName"

function Draw-CoverCrop {
    param(
        [System.Drawing.Graphics]$G,
        [string]$ImgPath,
        [int]$W,
        [int]$H,
        [double]$FocusX = 0.5,
        [double]$FocusY = 0.5
    )
    $src = [System.Drawing.Image]::FromFile($ImgPath)
    try {
        $srcAspect = $src.Width / [double]$src.Height
        $dstAspect = $W / [double]$H
        if ($srcAspect -gt $dstAspect) {
            $cropH = $src.Height
            $cropW = [int][math]::Round($cropH * $dstAspect)
            $cropX = [int][math]::Round(($src.Width - $cropW) * $FocusX)
            $cropY = 0
        } else {
            $cropW = $src.Width
            $cropH = [int][math]::Round($cropW / $dstAspect)
            $cropX = 0
            $cropY = [int][math]::Round(($src.Height - $cropH) * $FocusY)
        }
        $cropX = [math]::Max(0, [math]::Min($src.Width - $cropW, $cropX))
        $cropY = [math]::Max(0, [math]::Min($src.Height - $cropH, $cropY))
        $G.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
        $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::HighQuality
        $G.PixelOffsetMode = [System.Drawing.Drawing2D.PixelOffsetMode]::HighQuality
        $G.CompositingQuality = [System.Drawing.Drawing2D.CompositingQuality]::HighQuality
        $dstR = [System.Drawing.Rectangle]::new(0, 0, $W, $H)
        $srcR = [System.Drawing.Rectangle]::new($cropX, $cropY, $cropW, $cropH)
        $G.DrawImage($src, $dstR, $srcR, [System.Drawing.GraphicsUnit]::Pixel)
    } finally {
        $src.Dispose()
    }
}

function Draw-DarkScrim {
    param(
        [System.Drawing.Graphics]$G,
        [int]$W,
        [int]$H,
        [string]$Mode = 'left'
    )
    if ($Mode -eq 'left') {
        $rect = [System.Drawing.Rectangle]::new(0, 0, [int]($W * 0.68), $H)
        $br = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, [System.Drawing.Color]::FromArgb(182, 8, 12, 18), [System.Drawing.Color]::FromArgb(0, 8, 12, 18), 0.0)
        $G.FillRectangle($br, $rect)
        $br.Dispose()
    } elseif ($Mode -eq 'top') {
        $rect = [System.Drawing.Rectangle]::new(0, 0, $W, [int]($H * 0.44))
        $br = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rect, [System.Drawing.Color]::FromArgb(170, 8, 11, 16), [System.Drawing.Color]::FromArgb(0, 8, 11, 16), 90.0)
        $G.FillRectangle($br, $rect)
        $br.Dispose()
    } elseif ($Mode -eq 'vignette') {
        $rectT = [System.Drawing.Rectangle]::new(0, 0, $W, [int]($H * 0.25))
        $brT = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rectT, [System.Drawing.Color]::FromArgb(95, 6, 8, 12), [System.Drawing.Color]::FromArgb(0, 6, 8, 12), 90.0)
        $G.FillRectangle($brT, $rectT); $brT.Dispose()
        $rectB = [System.Drawing.Rectangle]::new(0, [int]($H * 0.77), $W, [int]($H * 0.24))
        $brB = [System.Drawing.Drawing2D.LinearGradientBrush]::new($rectB, [System.Drawing.Color]::FromArgb(0, 6, 8, 12), [System.Drawing.Color]::FromArgb(125, 6, 8, 12), 90.0)
        $G.FillRectangle($brB, $rectB); $brB.Dispose()
    }
}

function Draw-GoldTitleLine {
    param(
        [System.Drawing.Graphics]$G,
        [string]$Text,
        [string]$FontFamilyName,
        [float]$EmSize,
        [float]$CenterX,
        [float]$TopY,
        [bool]$AlignLeft = $false,
        [float]$OutlinePx = 6.0,
        [System.Drawing.Color]$TopCol,
        [System.Drawing.Color]$BotCol
    )
    $G.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $G.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::AntiAliasGridFit
    $fam = [System.Drawing.FontFamily]::new($FontFamilyName)
    $sf = [System.Drawing.StringFormat]::new()
    $sf.Alignment = if ($AlignLeft) { [System.Drawing.StringAlignment]::Near } else { [System.Drawing.StringAlignment]::Center }
    $sf.LineAlignment = [System.Drawing.StringAlignment]::Near

    # Soft multi-pass shadow
    $pathShadow = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $ptS = [System.Drawing.PointF]::new(($CenterX + $OutlinePx * 0.55), ($TopY + $OutlinePx * 0.85))
    $pathShadow.AddString($Text, $fam, [int][System.Drawing.FontStyle]::Bold, $EmSize, $ptS, $sf)
    $shPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(165, 5, 4, 3), ($OutlinePx * 2.1))
    $shPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $G.DrawPath($shPen, $pathShadow)
    $shBrush = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(180, 5, 4, 3))
    $G.FillPath($shBrush, $pathShadow)
    $shPen.Dispose(); $shBrush.Dispose(); $pathShadow.Dispose()

    # Main crisp path
    $path = [System.Drawing.Drawing2D.GraphicsPath]::new()
    $ptM = [System.Drawing.PointF]::new($CenterX, $TopY)
    $path.AddString($Text, $fam, [int][System.Drawing.FontStyle]::Bold, $EmSize, $ptM, $sf)
    $bounds = $path.GetBounds()
    if ($bounds.Height -lt 4) { $bounds = [System.Drawing.RectangleF]::new($CenterX, $TopY, 100.0, $EmSize) }

    # Dark forged iron outline
    $outPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(245, 18, 14, 10), $OutlinePx)
    $outPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $G.DrawPath($outPen, $path)

    # Vertical antique forged gold metallic gradient
    $gradRect = [System.Drawing.RectangleF]::new($bounds.X, ($bounds.Y - 2.0), [float][math]::Max(10.0, $bounds.Width), ($bounds.Height + 6.0))
    $goldBr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($gradRect, $TopCol, $BotCol, 90.0)
    $blend = [System.Drawing.Drawing2D.ColorBlend]::new(4)
    $blend.Positions = [float[]]@(0.0, 0.36, 0.56, 1.0)
    $blend.Colors = [System.Drawing.Color[]]@(
        $TopCol,
        [System.Drawing.Color]::FromArgb(255, 255, 240, 188),
        [System.Drawing.Color]::FromArgb(255, 206, 152, 68),
        $BotCol
    )
    $goldBr.InterpolationColors = $blend
    $G.FillPath($goldBr, $path)

    # Fine top specular highlight rim
    $rimPen = [System.Drawing.Pen]::new([System.Drawing.Color]::FromArgb(120, 255, 248, 218), [float][math]::Max(1.0, $OutlinePx * 0.20))
    $rimPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $G.DrawPath($rimPen, $path)

    $outPen.Dispose(); $goldBr.Dispose(); $rimPen.Dispose(); $path.Dispose(); $sf.Dispose(); $fam.Dispose()
    return $bounds
}

function Draw-BrandLockup {
    param(
        [System.Drawing.Graphics]$G,
        [float]$AnchorX,
        [float]$TopY,
        [float]$Scale,
        [bool]$AlignLeft = $false,
        [bool]$StackedEn = $false
    )
    $goldTop = [System.Drawing.Color]::FromArgb(255, 255, 232, 162)
    $goldBot = [System.Drawing.Color]::FromArgb(255, 138, 92, 34)
    $subTop  = [System.Drawing.Color]::FromArgb(255, 244, 224, 178)
    $subBot  = [System.Drawing.Color]::FromArgb(255, 166, 122, 58)

    if ($StackedEn) {
        Draw-GoldTitleLine -G $G -Text 'IRON' -FontFamilyName $FontName -EmSize ([float](88.0 * $Scale)) -CenterX $AnchorX -TopY $TopY -AlignLeft $AlignLeft -OutlinePx ([float][math]::Max(3.5, 9.0 * $Scale)) -TopCol $goldTop -BotCol $goldBot | Out-Null
        $y2 = [float]($TopY + 88.0 * $Scale)
        Draw-GoldTitleLine -G $G -Text 'BASTION 3D' -FontFamilyName $FontName -EmSize ([float](70.0 * $Scale)) -CenterX $AnchorX -TopY $y2 -AlignLeft $AlignLeft -OutlinePx ([float][math]::Max(3.2, 8.0 * $Scale)) -TopCol $goldTop -BotCol $goldBot | Out-Null
        $divY = [float]($y2 + 98.0 * $Scale)
        $divW = [float](450.0 * $Scale)
        $divX0 = if ($AlignLeft) { [float]($AnchorX + 4.0 * $Scale) } else { [float]($AnchorX - $divW * 0.5) }
        $divRect = [System.Drawing.RectangleF]::new($divX0, $divY, $divW, [float][math]::Max(2.2, 3.2 * $Scale))
        $dBr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($divRect, [System.Drawing.Color]::Transparent, [System.Drawing.Color]::Transparent, 0.0)
        $db = [System.Drawing.Drawing2D.ColorBlend]::new(3)
        $db.Positions = [float[]]@(0.0, $(if ($AlignLeft) { 0.25 } else { 0.50 }), 1.0)
        $db.Colors = [System.Drawing.Color[]]@(
            $(if ($AlignLeft) { [System.Drawing.Color]::FromArgb(245, 255, 224, 134) } else { [System.Drawing.Color]::FromArgb(0, 228, 178, 86) }),
            [System.Drawing.Color]::FromArgb(245, 255, 226, 138),
            [System.Drawing.Color]::FromArgb(0, 228, 178, 86)
        )
        $dBr.InterpolationColors = $db
        $G.FillRectangle($dBr, $divRect); $dBr.Dispose()
        $y3 = [float]($divY + 14.0 * $Scale)
        Draw-GoldTitleLine -G $G -Text '铁 壁 孤 城  3 D' -FontFamilyName $FontName -EmSize ([float](42.0 * $Scale)) -CenterX $AnchorX -TopY $y3 -AlignLeft $AlignLeft -OutlinePx ([float][math]::Max(2.5, 6.0 * $Scale)) -TopCol $subTop -BotCol $subBot | Out-Null
    } else {
        Draw-GoldTitleLine -G $G -Text 'IRON BASTION 3D' -FontFamilyName $FontName -EmSize ([float](76.0 * $Scale)) -CenterX $AnchorX -TopY $TopY -AlignLeft $AlignLeft -OutlinePx ([float][math]::Max(3.2, 8.5 * $Scale)) -TopCol $goldTop -BotCol $goldBot | Out-Null
        $divY = [float]($TopY + 106.0 * $Scale)
        $divW = [float](640.0 * $Scale)
        $divX0 = if ($AlignLeft) { [float]($AnchorX + 4.0 * $Scale) } else { [float]($AnchorX - $divW * 0.5) }
        $divRect = [System.Drawing.RectangleF]::new($divX0, $divY, $divW, [float][math]::Max(2.2, 3.4 * $Scale))
        $dBr = [System.Drawing.Drawing2D.LinearGradientBrush]::new($divRect, [System.Drawing.Color]::Transparent, [System.Drawing.Color]::Transparent, 0.0)
        $db = [System.Drawing.Drawing2D.ColorBlend]::new(3)
        $db.Positions = [float[]]@(0.0, 0.50, 1.0)
        $db.Colors = [System.Drawing.Color[]]@(
            [System.Drawing.Color]::FromArgb(0, 228, 178, 86),
            [System.Drawing.Color]::FromArgb(245, 255, 226, 138),
            [System.Drawing.Color]::FromArgb(0, 228, 178, 86)
        )
        $dBr.InterpolationColors = $db
        $G.FillRectangle($dBr, $divRect); $dBr.Dispose()
        $y2 = [float]($divY + 16.0 * $Scale)
        Draw-GoldTitleLine -G $G -Text '铁 壁 孤 城  3 D' -FontFamilyName $FontName -EmSize ([float](44.0 * $Scale)) -CenterX $AnchorX -TopY $y2 -AlignLeft $AlignLeft -OutlinePx ([float][math]::Max(2.5, 6.0 * $Scale)) -TopCol $subTop -BotCol $subBot | Out-Null
    }
}

$heroWide = Join-Path $SrcDir 'steam_hero_wide_seed403.png'
$vert514  = Join-Path $SrcDir 'steam_capsule_vertical_seed514.png'
$vert512  = Join-Path $SrcDir 'steam_capsule_vertical_seed512.png'
$arch602  = Join-Path $SrcDir 'steam_archery_action_seed602.png'

# 1. Header Capsule (920x430)
$bmp = [System.Drawing.Bitmap]::new(920, 430, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $heroWide -W 920 -H 430 -FocusX 0.52 -FocusY 0.42
Draw-DarkScrim -G $g -W 920 -H 430 -Mode 'left'
Draw-BrandLockup -G $g -AnchorX 36 -TopY 106 -Scale 0.78 -AlignLeft $true -StackedEn $true
$bmp.Save((Join-Path $OutDir 'header_capsule_920x430.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 2. Small Capsule (462x174)
$bmp = [System.Drawing.Bitmap]::new(462, 174, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $heroWide -W 462 -H 174 -FocusX 0.56 -FocusY 0.38
Draw-DarkScrim -G $g -W 462 -H 174 -Mode 'left'
Draw-BrandLockup -G $g -AnchorX 18 -TopY 30 -Scale 0.42 -AlignLeft $true -StackedEn $true
$bmp.Save((Join-Path $OutDir 'small_capsule_462x174.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 3. Main Capsule (1232x706)
$bmp = [System.Drawing.Bitmap]::new(1232, 706, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $arch602 -W 1232 -H 706 -FocusX 0.50 -FocusY 0.52
Draw-DarkScrim -G $g -W 1232 -H 706 -Mode 'top'
Draw-BrandLockup -G $g -AnchorX 616 -TopY 34 -Scale 1.04 -AlignLeft $false -StackedEn $false
$bmp.Save((Join-Path $OutDir 'main_capsule_1232x706.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 4. Vertical Capsule (748x896)
$bmp = [System.Drawing.Bitmap]::new(748, 896, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $vert514 -W 748 -H 896 -FocusX 0.50 -FocusY 0.48
Draw-DarkScrim -G $g -W 748 -H 896 -Mode 'top'
Draw-BrandLockup -G $g -AnchorX 374 -TopY 56 -Scale 0.94 -AlignLeft $false -StackedEn $true
$bmp.Save((Join-Path $OutDir 'vertical_capsule_748x896.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 5. Library Capsule (600x900)
$bmp = [System.Drawing.Bitmap]::new(600, 900, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $vert512 -W 600 -H 900 -FocusX 0.52 -FocusY 0.48
Draw-DarkScrim -G $g -W 600 -H 900 -Mode 'top'
Draw-BrandLockup -G $g -AnchorX 300 -TopY 66 -Scale 0.78 -AlignLeft $false -StackedEn $true
$bmp.Save((Join-Path $OutDir 'library_capsule_600x900.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 6. Library Hero (3840x1240) - PURE CLEAN ART (ZERO TEXT per Steamworks guideline!)
$bmp = [System.Drawing.Bitmap]::new(3840, 1240, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
Draw-CoverCrop -G $g -ImgPath $heroWide -W 3840 -H 1240 -FocusX 0.50 -FocusY 0.36
Draw-DarkScrim -G $g -W 3840 -H 1240 -Mode 'vignette'
$bmp.Save((Join-Path $OutDir 'library_hero_3840x1240.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# 7. Library Logo (1280x720) - 100% Transparent PNG Wordmark!
$bmp = [System.Drawing.Bitmap]::new(1280, 720, [System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$g = [System.Drawing.Graphics]::FromImage($bmp)
$g.Clear([System.Drawing.Color]::Transparent)
Draw-BrandLockup -G $g -AnchorX 640 -TopY 215 -Scale 1.34 -AlignLeft $false -StackedEn $false
$bmp.Save((Join-Path $OutDir 'library_logo_1280x720.png'), [System.Drawing.Imaging.ImageFormat]::Png)
$g.Dispose(); $bmp.Dispose()

# Build bright QA contact sheet of all 7 generated capsules
$qaW = 1920; $qaH = 920
$qa = [System.Drawing.Bitmap]::new($qaW, $qaH)
$qg = [System.Drawing.Graphics]::FromImage($qa)
$qg.Clear([System.Drawing.Color]::FromArgb(20, 24, 30))
$qg.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBicubic
$lblFont = [System.Drawing.Font]::new('Consolas', 13, [System.Drawing.FontStyle]::Bold)
$lblBg = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(210, 10, 14, 20))
$lblFg = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(255, 236, 178))

$layout = @(
    @('main_capsule_1232x706.png',    20,  20, 620, 355),
    @('header_capsule_920x430.png',  660,  20, 550, 257),
    @('small_capsule_462x174.png',   660, 295, 380, 143),
    @('vertical_capsule_748x896.png',1230, 20, 320, 383),
    @('library_capsule_600x900.png', 1570, 20, 320, 480),
    @('library_hero_3840x1240.png',   20, 520,1180, 381),
    @('library_logo_1280x720.png',  1220, 520, 670, 377)
)
foreach ($item in $layout) {
    $fn = $item[0]; $x = $item[1]; $y = $item[2]; $w = $item[3]; $h = $item[4]
    if ($fn -like '*logo*') {
        $c1 = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(46, 52, 62))
        $c2 = [System.Drawing.SolidBrush]::new([System.Drawing.Color]::FromArgb(30, 34, 42))
        $step = 20
        for ($cy = 0; $cy -lt $h; $cy += $step) {
            for ($cx = 0; $cx -lt $w; $cx += $step) {
                $use1 = ((([int]($cx / $step) + [int]($cy / $step)) % 2) -eq 0)
                $qg.FillRectangle($(if ($use1) { $c1 } else { $c2 }), $x + $cx, $y + $cy, [math]::Min($step, $w - $cx), [math]::Min($step, $h - $cy))
            }
        }
        $c1.Dispose(); $c2.Dispose()
    }
    $im = [System.Drawing.Image]::FromFile((Join-Path $OutDir $fn))
    $qg.DrawImage($im, $x, $y, $w, $h)
    $im.Dispose()
    $qg.FillRectangle($lblBg, $x, $y, 310, 22)
    $qg.DrawString($fn, $lblFont, $lblFg, $x + 6, $y + 2)
}
$qaOut = 'D:\AGY_Workspace\03_草稿与临时产出\steam_capsules_7_qa.jpg'
$qa.Save($qaOut, [System.Drawing.Imaging.ImageFormat]::Jpeg)
$qg.Dispose(); $qa.Dispose()
Write-Output "ALL_7_STEAM_CAPSULES_BUILT_OK -> $OutDir"
Get-ChildItem $OutDir -Filter '*.png' | ForEach-Object { Write-Output ("  {0,-32} {1,7:N1} KB" -f $_.Name, ($_.Length / 1KB)) }
