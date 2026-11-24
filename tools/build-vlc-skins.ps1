# Generates RetroTerm skins for VLC (skins2 interface: Windows and Linux; VLC on macOS has no skin support).
#   powershell -ExecutionPolicy Bypass -File build-vlc-skins.ps1
# Output: players\vlc\RetroTerm-<Theme>.vlt, one per theme in shared\palette.json.
# Every image is drawn here from the palette; labels use the bundled Inconsolata (app\ui\fonts).
param([string]$Root = (Split-Path $PSScriptRoot -Parent))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$P = Get-Content (Join-Path $Root 'shared\palette.json') -Raw | ConvertFrom-Json
$fontFile = Join-Path $Root 'app\ui\fonts\Inconsolata.ttf'          # button labels (drawn into the images)
$skinFont = Join-Path $Root 'players\vlc\fonts\SourceCodePro-Medium.ttf'  # live text (title, track, time)
$outDir = Join-Path $Root 'players\vlc'
New-Item -ItemType Directory -Force $outDir | Out-Null
$utf8 = New-Object Text.UTF8Encoding($false)

$pfc = New-Object Drawing.Text.PrivateFontCollection
$pfc.AddFontFile($fontFile)
$family = $pfc.Families[0]

function C($hex, [double]$a = 1) { $h = $hex.TrimStart('#'); [Drawing.Color]::FromArgb([int](255 * $a), [Convert]::ToInt32($h.Substring(0,2),16), [Convert]::ToInt32($h.Substring(2,2),16), [Convert]::ToInt32($h.Substring(4,2),16)) }
# color a over b, flattened (VLC bitmaps are opaque)
function Mix($top, [double]$a, $under) {
  $t = C $top; $u = C $under
  '#{0:X2}{1:X2}{2:X2}' -f [int]($t.R*$a + $u.R*(1-$a)), [int]($t.G*$a + $u.G*(1-$a)), [int]($t.B*$a + $u.B*(1-$a))
}

