# RetroTerm Neon icon rendering (Windows PowerShell 5.1, System.Drawing).
# Source: shared/neon-icons.json (24-unit line icons). Dot-sourced by build-icons.ps1
# after icon-lib.ps1. Everything is drawn locally: no browser or SVG tool needed.
#
# Sizes: >= 32 px sit on a dark rounded tile with a soft glow; 16/24 px fill the
# canvas with slightly thicker strokes, no glow and no "x" (extra) details.

function ConvertFrom-HexColor([string]$hex) {
  $h = $hex.TrimStart('#')
  @([Convert]::ToInt32($h.Substring(0,2),16), [Convert]::ToInt32($h.Substring(2,2),16), [Convert]::ToInt32($h.Substring(4,2),16))
}

function Read-Neon([string]$path) {
  $j = Get-Content $path -Raw | ConvertFrom-Json
  $pal = @{}; foreach ($p in $j.palette.PSObject.Properties) { $pal[$p.Name] = ConvertFrom-HexColor $p.Value }
  $roles = @{}; foreach ($p in $j.roles.PSObject.Properties) { $roles[$p.Name] = $pal[$p.Value] }
  $icons = [ordered]@{}; foreach ($p in $j.icons.PSObject.Properties) { $icons[$p.Name] = @($p.Value) }
  [pscustomobject]@{ Palette = $pal; Roles = $roles; Stroke = [double]$j.stroke; Icons = $icons }
}

# SVG elliptical arc (no x-axis rotation; all neon arcs are unrotated) -> GDI+ AddArc
function Add-SvgArc($gp, [double]$x1, [double]$y1, [double]$rx, [double]$ry, [int]$fa, [int]$fs, [double]$x2, [double]$y2) {
  if (($x1 -eq $x2 -and $y1 -eq $y2)) { return }
  if ($rx -eq 0 -or $ry -eq 0) { $gp.AddLine([single]$x1, [single]$y1, [single]$x2, [single]$y2); return }
  $rx = [math]::Abs($rx); $ry = [math]::Abs($ry)
  $dx = ($x1 - $x2) / 2; $dy = ($y1 - $y2) / 2
  $lam = ($dx*$dx)/($rx*$rx) + ($dy*$dy)/($ry*$ry)
  if ($lam -gt 1) { $s = [math]::Sqrt($lam); $rx *= $s; $ry *= $s }
  $num = $rx*$rx*$ry*$ry - $rx*$rx*$dy*$dy - $ry*$ry*$dx*$dx
  $den = $rx*$rx*$dy*$dy + $ry*$ry*$dx*$dx
  $coef = [math]::Sqrt([math]::Max(0, $num / $den)); if ($fa -eq $fs) { $coef = -$coef }
  $cxp = $coef * $rx * $dy / $ry; $cyp = -$coef * $ry * $dx / $rx
  $cx = $cxp + ($x1 + $x2) / 2; $cy = $cyp + ($y1 + $y2) / 2
  $t1 = [math]::Atan2(($dy - $cyp) / $ry, ($dx - $cxp) / $rx) * 180 / [math]::PI
  $t2 = [math]::Atan2((-$dy - $cyp) / $ry, (-$dx - $cxp) / $rx) * 180 / [math]::PI
  $sweep = $t2 - $t1
  if ($fs -eq 0 -and $sweep -gt 0) { $sweep -= 360 } elseif ($fs -eq 1 -and $sweep -lt 0) { $sweep += 360 }
  $gp.AddArc([single]($cx - $rx), [single]($cy - $ry), [single](2*$rx), [single](2*$ry), [single]$t1, [single]$sweep)
}

# SVG path data (M L H V C A Z, absolute and relative) -> GraphicsPath
function ConvertTo-GdiPath([string]$d) {
  $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
  $q = New-Object 'System.Collections.Generic.Queue[string]'
  foreach ($m in [regex]::Matches($d, '[MmLlHhVvCcAaZz]|-?(?:\d+\.?\d*|\.\d+)')) { $q.Enqueue($m.Value) }
  $cmd = ''; $x = 0.0; $y = 0.0; $sx = 0.0; $sy = 0.0
  while ($q.Count -gt 0) {
    if ($q.Peek() -match '^[A-Za-z]$') {
      $cmd = $q.Dequeue()
      if ($cmd -ceq 'Z' -or $cmd -ceq 'z') { $gp.CloseFigure(); $x = $sx; $y = $sy; continue }
    }
    $rel = $cmd -cmatch '^[a-z]$'; $ox = if ($rel) { $x } else { 0.0 }; $oy = if ($rel) { $y } else { 0.0 }
    switch ($cmd.ToUpper()) {
      'M' { $x = $ox + [double]$q.Dequeue(); $y = $oy + [double]$q.Dequeue(); $gp.StartFigure(); $sx = $x; $sy = $y
            $cmd = if ($rel) { 'l' } else { 'L' } }
      'L' { $nx = $ox + [double]$q.Dequeue(); $ny = $oy + [double]$q.Dequeue()
            $gp.AddLine([single]$x, [single]$y, [single]$nx, [single]$ny); $x = $nx; $y = $ny }
      'H' { $nx = $ox + [double]$q.Dequeue(); $gp.AddLine([single]$x, [single]$y, [single]$nx, [single]$y); $x = $nx }
      'V' { $ny = $oy + [double]$q.Dequeue(); $gp.AddLine([single]$x, [single]$y, [single]$x, [single]$ny); $y = $ny }
      'C' { $c = 1..6 | ForEach-Object { [double]$q.Dequeue() }
            $gp.AddBezier([single]$x, [single]$y, [single]($ox+$c[0]), [single]($oy+$c[1]), [single]($ox+$c[2]), [single]($oy+$c[3]), [single]($ox+$c[4]), [single]($oy+$c[5]))
            $x = $ox + $c[4]; $y = $oy + $c[5] }
      'A' { $a = 1..7 | ForEach-Object { [double]$q.Dequeue() }
            $nx = $ox + $a[5]; $ny = $oy + $a[6]
            Add-SvgArc $gp $x $y $a[0] $a[1] ([int]$a[3]) ([int]$a[4]) $nx $ny; $x = $nx; $y = $ny }
      default { throw "neon: unsupported path command '$cmd' in: $d" }
    }
  }
  return $gp
}

