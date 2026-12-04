# RetroTerm icon builder - one source (shared/icon-grids.json), every platform.
#
#   powershell -ExecutionPolicy Bypass -File build-icons.ps1                 # everything
#   powershell -ExecutionPolicy Bypass -File build-icons.ps1 -Targets windows
#
# Targets:
#   windows  Rainmeter weather PNGs + .ico pack (green/amber/neon) + preview sheets
#   macos    .icns files (green/amber/neon)
#   linux    freedesktop icon themes RetroTerm-Green / -Amber / -Neon (PNG + SVG)
#
# The neon set is line art from shared/neon-icons.json (tools/neon-lib.ps1).
# -NeonNoTiles drops its dark background tile, -NeonNoGlow its glow.
#   data     grid data for the macOS (grids.js) and Linux (grids.lua) widgets
param(
  [string[]]$Targets = @('windows','macos','linux','data'),
  [string]$Root = (Split-Path $PSScriptRoot -Parent),
  [string]$RainmeterResources = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'Rainmeter\Skins\RetroTerm\@Resources'),
  [switch]$NeonNoTiles,
  [switch]$NeonNoGlow
)
$ErrorActionPreference = 'Stop'
$Targets = @($Targets | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim().ToLower() } | Where-Object { $_ })
. (Join-Path $PSScriptRoot 'icon-lib.ps1')
$G = Read-Grids (Join-Path $Root 'shared\icon-grids.json')
. (Join-Path $PSScriptRoot 'neon-lib.ps1')
$Neon = Read-Neon (Join-Path $Root 'shared\neon-icons.json')
$NeonTiles = -not $NeonNoTiles; $NeonGlow = -not $NeonNoGlow
$missing = @($G.apps.Keys | Where-Object { -not $Neon.Icons.Contains($_) })
if ($missing) { throw "neon-icons.json is missing: $($missing -join ', ')" }
$utf8 = New-Object Text.UTF8Encoding($false)

# Linux icon-theme names -> our grid. Only what was themed on Windows:
# the five user folders, terminals (Claude Terminal) and SomaFM.
$LINUX_MAP = [ordered]@{
  places = [ordered]@{
    'folder-documents' = 'folder-documents'; 'folder-download' = 'folder-downloads'; 'folder-downloads' = 'folder-downloads'
    'folder-pictures' = 'folder-pictures'; 'folder-music' = 'folder-music'; 'folder-videos' = 'folder-videos'
    'folder-video' = 'folder-videos'
  }
  apps = [ordered]@{
    'utilities-terminal' = 'terminal'; 'org.gnome.Terminal' = 'terminal'; 'org.gnome.Console' = 'terminal'
    'org.gnome.Ptyxis' = 'terminal'; 'org.kde.konsole' = 'terminal'; 'konsole' = 'terminal'; 'kitty' = 'terminal'
    'Alacritty' = 'terminal'; 'org.wezfurlong.wezterm' = 'terminal'; 'com.mitchellh.ghostty' = 'terminal'
    'xfce4-terminal' = 'terminal'; 'org.xfce.terminal' = 'terminal'; 'mate-terminal' = 'terminal'; 'terminator' = 'terminal'
    'qterminal' = 'terminal'; 'lxterminal' = 'terminal'; 'cool-retro-term' = 'terminal'; 'xterm' = 'terminal'
    'retroterm-claude' = 'terminal'; 'retroterm-somafm' = 'radio'
  }
}
$PNG_SIZES = 16,22,24,32,48,64,128,256