foreach ($theme in @($P.PSObject.Properties | Where-Object { $_.Name -notlike '$*' } | ForEach-Object Name)) {
  $u = $P.$theme.ui; $t = $P.$theme.terminal
  $fg = $u.fg; $dim = $u.dim; $bg = $u.bg; $hi = $t.ansi[15]
  $Cap = (Get-Culture).TextInfo.ToTitleCase($theme)
  $work = Join-Path $env:TEMP "rt-vlc-$theme"
  if (Test-Path $work) { Remove-Item $work -Recurse -Force }
  $img = Join-Path $work "RetroTerm\img"
  New-Item -ItemType Directory -Force $img | Out-Null
  # VLC's text renderer mis-spaces variable fonts (Inconsolata), so live text uses static Source Code Pro (SIL OFL)
  Copy-Item $skinFont (Join-Path $work 'RetroTerm\SourceCodePro-Medium.ttf')
  Copy-Item (Join-Path (Split-Path $skinFont) 'OFL.txt') (Join-Path $work 'RetroTerm\OFL.txt')

  function Png($name, $w, $h, [scriptblock]$draw) {
    $b = New-Object Drawing.Bitmap $w, $h
    $g = [Drawing.Graphics]::FromImage($b)
    $g.TextRenderingHint = 'AntiAliasGridFit'; $g.SmoothingMode = 'None'
    & $draw $g
    $g.Dispose(); $b.Save((Join-Path $img "$name.png"), [Drawing.Imaging.ImageFormat]::Png); $b.Dispose()
  }
  function Fill($g, $hex, $x, $y, $w, $h) { $br = New-Object Drawing.SolidBrush (C $hex); $g.FillRectangle($br, $x, $y, $w, $h); $br.Dispose() }
  function Box($g, $hex, $x, $y, $w, $h) { $pen = New-Object Drawing.Pen (C $hex), 1; $g.DrawRectangle($pen, $x, $y, $w - 1, $h - 1); $pen.Dispose() }
  function Label($g, $s, $hex, $w, $h, [float]$size = 13) {
    $f = New-Object Drawing.Font $family, $size, ([Drawing.FontStyle]::Bold), ([Drawing.GraphicsUnit]::Pixel)
    $sf = New-Object Drawing.StringFormat; $sf.Alignment = 'Center'; $sf.LineAlignment = 'Center'
    $br = New-Object Drawing.SolidBrush (C $hex)
    $g.DrawString($s, $f, $br, (New-Object Drawing.RectangleF 0, 1, $w, $h), $sf)
    $br.Dispose(); $f.Dispose(); $sf.Dispose()
  }

  $border = Mix $fg 0.67 $bg
  $scan = Mix '#000000' 0.27 $bg
  # window background: phosphor black with scanlines (every 3rd row), tiled
  Png 'bg' 8 3 { param($g) Fill $g $bg 0 0 8 3; Fill $g $scan 0 2 8 1 }
  Png 'edge' 2 2 { param($g) Fill $g $border 0 0 2 2 }
  Png 'rule' 6 1 { param($g) Fill $g $bg 0 0 6 1; Fill $g $dim 0 0 3 1 }      # dashed, like the panels
  Png 'vrule' 1 6 { param($g) Fill $g $bg 0 0 1 6; Fill $g $dim 0 0 1 3 }
  Png 'seek' 8 14 { param($g) Fill $g $fg 0 0 8 14 }                           # block cursor
  Png 'vol' 6 14 { param($g) Fill $g $fg 0 0 6 14 }
  Png 'scroll' 10 24 { param($g) Fill $g (Mix $dim 0.8 $bg) 0 0 10 24; Box $g $fg 0 0 10 24 }
  Png 'grip' 12 12 { param($g) Fill $g $bg 0 0 12 12; foreach ($i in 0..2) { foreach ($j in 0..$i) { Fill $g $dim (10 - 4*$j) (10 - 4*($i-$j)) 2 2 } } }

  # text buttons, like CLR / WEB on the news panel: normal, hover, down (reverse video); "on" for toggles
  $states = @{
    n  = @{ fill = (Mix $dim 0.35 $bg); text = $fg }
    h  = @{ fill = (Mix $dim 0.6 $bg);  text = $hi }
    d  = @{ fill = (Mix $fg 0.9 $bg);   text = $bg }
    on = @{ fill = (Mix $fg 0.75 $bg);  text = $bg }
  }
  foreach ($lbl in 'PREV','PLAY','PAUS','STOP','NEXT','OPEN','MUTE','RAND','LOOP','LIST','FULL','ADD','DEL','SORT','SAVE','LOAD') {
    foreach ($s in $states.Keys) {
      $st = $states[$s]
      Png "b-$lbl-$s" 44 22 { param($g) Fill $g $st.fill 0 0 44 22; Box $g $border 0 0 44 22; Label $g $lbl $st.text 44 22 }
    }
  }
  # title-bar buttons: menu, minimize, maximize, close (drawn as shapes)
  foreach ($s in 'n','h','d') {
    $st = $states[$s]
    foreach ($kind in 'menu','min','max','close') {
      Png "s-$kind-$s" 20 18 {
        param($g)
        Fill $g $st.fill 0 0 20 18; Box $g $border 0 0 20 18
        $pen = New-Object Drawing.Pen (C $st.text), 2
        switch ($kind) {
          'menu'  { foreach ($yy in 5, 9, 13) { $g.DrawLine($pen, 5, $yy, 15, $yy) } }
          'min'   { $g.DrawLine($pen, 5, 13, 15, 13) }
          'max'   { $g.DrawRectangle($pen, 5, 4, 10, 10) }
          'close' { $g.SmoothingMode = 'AntiAlias'; $g.DrawLine($pen, 6, 5, 14, 13); $g.DrawLine($pen, 14, 5, 6, 13) }
        }
        $pen.Dispose()
      }
    }
  }

  # ---------- theme.xml ----------
  $x = New-Object Text.StringBuilder
  function L($s) { [void]$x.AppendLine($s) }
  function Bm($id) { L "  <Bitmap id=`"$id`" file=`"img/$id.png`" alphacolor=`"#FF00FF`"/>" }
  function Btn($lbl, $action, $px, $py, $tip, $anchor = '') {
    L "      <Button up=`"b-$lbl-n`" over=`"b-$lbl-h`" down=`"b-$lbl-d`" action=`"$action`" x=`"$px`" y=`"$py`" tooltiptext=`"$tip`" $anchor/>"
  }
  function Chk($l1, $l2, $state, $a1, $a2, $px, $py, $t1, $t2, $anchor = '') {
    # state false shows l1 (normal look); state true shows l2 lit up
    $on = $(if ($l1 -eq $l2) { 'on' } else { 'n' }); $onh = $(if ($l1 -eq $l2) { 'on' } else { 'h' })
    L "      <Checkbox state=`"$state`" up1=`"b-$l1-n`" over1=`"b-$l1-h`" down1=`"b-$l1-d`" up2=`"b-$l2-$on`" over2=`"b-$l2-$onh`" down2=`"b-$l2-d`" action1=`"$a1`" action2=`"$a2`" tooltiptext1=`"$t1`" tooltiptext2=`"$t2`" x=`"$px`" y=`"$py`" $anchor/>"
  }
  function Sys($kind, $action, $px, $tip, $extra = '') {
    L "      <Button up=`"s-$kind-n`" over=`"s-$kind-h`" down=`"s-$kind-d`" action=`"$action`" x=`"$px`" y=`"4`" lefttop=`"righttop`" rightbottom=`"righttop`" tooltiptext=`"$tip`" $extra/>"
  }
  # background, 2px border and resize grip for a window of size w x h
  function Frame($w, $h, $win) {
    L "      <Image image=`"bg`" width=`"$w`" height=`"$h`" resize=`"mosaic`" rightbottom=`"rightbottom`" action=`"move`" action2=`"$win.maximize()`"/>"
    L "      <Image image=`"edge`" width=`"$w`" height=`"2`" resize=`"mosaic`" rightbottom=`"righttop`" action=`"move`"/>"
    L "      <Image image=`"edge`" y=`"$($h-2)`" width=`"$w`" height=`"2`" resize=`"mosaic`" lefttop=`"leftbottom`" rightbottom=`"rightbottom`" action=`"resizeS`"/>"
    L "      <Image image=`"edge`" width=`"2`" height=`"$h`" resize=`"mosaic`" rightbottom=`"leftbottom`"/>"
    L "      <Image image=`"edge`" x=`"$($w-2)`" width=`"2`" height=`"$h`" resize=`"mosaic`" lefttop=`"righttop`" rightbottom=`"rightbottom`" action=`"resizeE`"/>"
    L "      <Image image=`"rule`" x=`"8`" y=`"26`" width=`"$($w-16)`" height=`"1`" resize=`"mosaic`" rightbottom=`"righttop`"/>"
    L "      <Image image=`"grip`" x=`"$($w-14)`" y=`"$($h-14)`" lefttop=`"rightbottom`" rightbottom=`"rightbottom`" action=`"resizeSE`"/>"
  }

  L '<!DOCTYPE Theme PUBLIC "-//VideoLAN//DTD VLC Skins V2.0//EN" "skin.dtd">'
  L '<Theme version="2.0" alpha="255" movealpha="235">'
  L "  <ThemeInfo name=`"RetroTerm $Cap`" author=`"RetroTerm`" email=`"`" webpage=`"`"/>"
  L '  <Font id="term" file="SourceCodePro-Medium.ttf" size="14"/>'
  L '  <Font id="small" file="SourceCodePro-Medium.ttf" size="12"/>'
  foreach ($f in Get-ChildItem $img -Filter *.png) { Bm $f.BaseName }

  # ----- main window -----
  $W = 720; $H = 520; $PB = 96; $py = $H - $PB
  L '  <Window id="main" position="Center" dragdrop="true" playondrop="true">'
  L "    <Layout id=`"mainLayout`" width=`"$W`" height=`"$H`" minwidth=`"640`" maxwidth=`"99999`" minheight=`"$($PB + 60)`" maxheight=`"99999`">"
  Frame $W $H 'main'
  L "      <Text font=`"term`" text=`"C:\&gt; VLC.EXE /PLAY`" color=`"$fg`" x=`"12`" y=`"6`" width=`"260`"/>"
  Sys 'menu' 'dialogs.popup()' ($W-102) 'Menu'
  Sys 'min' 'vlc.minimize()' ($W-78) 'Minimize'
  Sys 'max' 'main.maximize()' ($W-54) 'Maximize' 'visible="not main.isMaximized()"'
  Sys 'max' 'main.unmaximize()' ($W-54) 'Restore' 'visible="main.isMaximized()"'
  Sys 'close' 'vlc.quit()' ($W-30) 'Quit'
  L "      <Text font=`"term`" text=`"NO CARRIER`" color=`"$dim`" x=`"18`" y=`"40`" width=`"200`" visible=`"vlc.isStopped`"/>"
  L "      <Text font=`"term`" text=`"AUDIO ONLY`" color=`"$dim`" x=`"18`" y=`"40`" width=`"200`" visible=`"not vlc.isStopped and not vlc.hasVout`"/>"
  L "      <Video x=`"8`" y=`"32`" width=`"$($W-16)`" height=`"$($py-36)`" rightbottom=`"rightbottom`" autoresize=`"false`" visible=`"vlc.hasVout`"/>"
  L "      <Panel x=`"0`" y=`"$py`" width=`"$W`" height=`"$PB`" lefttop=`"leftbottom`" rightbottom=`"rightbottom`">"
  L "      <Image image=`"rule`" x=`"8`" y=`"0`" width=`"$($W-16)`" height=`"1`" resize=`"mosaic`" rightbottom=`"righttop`"/>"
  L "      <Text font=`"term`" text=`"`$N`" color=`"$fg`" x=`"16`" y=`"8`" width=`"$($W-200)`" rightbottom=`"righttop`"/>"
  L "      <Text font=`"term`" text=`"`$T / `$D`" color=`"$dim`" alignment=`"right`" x=`"$($W-176)`" y=`"8`" width=`"160`" lefttop=`"righttop`" rightbottom=`"righttop`"/>"
  L "      <Image image=`"rule`" x=`"16`" y=`"38`" width=`"$($W-32)`" height=`"1`" resize=`"mosaic`" rightbottom=`"righttop`"/>"
  L "      <Slider up=`"seek`" x=`"16`" y=`"31`" points=`"(4,7),($($W-36),7)`" thickness=`"14`" value=`"time`" tooltiptext=`"`$T / `$D`" rightbottom=`"righttop`" visible=`"not vlc.isStopped`"/>"
  $by = 60
  Btn 'PREV' 'playlist.previous()' 16 $by 'Previous'
  Chk 'PLAY' 'PAUS' 'vlc.isPlaying' 'vlc.play()' 'vlc.pause()' 66 $by 'Play' 'Pause'
  Btn 'STOP' 'vlc.stop()' 116 $by 'Stop'
  Btn 'NEXT' 'playlist.next()' 166 $by 'Next'
  Btn 'OPEN' 'dialogs.file()' 226 $by 'Open file'
  Chk 'MUTE' 'MUTE' 'vlc.isMute' 'vlc.mute()' 'vlc.mute()' 286 $by 'Mute' 'Unmute'
  L "      <Image image=`"rule`" x=`"340`" y=`"$($by+11)`" width=`"80`" height=`"1`" resize=`"mosaic`"/>"
  L "      <Slider up=`"vol`" x=`"338`" y=`"$($by+4)`" points=`"(3,7),(83,7)`" thickness=`"14`" value=`"volume`" tooltiptext=`"Volume: `$V%`"/>"
  $ra = 'lefttop="righttop" rightbottom="righttop"'
  Chk 'RAND' 'RAND' 'playlist.isRandom' 'playlist.setRandom(true)' 'playlist.setRandom(false)' ($W-210) $by 'Shuffle on' 'Shuffle off' $ra
  Chk 'LOOP' 'LOOP' 'playlist.isLoop' 'playlist.setLoop(true)' 'playlist.setLoop(false)' ($W-160) $by 'Repeat playlist' 'Repeat off' $ra
  Chk 'LIST' 'LIST' 'plwin.isVisible' 'plwin.show()' 'plwin.hide()' ($W-110) $by 'Show playlist' 'Hide playlist' $ra
  Chk 'FULL' 'FULL' 'vlc.isFullscreen' 'vlc.fullscreen()' 'vlc.fullscreen()' ($W-60) $by 'Fullscreen' 'Leave fullscreen' $ra
  L '      </Panel>'
  L '    </Layout>'
  L '  </Window>'

  # ----- playlist window -----
  $W = 440; $H = 400; $PB = 44; $py = $H - $PB
  L '  <Window id="plwin" position="Center" xoffset="380" visible="false" dragdrop="true" playondrop="false">'
  L "    <Layout id=`"plLayout`" width=`"$W`" height=`"$H`" minwidth=`"300`" maxwidth=`"99999`" minheight=`"180`" maxheight=`"99999`">"
  Frame $W $H 'plwin'
  L "      <Text font=`"term`" text=`"C:\&gt; PLAYLIST.EXE`" color=`"$fg`" x=`"12`" y=`"6`" width=`"260`"/>"
  Sys 'close' 'plwin.hide()' ($W-30) 'Close playlist'
  $pt = "fgcolor=`"$fg`" playcolor=`"$hi`" selcolor=`"$(Mix $fg 0.3 $bg)`" bgcolor1=`"$bg`" bgcolor2=`"$(Mix $dim 0.07 $bg)`""
  L "      <Playtree id=`"playtree`" font=`"term`" $pt flat=`"true`" x=`"10`" y=`"34`" width=`"$($W-40)`" height=`"$($py-40)`" rightbottom=`"rightbottom`">"
  L "        <Slider up=`"scroll`" x=`"$($W-24)`" y=`"34`" points=`"(5,$($py-52)),(5,12)`" thickness=`"10`" lefttop=`"righttop`" rightbottom=`"rightbottom`"/>"
  L '      </Playtree>'
  L "      <Image image=`"vrule`" x=`"$($W-19)`" y=`"34`" width=`"1`" height=`"$($py-40)`" resize=`"mosaic`" lefttop=`"righttop`" rightbottom=`"rightbottom`"/>"
  L "      <Panel x=`"0`" y=`"$py`" width=`"$W`" height=`"$PB`" lefttop=`"leftbottom`" rightbottom=`"rightbottom`">"
  L "      <Image image=`"rule`" x=`"8`" y=`"0`" width=`"$($W-16)`" height=`"1`" resize=`"mosaic`" rightbottom=`"righttop`"/>"
  Btn 'ADD' 'playlist.add()' 12 10 'Add files'
  Btn 'DEL' 'playlist.del()' 62 10 'Remove selected'
  Btn 'SORT' 'playlist.sort()' 112 10 'Sort A-Z'
  Btn 'LOAD' 'playlist.load()' ($W-122) 10 'Load playlist' $ra
  Btn 'SAVE' 'playlist.save()' ($W-72) 10 'Save playlist' $ra
  L '      </Panel>'
  L '    </Layout>'
  L '  </Window>'
  L '</Theme>'
  [IO.File]::WriteAllText((Join-Path $work 'RetroTerm\theme.xml'), $x.ToString().Replace("`r`n", "`n"), $utf8)

  $vlt = Join-Path $outDir "RetroTerm-$Cap.vlt"
  if (Test-Path $vlt) { Remove-Item $vlt }
  & "$env:SystemRoot\System32\tar.exe" -czf $vlt -C $work RetroTerm
  if ($LASTEXITCODE) { throw "tar failed for $theme" }
  Remove-Item $work -Recurse -Force
  "VLC skin: $vlt"
}
