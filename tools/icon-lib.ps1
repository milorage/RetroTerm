# RetroTerm icon rendering library (Windows PowerShell 5.1, System.Drawing).
# Dot-sourced by build-icons.ps1.

Add-Type -AssemblyName System.Drawing

$script:THEMES = [ordered]@{
  green = @{ Fg = @(51,255,102); Dim = @(25,130,55); Bg = @(4,14,6);  Name = 'Green' }
  amber = @{ Fg = @(255,176,0);  Dim = @(150,95,0);  Bg = @(16,9,0);  Name = 'Amber' }
}

function Read-Grids([string]$path) {
  $j = Get-Content $path -Raw | ConvertFrom-Json
  $out = @{ weather = [ordered]@{}; apps = [ordered]@{} }
  foreach ($s in 'weather','apps') {
    foreach ($p in $j.$s.PSObject.Properties) { $out[$s][$p.Name] = @($p.Value) }
  }
  return $out
}

function C($rgb, $a = 255) { [System.Drawing.Color]::FromArgb($a, $rgb[0], $rgb[1], $rgb[2]) }
function Hex($rgb) { '#{0:X2}{1:X2}{2:X2}' -f $rgb[0], $rgb[1], $rgb[2] }

# Tile geometry shared by the PNG and SVG renderers
function Get-TileGeometry([int]$S) {
  $tile = $S -ge 48
  $border = if ($tile) { [math]::Floor($S * 0.20) } else { 0 }
  $cell = [math]::Max(1, [math]::Floor(($S - $border) / 16))
  $gap = if ($cell -ge 20) { [math]::Floor($cell / 8) } elseif ($cell -ge 12) { 2 } elseif ($cell -ge 3) { 1 } else { 0 }
  [pscustomobject]@{
    Tile = $tile; Cell = $cell; Gap = $gap
    Pad = [math]::Floor(($S - $cell * 16) / 2)
    Rad = [math]::Max(2, [math]::Floor($S * 0.14))
    Pen = [math]::Max(1, [math]::Floor($S / 48))
    GlowPad = [math]::Max(1, [math]::Floor($cell / 2))
    ScanStep = [math]::Max(3, [math]::Floor($S / 64) * 3)
  }
}

# App/folder icon: dark CRT tile, glow, dot-matrix pixels, scanlines
function Render-Icon($grid, [int]$S, $th) {
  $geo = Get-TileGeometry $S
  $cell = $geo.Cell; $gap = $geo.Gap; $pad = $geo.Pad
  $bmp = New-Object System.Drawing.Bitmap $S, $S, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'
  $g.Clear([System.Drawing.Color]::Transparent)

  $rad = $geo.Rad
  $path = New-Object System.Drawing.Drawing2D.GraphicsPath
  $w = $S - 1
  $path.AddArc(0, 0, $rad*2, $rad*2, 180, 90)
  $path.AddArc($w - $rad*2, 0, $rad*2, $rad*2, 270, 90)
  $path.AddArc($w - $rad*2, $w - $rad*2, $rad*2, $rad*2, 0, 90)
  $path.AddArc(0, $w - $rad*2, $rad*2, $rad*2, 90, 90)
  $path.CloseFigure()
  $g.FillPath((New-Object System.Drawing.SolidBrush (C $th.Bg 245)), $path)
  if ($geo.Tile) { $g.DrawPath((New-Object System.Drawing.Pen ((C $th.Fg 150), $geo.Pen)), $path) }
  $g.SmoothingMode = 'None'

  if ($cell -ge 3) {
    $gb = New-Object System.Drawing.SolidBrush (C $th.Fg 38)
    $gp = $geo.GlowPad
    for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
      if ($grid[$y][$x] -eq '#') { $g.FillRectangle($gb, $pad + $x*$cell - $gp, $pad + $y*$cell - $gp, $cell + 2*$gp - $gap, $cell + 2*$gp - $gap) }
    } }
  }
  $fb = New-Object System.Drawing.SolidBrush (C $th.Fg)
  $db = New-Object System.Drawing.SolidBrush (C $th.Dim)
  for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
    $ch = $grid[$y][$x]
    $b = if ($ch -eq '#') { $fb } elseif ($ch -eq '+') { $db } else { $null }
    if ($b) { $g.FillRectangle($b, $pad + $x*$cell, $pad + $y*$cell, $cell - $gap, $cell - $gap) }
  } }
  if ($S -ge 64) {
    $sb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(55, 0, 0, 0))
    $step = $geo.ScanStep
    $g.SetClip($path)
    for ($y = 2; $y -lt $S; $y += $step) { $g.FillRectangle($sb, 0, $y, $S, [math]::Max(1, [math]::Floor($step / 3))) }
    $g.ResetClip()
  }
  $g.Dispose()
  return $bmp
}

