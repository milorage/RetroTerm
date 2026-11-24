# Generates RetroTerm themes for media players from shared/palette.json.
#   powershell -ExecutionPolicy Bypass -File build-player-themes.ps1
# Output: players\musikcube\retroterm_<theme>.json  (copy into musikcube's "themes" folder)
param([string]$Root = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
$P = Get-Content (Join-Path $Root 'shared\palette.json') -Raw | ConvertFrom-Json
$utf8 = New-Object Text.UTF8Encoding($false)
function W($path, $text) { New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null; [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8) }
function Rgb($hex) { $h = $hex.TrimStart('#'); ,@([Convert]::ToInt32($h.Substring(0,2),16), [Convert]::ToInt32($h.Substring(2,2),16), [Convert]::ToInt32($h.Substring(4,2),16)) }

# nearest xterm-256 color (musikcube falls back to it on terminals without true color)
$x256 = @()
$std = '000000','800000','008000','808000','000080','800080','008080','c0c0c0','808080','ff0000','00ff00','ffff00','0000ff','ff00ff','00ffff','ffffff'
foreach ($s in $std) { $x256 += ,(Rgb $s) }
$lv = 0, 95, 135, 175, 215, 255
foreach ($r in $lv) { foreach ($g in $lv) { foreach ($b in $lv) { $x256 += ,@($r, $g, $b) } } }
for ($i = 0; $i -lt 24; $i++) { $v = 8 + 10 * $i; $x256 += ,@($v, $v, $v) }
function Pal($hex) {
  $c = Rgb $hex; $best = 0; $bd = [double]::MaxValue
  for ($i = 16; $i -lt 256; $i++) {   # skip 0-15: terminals redefine those
    $d = [math]::Pow($c[0]-$x256[$i][0],2) + [math]::Pow($c[1]-$x256[$i][1],2) + [math]::Pow($c[2]-$x256[$i][2],2)
    if ($d -lt $bd) { $bd = $d; $best = $i }
  }
  $best
}

$themes = @($P.PSObject.Properties | Where-Object { $_.Name -notlike '$*' } | ForEach-Object Name)
foreach ($theme in $themes) {
  $u = $P.$theme.ui; $t = $P.$theme.terminal; $a = @($t.ansi)
  $fg = $u.fg; $dim = $u.dim; $bg = $u.bg; $warn = $u.warn
  $sel = $t.selection      # dark tint of the main color
  $hi = $a[15]             # brightest tint: focus
  $play = $a[11]           # now playing
  # Phosphor look: everything in the one color, focus brighter, cursor bar in reverse video (like the news ticker)
  $map = [ordered]@{
    background = $bg; foreground = $fg
    frame_focused = $hi; frame_important = $fg
    text_focused = $hi; text_active = $play; text_disabled = $dim; text_hidden = $sel; text_warning = $a[3]; text_error = $warn
    overlay_background = $bg; overlay_foreground = $fg; overlay_border = $dim; overlay_focused_border = $hi; overlay_focused_text = $hi
    shortcuts_background = $sel; shortcuts_foreground = $fg; shortcuts_background_focused = $fg; shortcuts_foreground_focused = $bg
    button_background_normal = $sel; button_foreground_normal = $fg; button_background_active = $fg; button_foreground_active = $bg
    header_background = $sel; header_foreground = $hi; footer_background = $sel; footer_foreground = $hi
    banner_background = $fg; banner_foreground = $bg
    list_header_background = $bg; list_header_foreground = $hi
    list_header_highlighted_background = $hi; list_header_highlighted_foreground = $bg
    list_item_highlighted_background = $fg; list_item_highlighted_foreground = $bg
    list_item_active_background = $sel; list_item_active_foreground = $play
    list_item_active_highlighted_background = $play; list_item_active_highlighted_foreground = $bg
  }
  $Cap = (Get-Culture).TextInfo.ToTitleCase($theme)
  $lines = foreach ($k in $map.Keys) { "    `"$k`": { `"hex`": `"$($map[$k].ToLower())`", `"palette`": $(Pal $map[$k]) }" }
  $json = "{`n  `"name`": `"RetroTerm $Cap`",`n  `"schemaVersion`": 1,`n  `"colors`": {`n" + ($lines -join ",`n") + "`n  }`n}`n"
  W (Join-Path $Root "players\musikcube\retroterm_$theme.json") $json
}
"musikcube themes: " + ($themes -join ', ')
