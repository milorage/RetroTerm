#!/usr/bin/env bash
# RetroTerm for Linux - installer. Works per-user; only package installs use sudo.
#
#   ./install.sh                 install everything (green)
#   ./install.sh --theme amber   start in amber
#   ./install.sh --no-packages   don't install packages (conky, curl, zenity, fonts)
#   ./install.sh --no-icons      don't switch the icon theme
#   ./install.sh --no-autostart  don't start the widgets at login
#
# Re-running is safe (it upgrades in place and keeps ~/.config/retroterm/config.lua).
set -u
cd "$(dirname "$0")" || exit 1
SRC="$(pwd)"

THEME=green; PKGS=1; ICONS=1; AUTOSTART=1
while [ $# -gt 0 ]; do
  case "$1" in
    --theme) THEME="${2:-green}"; shift ;;
    --no-packages) PKGS=0 ;;
    --no-icons) ICONS=0 ;;
    --no-autostart) AUTOSTART=0 ;;
    -h|--help) sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$THEME" in green|amber) ;; *) echo "--theme must be green or amber" >&2; exit 2 ;; esac
CAP=$([ "$THEME" = amber ] && echo Amber || echo Green)

SHARE="$HOME/.local/share/retroterm"
CONFDIR="${XDG_CONFIG_HOME:-$HOME/.config}/retroterm"
ICONDIR="$HOME/.local/share/icons"
APPDIR="$HOME/.local/share/applications"
say() { printf '\033[1;32m>>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }

# ------------------------------------------------------------------ packages
if [ "$PKGS" = 1 ]; then
  SUDO=""; [ "$(id -u)" -ne 0 ] && SUDO="sudo"
  if   have apt-get; then say "Installing packages (apt)";    $SUDO apt-get update -qq && $SUDO apt-get install -y conky-all curl zenity fonts-inconsolata
  elif have dnf;     then say "Installing packages (dnf)";    $SUDO dnf install -y conky curl zenity levien-inconsolata-fonts
  elif have pacman;  then say "Installing packages (pacman)"; $SUDO pacman -S --needed --noconfirm conky curl zenity ttf-inconsolata
  elif have zypper;  then say "Installing packages (zypper)"; $SUDO zypper --non-interactive install conky curl zenity google-inconsolata-fonts
  elif have xbps-install; then say "Installing packages (xbps)"; $SUDO xbps-install -Sy conky curl zenity
  elif have apk;     then say "Installing packages (apk)";    $SUDO apk add conky curl zenity font-inconsolata
  else warn "Unknown package manager - please install: conky (with Lua + Cairo), curl, zenity, an Inconsolata font"
  fi || warn "Some packages failed to install - continuing"
fi
have conky || warn "conky is not installed - the widgets will not run until it is"

# Inconsolata fallback (fonts are per-user, no sudo)
if have fc-list && ! fc-list : family | grep -qiE 'consolas|inconsolata'; then
  say "Installing Inconsolata font to ~/.local/share/fonts"
  mkdir -p "$HOME/.local/share/fonts"
  curl -fsSL -o "$HOME/.local/share/fonts/Inconsolata.ttf" \
    "https://github.com/google/fonts/raw/main/ofl/inconsolata/Inconsolata%5Bwdth%2Cwght%5D.ttf" \
    && fc-cache -f "$HOME/.local/share/fonts" >/dev/null 2>&1 || warn "font download failed (a default monospace font will be used)"
fi

# ------------------------------------------------------------------ files
say "Installing widgets to $SHARE"
mkdir -p "$SHARE" "$CONFDIR" "$HOME/.local/bin"
rm -rf "$SHARE/lua" "$SHARE/conky" "$SHARE/bin" "$SHARE/terminal"
cp -r "$SRC/lua" "$SRC/conky" "$SRC/bin" "$SRC/terminal" "$SHARE/"
cp "$SRC/config.default.lua" "$SHARE/config.default.lua"
chmod +x "$SHARE/bin/"*
ln -sf "$SHARE/bin/retroterm" "$HOME/.local/bin/retroterm"
ln -sf "$SHARE/bin/retroterm-claude" "$HOME/.local/bin/retroterm-claude"

if [ ! -f "$CONFDIR/config.lua" ]; then
  cat > "$CONFDIR/config.lua" <<EOF
-- RetroTerm settings. Anything not set here uses the default from
-- ~/.local/share/retroterm/config.default.lua (copy settings from there).
-- After editing run:  retroterm restart
return {
  theme = '$THEME',      -- 'green' or 'amber'  (or: retroterm theme amber)

  -- crt = true,         -- open Claude in cool-retro-term (real CRT effect) if installed
  -- crtProfile = 'RetroTerm $CAP',  -- import terminal/cool-retro-term-$THEME.json in cool-retro-term first

  -- position = { weather = { x = 20, y = 40 }, sysmon = { x = 20, y = 390 }, news = { x = 380, y = 40 } },
  -- weather = { zip = '20170', place = 'HERNDON VA', lat = 38.9696, lon = -77.3861 },
}
EOF
else
  sed -i "s/^\([[:space:]]*theme[[:space:]]*=[[:space:]]*\)'[a-z]*'/\1'$THEME'/" "$CONFDIR/config.lua"
fi

# ------------------------------------------------------------------ icons
say "Installing icon themes"
mkdir -p "$ICONDIR"
cur_icons() {
  case "${XDG_CURRENT_DESKTOP:-}" in
    *KDE*) (kreadconfig6 --file kdeglobals --group Icons --key Theme 2>/dev/null || kreadconfig5 --file kdeglobals --group Icons --key Theme 2>/dev/null) | head -n1 ;;
    *XFCE*) xfconf-query -c xsettings -p /Net/IconThemeName 2>/dev/null ;;
    *Cinnamon*) gsettings get org.cinnamon.desktop.interface icon-theme 2>/dev/null | tr -d "'" ;;
    *MATE*) gsettings get org.mate.interface icon-theme 2>/dev/null | tr -d "'" ;;
    *LXQt*) sed -n 's/^icon_theme=//p' "$HOME/.config/lxqt/lxqt.conf" 2>/dev/null ;;
    *) gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'" ;;
  esac
}
PREV="$(cur_icons)"
case "$PREV" in RetroTerm-*|"") PREV="$(cat "$CONFDIR/previous-icon-theme" 2>/dev/null)";; esac
[ -n "$PREV" ] || PREV="Adwaita"
echo "$PREV" > "$CONFDIR/previous-icon-theme"
for t in Green Amber; do
  rm -rf "$ICONDIR/RetroTerm-$t"
  cp -r "$SRC/icons/RetroTerm-$t" "$ICONDIR/"
  sed "s/@INHERITS@/$PREV,breeze,Adwaita,hicolor/" "$ICONDIR/RetroTerm-$t/index.theme.in" > "$ICONDIR/RetroTerm-$t/index.theme"
  rm -f "$ICONDIR/RetroTerm-$t/index.theme.in"
  have gtk-update-icon-cache && gtk-update-icon-cache -q -t -f "$ICONDIR/RetroTerm-$t" 2>/dev/null
