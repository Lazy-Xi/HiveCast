$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$projectRoot = Split-Path -Parent $PSScriptRoot
$centers = @(@(256.0,143.0), @(126.0,368.1666), @(386.0,368.1666))
$radius = 84.0
$polygons = @()
$svgHexagons = @()
foreach ($center in $centers) {
    $points = [System.Collections.Generic.List[System.Drawing.PointF]]::new()
    $coordinates = @()
    for ($i=0; $i -lt 6; $i++) {
        $angle = (-90 + $i*60) * [Math]::PI / 180
        $x = $center[0] + $radius * [Math]::Cos($angle)
        $y = $center[1] + $radius * [Math]::Sin($angle)
        $points.Add([System.Drawing.PointF]::new([float]$x,[float]$y))
        $coordinates += $x.ToString('0.###',[Globalization.CultureInfo]::InvariantCulture)+','+$y.ToString('0.###',[Globalization.CultureInfo]::InvariantCulture)
    }
    $polygons += ,$points.ToArray()
    $svgHexagons += '<polygon points="'+($coordinates -join ' ')+'"/>'
}
$triangle = [System.Drawing.PointF[]]@([System.Drawing.PointF]::new(256,143), [System.Drawing.PointF]::new(126,368.1666), [System.Drawing.PointF]::new(386,368.1666))
$trianglePath = 'M256 143 L126 368.1666 L386 368.1666 Z'
$svg = @"
<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 512 512">
  <defs><mask id="crossing-gaps"><rect width="512" height="512" fill="white"/><path d="$trianglePath" fill="none" stroke="black" stroke-width="38" stroke-linejoin="round"/></mask></defs>
  <rect width="512" height="512" rx="104" fill="#17172A"/>
  <g fill="none" stroke="#A79AFF" stroke-width="20" stroke-linejoin="round" mask="url(#crossing-gaps)">$($svgHexagons -join '')</g>
  <path d="$trianglePath" fill="none" stroke="#6EE7BB" stroke-width="14" stroke-linejoin="round"/>
</svg>
"@
Set-Content -LiteralPath (Join-Path $projectRoot 'assets\brand\hivecast.svg') -Value $svg -Encoding utf8
$bitmap = [System.Drawing.Bitmap]::new(1024,1024,[System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$tile = [System.Drawing.Drawing2D.GraphicsPath]::new()
$background = [System.Drawing.SolidBrush]::new([System.Drawing.ColorTranslator]::FromHtml('#17172A'))
$hexPen = [System.Drawing.Pen]::new([System.Drawing.ColorTranslator]::FromHtml('#A79AFF'),20)
$gapPen = [System.Drawing.Pen]::new([System.Drawing.ColorTranslator]::FromHtml('#17172A'),38)
$trianglePen = [System.Drawing.Pen]::new([System.Drawing.ColorTranslator]::FromHtml('#6EE7BB'),14)
try {
    $graphics.Clear([System.Drawing.Color]::Transparent)
    $graphics.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $graphics.ScaleTransform(2,2)
    $tile.AddArc(0,0,208,208,180,90); $tile.AddArc(304,0,208,208,270,90)
    $tile.AddArc(304,304,208,208,0,90); $tile.AddArc(0,304,208,208,90,90); $tile.CloseFigure()
    $graphics.FillPath($background,$tile)
    $hexPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $gapPen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    $trianglePen.LineJoin = [System.Drawing.Drawing2D.LineJoin]::Round
    foreach ($polygon in $polygons) { $graphics.DrawPolygon($hexPen,$polygon) }
    $graphics.DrawPolygon($gapPen,$triangle)
    $graphics.DrawPolygon($trianglePen,$triangle)
    $bitmap.Save((Join-Path $projectRoot 'assets\brand\hivecast.png'), [System.Drawing.Imaging.ImageFormat]::Png)
} finally {
    $trianglePen.Dispose(); $gapPen.Dispose(); $hexPen.Dispose(); $background.Dispose()
    $tile.Dispose(); $graphics.Dispose(); $bitmap.Dispose()
}
& (Join-Path $PSScriptRoot 'build_icons.ps1')