# Weather icon for Rainmeter: white/grey dots on transparent (tinted at runtime)
function Render-Plain($grid, [int]$cell, [int]$gap) {
  $size = 16 * $cell
  $bmp = New-Object System.Drawing.Bitmap $size, $size, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.Clear([System.Drawing.Color]::Transparent)
  $full = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255,255,255,255))
  $dim  = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(255,120,120,120))
  for ($y = 0; $y -lt 16; $y++) {
    $row = $grid[$y]
    for ($x = 0; $x -lt $row.Length; $x++) {
      $c = $row[$x]
      $b = if ($c -eq '#') { $full } elseif ($c -eq '+') { $dim } else { $null }
      if ($b) { $g.FillRectangle($b, $x*$cell, $y*$cell, $cell-$gap, $cell-$gap) }
    }
  }
  $g.Dispose()
  return $bmp
}

function Get-PngBytes($bmp) { $ms = New-Object IO.MemoryStream; $bmp.Save($ms, [System.Drawing.Imaging.ImageFormat]::Png); return ,($ms.ToArray()) }

function Save-Ico($bitmaps, [string]$path) {
  $pngs = foreach ($b in $bitmaps) { ,(Get-PngBytes $b) }
  $fs = [IO.File]::Create($path); $bw = New-Object IO.BinaryWriter $fs
  $bw.Write([uint16]0); $bw.Write([uint16]1); $bw.Write([uint16]$bitmaps.Count)
  $offset = 6 + 16 * $bitmaps.Count
  for ($i = 0; $i -lt $bitmaps.Count; $i++) {
    $s = $bitmaps[$i].Width
    $bw.Write([byte]($(if ($s -ge 256) { 0 } else { $s }))); $bw.Write([byte]($(if ($s -ge 256) { 0 } else { $s })))
    $bw.Write([byte]0); $bw.Write([byte]0); $bw.Write([uint16]1); $bw.Write([uint16]32)
    $bw.Write([uint32]$pngs[$i].Length); $bw.Write([uint32]$offset)
    $offset += $pngs[$i].Length
  }
  foreach ($p in $pngs) { $bw.Write($p) }
  $bw.Close()
}