done
# launcher icons also go into hicolor so they show up whatever icon theme is active
for d in "$SRC/icons/RetroTerm-$CAP/"*x*/apps; do
  size="$(basename "$(dirname "$d")")"
  mkdir -p "$ICONDIR/hicolor/$size/apps"
  cp "$d/retroterm-claude.png" "$d/retroterm-somafm.png" "$ICONDIR/hicolor/$size/apps/" 2>/dev/null
done
mkdir -p "$ICONDIR/hicolor/scalable/apps"
cp "$SRC/icons/RetroTerm-$CAP/scalable/apps/retroterm-claude.svg" "$SRC/icons/RetroTerm-$CAP/scalable/apps/retroterm-somafm.svg" "$ICONDIR/hicolor/scalable/apps/"

if [ "$ICONS" = 1 ]; then
  say "Switching icon theme to RetroTerm-$CAP (previous: $PREV)"
  touch "$CONFDIR/icon-theme-applied"
  "$SHARE/bin/retroterm" theme "$THEME" >/dev/null
fi

# ------------------------------------------------------------------ terminal themes
say "Installing Claude terminal color schemes"
T="$SHARE/terminal"
mkdir -p "$HOME/.local/share/konsole" "$HOME/.local/share/xfce4/terminal/colorschemes" "$HOME/.local/share/org.gnome.Ptyxis/palettes"
cp "$T/RetroTermGreen.colorscheme" "$T/RetroTermAmber.colorscheme" "$T/RetroTermGreen.profile" "$T/RetroTermAmber.profile" "$HOME/.local/share/konsole/"
cp "$T/retroterm-green.theme" "$T/retroterm-amber.theme" "$HOME/.local/share/xfce4/terminal/colorschemes/"
cp "$T/retroterm-green.palette" "$T/retroterm-amber.palette" "$HOME/.local/share/org.gnome.Ptyxis/palettes/"
if have dconf && have gnome-terminal; then
  for t in green amber; do
    . "$T/gnome-terminal-$t.sh"
    uuid=$([ "$t" = green ] && echo 7e7e7e7e-0000-4000-8000-00000000a001 || echo 7e7e7e7e-0000-4000-8000-00000000a002)
    name="RetroTerm $([ "$t" = amber ] && echo Amber || echo Green)"
    p="/org/gnome/terminal/legacy/profiles:/:$uuid/"
    dconf write "${p}visible-name" "'$name'"
    dconf write "${p}use-theme-colors" "false"
    dconf write "${p}background-color" "'$RT_BG'"
    dconf write "${p}foreground-color" "'$RT_FG'"
    dconf write "${p}palette" "$RT_PALETTE"
    dconf write "${p}cursor-colors-set" "true"
    dconf write "${p}cursor-background-color" "'$RT_CURSOR'"
    dconf write "${p}cursor-foreground-color" "'$RT_BG'"
    dconf write "${p}highlight-colors-set" "true"
    dconf write "${p}highlight-background-color" "'$RT_SEL'"
    dconf write "${p}use-system-font" "false"
    dconf write "${p}font" "'Inconsolata 12'"
    dconf write "${p}cursor-shape" "'block'"
    dconf write "${p}audible-bell" "false"
    list="$(dconf read /org/gnome/terminal/legacy/profiles:/list)"
    case "$list" in
      *"$uuid"*) ;;
      ""|"[]") dconf write /org/gnome/terminal/legacy/profiles:/list "['$uuid']" ;;
      *) dconf write /org/gnome/terminal/legacy/profiles:/list "${list%]}, '$uuid']" ;;
    esac
  done