if ($Targets -contains 'windows') {
  # Rainmeter weather icons (tinted at runtime)
  $wx = Join-Path $RainmeterResources 'Images\wx'
  New-Item -ItemType Directory -Force $wx | Out-Null
  foreach ($k in $G.weather.Keys) {
    $b = Render-Plain $G.weather[$k] 5 1; $b.Save((Join-Path $wx "$k.png"), [System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
    $b = Render-Plain $G.weather[$k] 3 1; $b.Save((Join-Path $wx "$k-sm.png"), [System.Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
  }
  # .ico pack
  $icoRoot = Join-Path $RainmeterResources 'Icons'
  foreach ($tn in $THEMES.Keys) {
    $th = $THEMES[$tn]; $dir = Join-Path $icoRoot $tn
    New-Item -ItemType Directory -Force $dir | Out-Null
    foreach ($k in $G.apps.Keys) {
      $bmps = foreach ($s in 256,128,64,48,32,24,16) { Render-Icon $G.apps[$k] $s $th }
      Save-Ico $bmps (Join-Path $dir "$k.ico"); $bmps | ForEach-Object { $_.Dispose() }
    }
    $names = @($G.apps.Keys); $cols = 7; $rows = [math]::Ceiling($names.Count / $cols)
    $sheet = New-Object System.Drawing.Bitmap ($cols * 150 + 10), ($rows * 190 + 10)
    $sg = [System.Drawing.Graphics]::FromImage($sheet); $sg.Clear([System.Drawing.Color]::FromArgb(24, 24, 28))
    $font = New-Object System.Drawing.Font 'Consolas', 9
    $tb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(200, 200, 200))
    for ($n = 0; $n -lt $names.Count; $n++) {
      $cx = 10 + ($n % $cols) * 150; $cy = 10 + [math]::Floor($n / $cols) * 190
      $big = Render-Icon $G.apps[$names[$n]] 128 $th; $sg.DrawImage($big, $cx, $cy); $big.Dispose()
      $sm = Render-Icon $G.apps[$names[$n]] 32 $th; $sg.DrawImage($sm, $cx + 96, $cy + 136); $sm.Dispose()
      $sg.DrawString($names[$n], $font, $tb, $cx, $cy + 140)
    }
    $sheet.Save((Join-Path $icoRoot "preview-$tn.png")); $sg.Dispose(); $sheet.Dispose()
  }
  # Neon set
  $dir = Join-Path $icoRoot 'neon'; New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($k in $G.apps.Keys) {
    $bmps = foreach ($s in 256,128,64,48,32,24,16) { Render-NeonIcon $Neon $k $s $NeonTiles $NeonGlow }
    Save-Ico $bmps (Join-Path $dir "$k.ico"); $bmps | ForEach-Object { $_.Dispose() }
  }
  $names = @($G.apps.Keys); $cols = 7; $rows = [math]::Ceiling($names.Count / $cols)
  $sheet = New-Object System.Drawing.Bitmap ($cols * 170 + 20), ($rows * 200 + 20)
  $sg = [System.Drawing.Graphics]::FromImage($sheet); $sg.Clear([System.Drawing.Color]::FromArgb(12, 3, 22))
  $font = New-Object System.Drawing.Font 'Consolas', 9
  $tb = New-Object System.Drawing.SolidBrush ([System.Drawing.Color]::FromArgb(183, 168, 212))
  for ($n = 0; $n -lt $names.Count; $n++) {
    $cx = 20 + ($n % $cols) * 170; $cy = 20 + [math]::Floor($n / $cols) * 200
    $big = Render-NeonIcon $Neon $names[$n] 128 $NeonTiles $NeonGlow; $sg.DrawImage($big, $cx, $cy); $big.Dispose()
    $x = $cx + 136
    $y = $cy + 16; foreach ($s in 24,16) { $sm = Render-NeonIcon $Neon $names[$n] $s $NeonTiles $NeonGlow; $sg.DrawImage($sm, $x, $y); $sm.Dispose(); $y += $s + 16 }
    $sg.DrawString($names[$n], $font, $tb, $cx, $cy + 150)
  }
  $sheet.Save((Join-Path $icoRoot 'preview-neon.png')); $sg.Dispose(); $sheet.Dispose()
  "windows: $($G.weather.Count) weather icons, $($G.apps.Count) x 3 .ico"
}

if ($Targets -contains 'macos') {
  foreach ($tn in $THEMES.Keys) {
    $dir = Join-Path $Root "macos\icons\$tn"; New-Item -ItemType Directory -Force $dir | Out-Null
    foreach ($k in $G.apps.Keys) { Save-Icns $G.apps[$k] $THEMES[$tn] (Join-Path $dir "$k.icns") }
  }
  $dir = Join-Path $Root "macos\icons\neon"; New-Item -ItemType Directory -Force $dir | Out-Null
  foreach ($k in $G.apps.Keys) {
    $pngs = @{}
    foreach ($s in $ICNS_TYPES.Values) { if (-not $pngs.ContainsKey($s)) { $b = Render-NeonIcon $Neon $k $s $NeonTiles $NeonGlow; $pngs[$s] = Get-PngBytes $b; $b.Dispose() } }
    Save-IcnsPngs $pngs (Join-Path $dir "$k.icns")
  }
  "macos: $($G.apps.Count) x 3 .icns"
}

if ($Targets -contains 'linux') {
  foreach ($tn in @($THEMES.Keys) + 'neon') {
    $isNeon = $tn -eq 'neon'
    $th = if ($isNeon) { @{ Name = 'Neon' } } else { $THEMES[$tn] }; $themeName = "RetroTerm-$($th.Name)"
    $base = Join-Path $Root "linux\icons\$themeName"
    if (Test-Path $base) { Remove-Item $base -Recurse -Force }
    $dirs = @()
    foreach ($ctx in $LINUX_MAP.Keys) {
      $sv = Join-Path $base "scalable\$ctx"; New-Item -ItemType Directory -Force $sv | Out-Null; $dirs += "scalable/$ctx"
      foreach ($s in $PNG_SIZES) { New-Item -ItemType Directory -Force (Join-Path $base "${s}x$s\$ctx") | Out-Null; $dirs += "${s}x$s/$ctx" }
      $rendered = @{}
      foreach ($name in $LINUX_MAP[$ctx].Keys) {
        $src = $LINUX_MAP[$ctx][$name]
        if (-not $rendered.ContainsKey($src)) {
          $tmpSvg = Join-Path $sv "$src.svg.tmp"
          if ($isNeon) { Save-NeonSvg $Neon $src $tmpSvg $NeonTiles $NeonGlow } else { Save-Svg $G.apps[$src] $th $tmpSvg }
          $pngs = @{}
          foreach ($s in $PNG_SIZES) {
            $b = if ($isNeon) { Render-NeonIcon $Neon $src $s $NeonTiles $NeonGlow } else { Render-Icon $G.apps[$src] $s $th }
            $pngs[$s] = Get-PngBytes $b; $b.Dispose()
          }
          $rendered[$src] = @{ Svg = [IO.File]::ReadAllText($tmpSvg); Png = $pngs }; Remove-Item $tmpSvg
        }
        [IO.File]::WriteAllText((Join-Path $sv "$name.svg"), $rendered[$src].Svg, $utf8)
        foreach ($s in $PNG_SIZES) { [IO.File]::WriteAllBytes((Join-Path $base "${s}x$s\$ctx\$name.png"), $rendered[$src].Png[$s]) }
      }
    }
    $ctxName = @{ places = 'Places'; apps = 'Applications' }
    $idx = New-Object Text.StringBuilder
    [void]$idx.AppendLine('[Icon Theme]')
    [void]$idx.AppendLine("Name=RetroTerm $($th.Name)")
    if ($isNeon) { [void]$idx.AppendLine('Comment=Neon line icons (lime/cyan/magenta) for user folders and terminals') }
    else { [void]$idx.AppendLine("Comment=Dot-matrix phosphor icons for user folders and terminals ($($th.Name.ToLower()))") }
    [void]$idx.AppendLine('Inherits=@INHERITS@')
    [void]$idx.AppendLine('Directories=' + ($dirs -join ','))
    [void]$idx.AppendLine('')
    foreach ($d in $dirs) {
      $parts = $d.Split('/'); [void]$idx.AppendLine("[$d]")
      if ($parts[0] -eq 'scalable') { [void]$idx.AppendLine('Size=64'); [void]$idx.AppendLine('MinSize=8'); [void]$idx.AppendLine('MaxSize=1024'); [void]$idx.AppendLine('Type=Scalable') }
      else { [void]$idx.AppendLine("Size=$($parts[0].Split('x')[0])"); [void]$idx.AppendLine('Type=Fixed') }
      [void]$idx.AppendLine("Context=$($ctxName[$parts[1]])"); [void]$idx.AppendLine('')
    }
    [IO.File]::WriteAllText((Join-Path $base 'index.theme.in'), $idx.ToString().Replace("`r`n", "`n"), $utf8)
  }
  "linux: icon themes RetroTerm-Green / RetroTerm-Amber / RetroTerm-Neon"
}

if ($Targets -contains 'data') {
  # macOS widget data (ES module)
  $js = New-Object Text.StringBuilder
  [void]$js.AppendLine('// Generated by tools/build-icons.ps1 from shared/icon-grids.json - do not edit by hand.')
  [void]$js.AppendLine('export const GRIDS = {')
  foreach ($s in 'weather','apps') {
    [void]$js.AppendLine("  ${s}: {")
    foreach ($k in $G[$s].Keys) { [void]$js.AppendLine("    `"$k`": [" + (($G[$s][$k] | ForEach-Object { "`"$_`"" }) -join ',') + '],') }
    [void]$js.AppendLine('  },')
  }
  [void]$js.AppendLine('};')
  $jsDir = Join-Path $Root 'macos\retroterm.widget\lib'; New-Item -ItemType Directory -Force $jsDir | Out-Null
  [IO.File]::WriteAllText((Join-Path $jsDir 'grids.js'), $js.ToString().Replace("`r`n", "`n"), $utf8)
  # Tauri app (same module)
  $appUi = Join-Path $Root 'app\ui'
  if (Test-Path $appUi) { [IO.File]::WriteAllText((Join-Path $appUi 'grids.js'), $js.ToString().Replace("`r`n", "`n"), $utf8) }
  # Linux widget data (Lua table)
  $lua = New-Object Text.StringBuilder
  [void]$lua.AppendLine('-- Generated by tools/build-icons.ps1 from shared/icon-grids.json - do not edit by hand.')
  [void]$lua.AppendLine('return {')
  foreach ($s in 'weather','apps') {
    [void]$lua.AppendLine("  $s = {")
    foreach ($k in $G[$s].Keys) { [void]$lua.AppendLine("    [`"$k`"] = {" + (($G[$s][$k] | ForEach-Object { "`"$_`"" }) -join ',') + '},') }
    [void]$lua.AppendLine('  },')
  }
  [void]$lua.AppendLine('}')
  $luaDir = Join-Path $Root 'linux\lua'; New-Item -ItemType Directory -Force $luaDir | Out-Null
  [IO.File]::WriteAllText((Join-Path $luaDir 'grids.lua'), $lua.ToString().Replace("`r`n", "`n"), $utf8)
  "data: grids.js (macOS widget + app) + grids.lua"
}