function Add-RoundRect($gp, [double]$x, [double]$y, [double]$w, [double]$h, [double]$r) {
  $r = [math]::Min($r, [math]::Min($w, $h) / 2)
  if ($r -le 0) { $gp.AddRectangle((New-Object System.Drawing.RectangleF ([single]$x), ([single]$y), ([single]$w), ([single]$h))); return }
  $d = 2 * $r
  $gp.StartFigure()
  $gp.AddArc([single]$x, [single]$y, [single]$d, [single]$d, 180, 90)
  $gp.AddArc([single]($x+$w-$d), [single]$y, [single]$d, [single]$d, 270, 90)
  $gp.AddArc([single]($x+$w-$d), [single]($y+$h-$d), [single]$d, [single]$d, 0, 90)
  $gp.AddArc([single]$x, [single]($y+$h-$d), [single]$d, [single]$d, 90, 90)
  $gp.CloseFigure()
}

function Get-NeonElementPath($el) {
  if ($el.path) { return ConvertTo-GdiPath $el.path }
  $gp = New-Object System.Drawing.Drawing2D.GraphicsPath
  if ($el.rect) { $v = $el.rect; Add-RoundRect $gp $v[0] $v[1] $v[2] $v[3] $v[4] }
  elseif ($el.circle) { $v = $el.circle; $gp.AddEllipse([single]($v[0]-$v[2]), [single]($v[1]-$v[2]), [single](2*$v[2]), [single](2*$v[2])) }
  elseif ($el.ellipse) { $v = $el.ellipse; $gp.AddEllipse([single]($v[0]-$v[2]), [single]($v[1]-$v[3]), [single](2*$v[2]), [single](2*$v[3])) }
  else { throw 'neon: element has no shape' }
  return $gp
}

# Layout shared by the PNG and SVG renderers
function Get-NeonGeometry([int]$S, [bool]$tiles) {
  $small = $S -le 24
  $frac = if (-not $tiles -or $small) { 1.0 } elseif ($S -le 32) { 0.8 } else { 0.62 }
  $scale = $S * $frac / 24
  [pscustomobject]@{
    Small = $small; Tile = $tiles
    Scale = $scale; Off = ($S - 24 * $scale) / 2
    Rad = $S * 0.22; Edge = [math]::Max(1.0, $S / 96)
    StrokeUnits = if ($small) { 2.0 } else { $null }
    GlowPx = $S * 0.07
  }
}

function New-RoundPen($rgb, [int]$alpha, [double]$width) {
  $pen = New-Object System.Drawing.Pen ((C $rgb $alpha), [single]$width)
  $pen.StartCap = 'Round'; $pen.EndCap = 'Round'; $pen.LineJoin = 'Round'
  return $pen
}

