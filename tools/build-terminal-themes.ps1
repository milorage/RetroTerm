# Generates the Claude-terminal color schemes for every terminal from shared/palette.json.
#   powershell -ExecutionPolicy Bypass -File build-terminal-themes.ps1
param([string]$Root = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
$P = Get-Content (Join-Path $Root 'shared\palette.json') -Raw | ConvertFrom-Json
$utf8 = New-Object Text.UTF8Encoding($false)
function W($path, $text) { New-Item -ItemType Directory -Force (Split-Path $path) | Out-Null; [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n"), $utf8) }
function Rgb($hex) { $h = $hex.TrimStart('#'); ,@([Convert]::ToInt32($h.Substring(0,2),16), [Convert]::ToInt32($h.Substring(2,2),16), [Convert]::ToInt32($h.Substring(4,2),16)) }
$names = @('black','red','green','yellow','blue','magenta','cyan','white')

$mac = Join-Path $Root 'macos\terminal'; $lin = Join-Path $Root 'linux\terminal'; $win = Join-Path $Root 'windows'
$dyn = @(); $dynShell = @()
$themes = @($P.PSObject.Properties | Where-Object { $_.Name -notlike '$*' } | ForEach-Object Name)   # every theme in palette.json
foreach ($theme in $themes) {
  $t = $P.$theme.terminal; $Cap = (Get-Culture).TextInfo.ToTitleCase($theme)
  $a = @($t.ansi)
  $bold = $(if ($t.bold) { $t.bold } else { $a[10] })   # bold text color; defaults to bright green (ANSI 10)

  # ---------- iTerm2 .itermcolors ----------
  function ItermColor($key, $hex) {
    $c = Rgb $hex
    "  <key>$key</key>`n  <dict>`n    <key>Color Space</key><string>sRGB</string>`n" +
    ("    <key>Red Component</key><real>{0:0.######}</real>`n    <key>Green Component</key><real>{1:0.######}</real>`n    <key>Blue Component</key><real>{2:0.######}</real>`n" -f ($c[0]/255), ($c[1]/255), ($c[2]/255)) +
    "    <key>Alpha Component</key><real>1</real>`n  </dict>`n"
  }
  $plist = "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<!DOCTYPE plist PUBLIC `"-//Apple//DTD PLIST 1.0//EN`" `"http://www.apple.com/DTDs/PropertyList-1.0.dtd`">`n<plist version=`"1.0`">`n<dict>`n"
  for ($i = 0; $i -lt 16; $i++) { $plist += ItermColor "Ansi $i Color" $a[$i] }
  $plist += ItermColor 'Background Color' $t.background
  $plist += ItermColor 'Foreground Color' $t.foreground
  $plist += ItermColor 'Bold Color' $bold
  $plist += ItermColor 'Cursor Color' $t.cursor
  $plist += ItermColor 'Cursor Text Color' $t.background
  $plist += ItermColor 'Selection Color' $t.selection
  $plist += ItermColor 'Selected Text Color' $a[15]
  $plist += "</dict>`n</plist>`n"
  W (Join-Path $mac "RetroTerm-$Cap.itermcolors") $plist

  # iTerm2 dynamic profiles (colors + font): one runs claude, one is a normal shell
  function DynColor($hex) { $c = Rgb $hex; [ordered]@{ 'Color Space' = 'sRGB'; 'Red Component' = [math]::Round($c[0]/255,6); 'Green Component' = [math]::Round($c[1]/255,6); 'Blue Component' = [math]::Round($c[2]/255,6) } }
  $prof = [ordered]@{
    Name = $(if ($theme -eq 'green') { 'Claude (RetroTerm)' } else { "Claude (RetroTerm $Cap)" })
    Guid = "retroterm-claude-$theme"
    Tags = @('RetroTerm')
    'Custom Command' = 'Yes'
    Command = '/bin/zsh -lc "claude; exec /bin/zsh -l"'
    'Custom Directory' = 'No'
    'Normal Font' = 'Inconsolata 16'
    'Cursor Type' = 2
    'Blinking Cursor' = $false
    'Use Bold Font' = $true
    'Background Color' = DynColor $t.background; 'Foreground Color' = DynColor $t.foreground
    'Bold Color' = DynColor $bold; 'Cursor Color' = DynColor $t.cursor; 'Cursor Text Color' = DynColor $t.background
    'Selection Color' = DynColor $t.selection; 'Selected Text Color' = DynColor $a[15]
    'Badge Text' = ''
    'Columns' = 120; 'Rows' = 36
  }
  for ($i = 0; $i -lt 16; $i++) { $prof["Ansi $i Color"] = DynColor $a[$i] }
  $dyn += $prof
  $shell = [ordered]@{}; foreach ($k in $prof.Keys) { if ($k -ne 'Command') { $shell[$k] = $prof[$k] } }
  $shell['Name'] = "RetroTerm $Cap"; $shell['Guid'] = "retroterm-shell-$theme"; $shell['Custom Command'] = 'No'
  $dynShell += $shell

  # Terminal.app colors as AppleScript 16-bit triples (used by the launcher)
  $bg = Rgb $t.background; $fg = Rgb $t.foreground
  W (Join-Path $mac "terminal-app-$theme.txt") ("{0},{1},{2}|{3},{4},{5}" -f ($bg[0]*257), ($bg[1]*257), ($bg[2]*257), ($fg[0]*257), ($fg[1]*257), ($fg[2]*257))

  # ---------- kitty ----------
  $k = "# RetroTerm $Cap for kitty`nfont_family Inconsolata`nfont_size 13`ncursor_shape block`ncursor_blink_interval 0`nwindow_padding_width 14`nenable_audio_bell no`n"
  $k += "background $($t.background)`nforeground $($t.foreground)`ncursor $($t.cursor)`ncursor_text_color $($t.background)`nselection_background $($t.selection)`nselection_foreground $($a[15])`n"
  for ($i = 0; $i -lt 16; $i++) { $k += "color$i $($a[$i])`n" }
  W (Join-Path $lin "kitty-$theme.conf") $k

  # ---------- Ghostty theme (file name = theme name) ----------
  $gh = "background = $($t.background)`nforeground = $($t.foreground)`ncursor-color = $($t.cursor)`ncursor-text = $($t.background)`nselection-background = $($t.selection)`nselection-foreground = $($a[15])`n"
  for ($i = 0; $i -lt 16; $i++) { $gh += "palette = $i=$($a[$i])`n" }
  W (Join-Path $mac "ghostty\RetroTerm-$Cap") $gh

  # ---------- alacritty (toml) ----------
  $al = "# RetroTerm $Cap for Alacritty`n[font]`nsize = 12.0`nnormal = { family = `"Inconsolata`" }`n`n[window]`npadding = { x = 14, y = 14 }`n`n[cursor]`nstyle = { shape = `"Block`", blinking = `"Never`" }`n`n"
  $al += "[colors.primary]`nbackground = `"$($t.background)`"`nforeground = `"$($t.foreground)`"`n`n[colors.cursor]`ncursor = `"$($t.cursor)`"`ntext = `"$($t.background)`"`n`n[colors.selection]`nbackground = `"$($t.selection)`"`ntext = `"$($a[15])`"`n`n"
  $al += "[colors.normal]`n"; for ($i = 0; $i -lt 8; $i++) { $al += "$($names[$i]) = `"$($a[$i])`"`n" }
  $al += "`n[colors.bright]`n"; for ($i = 0; $i -lt 8; $i++) { $al += "$($names[$i]) = `"$($a[$i+8])`"`n" }
  W (Join-Path $lin "alacritty-$theme.toml") $al

  # ---------- Konsole color scheme ----------
  $kn = "[General]`nDescription=RetroTerm $Cap`nOpacity=1`n`n"
  $kn += "[Background]`nColor={0}`n`n[BackgroundIntense]`nColor={0}`n`n[Foreground]`nColor={1}`n`n[ForegroundIntense]`nColor={2}`n`n" -f ((Rgb $t.background) -join ','), ((Rgb $t.foreground) -join ','), ((Rgb $bold) -join ',')
  for ($i = 0; $i -lt 8; $i++) { $kn += "[Color$i]`nColor=$((Rgb $a[$i]) -join ',')`n`n[Color${i}Intense]`nColor=$((Rgb $a[$i+8]) -join ',')`n`n" }
  W (Join-Path $lin "RetroTerm$Cap.colorscheme") $kn
  W (Join-Path $lin "RetroTerm$Cap.profile") "[Appearance]`nColorScheme=RetroTerm$Cap`nFont=Inconsolata,13,-1,5,50,0,0,0,0,0`n`n[General]`nName=RetroTerm$Cap`nParent=FALLBACK/`n`n[Cursor Options]`nCursorShape=0`n"

  # ---------- xfce4-terminal ----------
  W (Join-Path $lin "retroterm-$theme.theme") ("[Scheme]`nName=RetroTerm $Cap`nColorBackground=$($t.background)`nColorForeground=$($t.foreground)`nColorCursor=$($t.cursor)`nColorSelectionBackground=$($t.selection)`nColorPalette=" + ($a -join ';') + "`n")

  # ---------- Ptyxis palette ----------
  $pt = "[Palette]`nName=RetroTerm $Cap`n`n[Dark]`nBackground=$($t.background)`nForeground=$($t.foreground)`nCursor=$($t.cursor)`n"
  for ($i = 0; $i -lt 16; $i++) { $pt += "Color$i=$($a[$i])`n" }
  $pt += "`n[Light]`nBackground=$($t.background)`nForeground=$($t.foreground)`nCursor=$($t.cursor)`n"
  for ($i = 0; $i -lt 16; $i++) { $pt += "Color$i=$($a[$i])`n" }
  W (Join-Path $lin "retroterm-$theme.palette") $pt

  # ---------- GNOME Terminal (shell variables used by install.sh) ----------
  W (Join-Path $lin "gnome-terminal-$theme.sh") ("RT_BG='$($t.background)'`nRT_FG='$($t.foreground)'`nRT_CURSOR='$($t.cursor)'`nRT_SEL='$($t.selection)'`nRT_PALETTE=`"[" + (($a | ForEach-Object { "'$_'" }) -join ', ') + "]`"`n")

  # ---------- cool-retro-term profile (Settings > Import) ----------
  $crt = [ordered]@{
    name = "RetroTerm $Cap"; version = 2
    backgroundColor = $t.background; fontColor = $t.foreground; fontName = 'TERMINUS_SCALED'; fontWidth = 1
    flickering = 0.05; horizontalSync = 0.05; jitter = 0.05; burnIn = 0.25; staticNoise = 0.05; screenCurvature = 0.15
    glowingLine = 0.2; bloom = 0.45; rgbShift = 0; chromaColor = 0; saturationColor = 0; rasterization = 1
    brightness = 0.5; contrast = 0.85; ambientLight = 0.1; windowOpacity = 1
  }
  W (Join-Path $lin "cool-retro-term-$theme.json") ($crt | ConvertTo-Json)
  Copy-Item (Join-Path $lin "cool-retro-term-$theme.json") (Join-Path $mac "cool-retro-term-$theme.json") -Force

  # ---------- Windows Terminal scheme (reference copy) ----------
  $wt = [ordered]@{ name = "RetroTerm $Cap"; background = $t.background; foreground = $t.foreground; cursorColor = $t.cursor; selectionBackground = $t.selection }
  $wtNames = 'black','red','green','yellow','blue','purple','cyan','white'
  for ($i = 0; $i -lt 8; $i++) { $wt[$wtNames[$i]] = $a[$i]; $wt['bright' + (Get-Culture).TextInfo.ToTitleCase($wtNames[$i])] = $a[$i+8] }
  W (Join-Path $win "windows-terminal-scheme-$theme.json") ($wt | ConvertTo-Json)
}
W (Join-Path $mac 'iterm-dynamic-profiles.json') (([ordered]@{ Profiles = @($dyn + $dynShell) }) | ConvertTo-Json -Depth 6)
"terminal themes written"