# macOS .icns: PNG-based entries (macOS 10.7+)
$script:ICNS_TYPES = [ordered]@{ icp4 = 16; icp5 = 32; icp6 = 64; ic07 = 128; ic08 = 256; ic09 = 512; ic10 = 1024; ic11 = 32; ic12 = 64; ic13 = 256; ic14 = 512 }
function Write-BE32($bw, [uint32]$v) { $b = [BitConverter]::GetBytes($v); [Array]::Reverse($b); $bw.Write($b) }
function Save-Icns($grid, $th, [string]$path) {
  $pngs = @{}
  foreach ($s in $script:ICNS_TYPES.Values) {
    if (-not $pngs.ContainsKey($s)) { $bmp = Render-Icon $grid $s $th; $pngs[$s] = Get-PngBytes $bmp; $bmp.Dispose() }
  }
  Save-IcnsPngs $pngs $path
}
# $pngs: PNG bytes keyed by pixel size (every size in ICNS_TYPES)
function Save-IcnsPngs([hashtable]$pngs, [string]$path) {
  $entries = foreach ($t in $script:ICNS_TYPES.Keys) { [pscustomobject]@{ Type = $t; Data = $pngs[$script:ICNS_TYPES[$t]] } }
  $total = 8; foreach ($e in $entries) { $total += 8 + $e.Data.Length }
  $fs = [IO.File]::Create($path); $bw = New-Object IO.BinaryWriter $fs
  $bw.Write([Text.Encoding]::ASCII.GetBytes('icns')); Write-BE32 $bw $total
  foreach ($e in $entries) { $bw.Write([Text.Encoding]::ASCII.GetBytes($e.Type)); Write-BE32 $bw (8 + $e.Data.Length); $bw.Write($e.Data) }
  $bw.Close()
}

# Scalable SVG matching the 256px tile render
function Save-Svg($grid, $th, [string]$path) {
  $S = 256; $geo = Get-TileGeometry $S
  $fg = Hex $th.Fg; $dim = Hex $th.Dim; $bg = Hex $th.Bg
  $cs = $geo.Cell - $geo.Gap
  $sb = New-Object Text.StringBuilder
  [void]$sb.AppendLine('<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">')
  [void]$sb.AppendLine('  <defs>')
  [void]$sb.AppendLine("    <clipPath id=`"t`"><rect x=`"0.5`" y=`"0.5`" width=`"255`" height=`"255`" rx=`"$($geo.Rad)`"/></clipPath>")
  [void]$sb.AppendLine("    <pattern id=`"scan`" width=`"$S`" height=`"$($geo.ScanStep)`" patternUnits=`"userSpaceOnUse`"><rect y=`"2`" width=`"$S`" height=`"$([math]::Max(1,[math]::Floor($geo.ScanStep/3)))`" fill=`"#000`" fill-opacity=`"0.22`"/></pattern>")
  [void]$sb.AppendLine('    <filter id="glow" x="-10%" y="-10%" width="120%" height="120%"><feGaussianBlur stdDeviation="3"/></filter>')
  [void]$sb.AppendLine('  </defs>')
  [void]$sb.AppendLine("  <rect x=`"0.5`" y=`"0.5`" width=`"255`" height=`"255`" rx=`"$($geo.Rad)`" fill=`"$bg`" fill-opacity=`"0.96`" stroke=`"$fg`" stroke-opacity=`"0.59`" stroke-width=`"$($geo.Pen)`"/>")
  $bright = New-Object Text.StringBuilder; $dimmed = New-Object Text.StringBuilder
  for ($y = 0; $y -lt 16; $y++) { for ($x = 0; $x -lt 16; $x++) {
    $ch = $grid[$y][$x]
    $r = "<rect x=`"$($geo.Pad + $x*$geo.Cell)`" y=`"$($geo.Pad + $y*$geo.Cell)`" width=`"$cs`" height=`"$cs`"/>"
    if ($ch -eq '#') { [void]$bright.Append($r) } elseif ($ch -eq '+') { [void]$dimmed.Append($r) }
  } }
  [void]$sb.AppendLine("  <g fill=`"$fg`" fill-opacity=`"0.45`" filter=`"url(#glow)`">$bright</g>")
  [void]$sb.AppendLine("  <g fill=`"$fg`">$bright</g>")
  [void]$sb.AppendLine("  <g fill=`"$dim`">$dimmed</g>")
  [void]$sb.AppendLine("  <rect width=`"$S`" height=`"$S`" fill=`"url(#scan)`" clip-path=`"url(#t)`"/>")
  [void]$sb.AppendLine('</svg>')
  [IO.File]::WriteAllText($path, $sb.ToString(), (New-Object Text.UTF8Encoding($false)))
}