function Render-NeonIcon($N, [string]$name, [int]$S, [bool]$tiles = $true, [bool]$glow = $true) {
  $geo = Get-NeonGeometry $S $tiles
  $bmp = New-Object System.Drawing.Bitmap $S, $S, ([System.Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g = [System.Drawing.Graphics]::FromImage($bmp)
  $g.SmoothingMode = 'AntiAlias'; $g.PixelOffsetMode = 'HighQuality'
  $g.Clear([System.Drawing.Color]::Transparent)
  if ($geo.Tile) {
    $tp = New-Object System.Drawing.Drawing2D.GraphicsPath
    $e = $geo.Edge / 2; Add-RoundRect $tp $e $e ($S - 2*$e) ($S - 2*$e) $geo.Rad
    $g.FillPath((New-Object System.Drawing.SolidBrush (C $N.Palette.tile)), $tp)
    if (-not $geo.Small) { $g.DrawPath((New-Object System.Drawing.Pen ((C $N.Palette.edge), [single]$geo.Edge)), $tp) }
    $tp.Dispose()
  }
  $units = if ($geo.StrokeUnits) { $geo.StrokeUnits } else { $N.Stroke }
  $w = $units * $geo.Scale
  $mx = New-Object System.Drawing.Drawing2D.Matrix ([single]$geo.Scale), 0, 0, ([single]$geo.Scale), ([single]$geo.Off), ([single]$geo.Off)
  $items = foreach ($el in $N.Icons[$name]) {
    if ($geo.Small -and $el.x) { continue }
    $gp = Get-NeonElementPath $el; $gp.Transform($mx)
    [pscustomobject]@{ Path = $gp; Rgb = $N.Roles[$el.r]; Fill = [bool]$el.f }
  }
  if ($glow -and -not $geo.Small) {
    foreach ($layer in @(@(1.0, 18), @(0.7, 26), @(0.45, 36), @(0.25, 50))) {
      foreach ($it in $items) {
        $pen = New-RoundPen $it.Rgb $layer[1] ($w + $geo.GlowPx * $layer[0]); $g.DrawPath($pen, $it.Path); $pen.Dispose()
      }
    }
  }
  foreach ($it in $items) {
    if ($it.Fill) { $b = New-Object System.Drawing.SolidBrush (C $it.Rgb); $g.FillPath($b, $it.Path); $b.Dispose() }
    else { $pen = New-RoundPen $it.Rgb 255 $w; $g.DrawPath($pen, $it.Path); $pen.Dispose() }
    $it.Path.Dispose()
  }
  $g.Dispose()
  return $bmp
}

function ConvertTo-NeonSvgElement($el, [string]$color) {
  $paint = if ($el.f) { "fill=`"$color`" stroke=`"none`"" } else { "stroke=`"$color`"" }
  if ($el.path) { return "<path d=`"$($el.path)`" $paint/>" }
  if ($el.rect) { $v = $el.rect; return "<rect x=`"$($v[0])`" y=`"$($v[1])`" width=`"$($v[2])`" height=`"$($v[3])`" rx=`"$($v[4])`" $paint/>" }
  if ($el.circle) { $v = $el.circle; return "<circle cx=`"$($v[0])`" cy=`"$($v[1])`" r=`"$($v[2])`" $paint/>" }
  $v = $el.ellipse; return "<ellipse cx=`"$($v[0])`" cy=`"$($v[1])`" rx=`"$($v[2])`" ry=`"$($v[3])`" $paint/>"
}

# Scalable SVG matching the 256 px render (blur stands in for the layered glow strokes)
function Save-NeonSvg($N, [string]$name, [string]$path, [bool]$tiles = $true, [bool]$glow = $true) {
  $S = 256; $geo = Get-NeonGeometry $S $tiles
  $inv = [Globalization.CultureInfo]::InvariantCulture
  $f = { param($v) ([double]$v).ToString('0.###', $inv) }
  $els = ($N.Icons[$name] | ForEach-Object { ConvertTo-NeonSvgElement $_ (Hex $N.Roles[$_.r]) }) -join ''
  $sb = New-Object Text.StringBuilder
  [void]$sb.AppendLine("<svg xmlns=`"http://www.w3.org/2000/svg`" width=`"$S`" height=`"$S`" viewBox=`"0 0 $S $S`">")
  if ($glow) { [void]$sb.AppendLine("  <defs><filter id=`"glow`" x=`"-50%`" y=`"-50%`" width=`"200%`" height=`"200%`"><feGaussianBlur stdDeviation=`"$(& $f ($geo.GlowPx / 2.5 / $geo.Scale))`"/></filter></defs>") }
  if ($geo.Tile) {
    $e = $geo.Edge / 2
    [void]$sb.AppendLine("  <rect x=`"$(& $f $e)`" y=`"$(& $f $e)`" width=`"$(& $f ($S - 2*$e))`" height=`"$(& $f ($S - 2*$e))`" rx=`"$(& $f $geo.Rad)`" fill=`"$(Hex $N.Palette.tile)`" stroke=`"$(Hex $N.Palette.edge)`" stroke-width=`"$(& $f $geo.Edge)`"/>")
  }
  [void]$sb.AppendLine("  <g transform=`"translate($(& $f $geo.Off) $(& $f $geo.Off)) scale($(& $f $geo.Scale))`" fill=`"none`" stroke-width=`"$($N.Stroke)`" stroke-linecap=`"round`" stroke-linejoin=`"round`">")
  if ($glow) { [void]$sb.AppendLine("    <g filter=`"url(#glow)`" opacity=`"0.85`" stroke-width=`"$(& $f ($N.Stroke + $geo.GlowPx * 0.45 / $geo.Scale))`">$els</g>") }
  [void]$sb.AppendLine("    $els")
  [void]$sb.AppendLine('  </g>')
  [void]$sb.AppendLine('</svg>')
  [IO.File]::WriteAllText($path, $sb.ToString().Replace("`r`n", "`n"), (New-Object Text.UTF8Encoding($false)))
}