fi

# ------------------------------------------------------------------ launchers
say "Adding Claude Terminal and SomaFM launchers"
mkdir -p "$APPDIR"
cat > "$APPDIR/retroterm-claude.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Claude Terminal
Comment=Claude Code in a RetroTerm phosphor terminal
Exec=$SHARE/bin/retroterm-claude
Icon=retroterm-claude
Terminal=false
Categories=Development;Utility;
EOF
cat > "$APPDIR/retroterm-somafm.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=SomaFM
Comment=SomaFM internet radio
Exec=xdg-open https://somafm.com/
Icon=retroterm-somafm
Terminal=false
Categories=AudioVideo;Audio;
EOF
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
if [ -d "$DESK" ]; then
  for f in retroterm-claude retroterm-somafm; do
    cp "$APPDIR/$f.desktop" "$DESK/"
    chmod +x "$DESK/$f.desktop"
    have gio && gio set "$DESK/$f.desktop" metadata::trusted true 2>/dev/null
  done
fi
have update-desktop-database && update-desktop-database "$APPDIR" 2>/dev/null

# ------------------------------------------------------------------ autostart + start
if [ "$AUTOSTART" = 1 ]; then
  mkdir -p "$HOME/.config/autostart"
  cat > "$HOME/.config/autostart/retroterm.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=RetroTerm widgets
Exec=sh -c "sleep 5; $SHARE/bin/retroterm start"
X-GNOME-Autostart-enabled=true
NoDisplay=true
EOF
fi

if [ -n "${DISPLAY:-}" ] && have conky; then
  say "Starting widgets"
  "$SHARE/bin/retroterm" start
else
  warn "No X11 display / conky - start later with: retroterm start"
fi

conkyv="$(conky --version 2>/dev/null | head -n1 | sed -n 's/^conky \([0-9.]*\).*/\1/p')"
case "$conkyv" in 1.1[0-8]*|1.[0-9].*) warn "conky $conkyv: widgets work, but clicking needs conky 1.19 or newer" ;; esac
case "${XDG_SESSION_TYPE:-}" in wayland) warn "Wayland session: widgets run through XWayland; on GNOME they may not stay below other windows" ;; esac
say "Done. Settings: $CONFDIR/config.lua   Control: retroterm start|stop|restart|theme green|amber"
