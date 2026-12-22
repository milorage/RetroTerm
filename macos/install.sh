#!/bin/bash
# RetroTerm for macOS - installer (per-user; Homebrew is used if present).
#
#   ./install.sh                     install everything (green)
#   ./install.sh --theme amber       amber instead
#   ./install.sh --no-folder-icons   leave Documents/Downloads/... icons alone
#
# Re-running is safe: it upgrades in place and keeps your lib/config.js settings.
set -u
cd "$(dirname "$0")" || exit 1
SRC="$(pwd)"
THEME=green; FOLDERS=1
while [ $# -gt 0 ]; do
  case "$1" in
    --theme) THEME="${2:-green}"; shift ;;
    --no-folder-icons) FOLDERS=0 ;;
    -h|--help) sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
case "$THEME" in green|amber) ;; *) echo "--theme must be green or amber" >&2; exit 2 ;; esac

say() { printf '\033[1;32m>>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$*" >&2; }
have() { command -v "$1" >/dev/null 2>&1; }
WIDGETS="$HOME/Library/Application Support/Übersicht/widgets"
SUPPORT="$HOME/Library/Application Support/RetroTerm"
APPS="$HOME/Applications"
ICNS="$SRC/icons/$THEME"

seticon() { # seticon <icns|""> <path>   ("" removes the custom icon)
  osascript -l JavaScript - "$1" "$2" <<'JXA' >/dev/null
ObjC.import('AppKit');
function run(argv) {
  var img = argv[0] ? $.NSImage.alloc.initWithContentsOfFile(argv[0]) : null;
  return $.NSWorkspace.sharedWorkspace.setIconForFileOptions(img, argv[1], 0) ? 'ok' : 'failed';
}
JXA
}

# ------------------------------------------------------------------ Übersicht
if [ ! -d "/Applications/Übersicht.app" ]; then
  if have brew; then say "Installing Übersicht (Homebrew)"; brew install --cask ubersicht || warn "Übersicht install failed"
  else warn "Übersicht is not installed. Get it from https://tracesof.net/uebersicht/ and re-run this script."; fi
fi

say "Installing widgets"
mkdir -p "$WIDGETS"
KEEP=""
if [ -f "$WIDGETS/retroterm.widget/lib/config.js" ]; then KEEP="$(mktemp)"; cp "$WIDGETS/retroterm.widget/lib/config.js" "$KEEP"; fi
rm -rf "$WIDGETS/retroterm.widget"
cp -R "$SRC/retroterm.widget" "$WIDGETS/"
[ -n "$KEEP" ] && { cp "$KEEP" "$WIDGETS/retroterm.widget/lib/config.js"; rm -f "$KEEP"; }
sed -i '' "s/theme: \"[a-z]*\"/theme: \"$THEME\"/" "$WIDGETS/retroterm.widget/lib/config.js"
chmod +x "$WIDGETS/retroterm.widget/lib/sysmon.sh"

# ------------------------------------------------------------------ font
if ! ls "$HOME/Library/Fonts" /Library/Fonts 2>/dev/null | grep -qiE 'consolas|inconsolata'; then
  say "Installing Inconsolata font"
  if have brew && brew install --cask font-inconsolata >/dev/null 2>&1; then :
  else
    mkdir -p "$HOME/Library/Fonts"
    curl -fsSL -o "$HOME/Library/Fonts/Inconsolata.ttf" \
      "https://github.com/google/fonts/raw/main/ofl/inconsolata/Inconsolata%5Bwdth%2Cwght%5D.ttf" || warn "font download failed (Menlo will be used)"
  fi
fi

# ------------------------------------------------------------------ folder icons
if [ "$FOLDERS" = 1 ]; then
  say "Setting folder icons (macOS may ask to allow access to these folders)"
  for pair in Documents:folder-documents Downloads:folder-downloads Pictures:folder-pictures Music:folder-music Movies:folder-videos; do
    dir="$HOME/${pair%%:*}"; icon="$ICNS/${pair#*:}.icns"
    [ -d "$dir" ] && seticon "$icon" "$dir"
  done
  mkdir -p "$SUPPORT"; touch "$SUPPORT/folder-icons-applied"
fi

# ------------------------------------------------------------------ Claude terminal
say "Installing Claude terminal profiles"
mkdir -p "$SUPPORT/terminal" "$HOME/Library/Application Support/iTerm2/DynamicProfiles" "$APPS"
cp "$SRC/terminal/"* "$SUPPORT/terminal/"
cp "$SRC/terminal/iterm-dynamic-profiles.json" "$HOME/Library/Application Support/iTerm2/DynamicProfiles/RetroTerm.json"

PROFILE=$([ "$THEME" = amber ] && echo "Claude (RetroTerm Amber)" || echo "Claude (RetroTerm)")
IFS='|' read -r TBG TFG < "$SRC/terminal/terminal-app-$THEME.txt"
cat > "$SUPPORT/claude-terminal.applescript" <<EOF
-- Claude Terminal (RetroTerm): iTerm2 with the RetroTerm profile, else Terminal.app recolored.
on run
  set hasIterm to (do shell script "test -d /Applications/iTerm.app && echo yes || echo no") is "yes"
  if hasIterm then
    tell application "iTerm"
      activate
      create window with profile "$PROFILE"
    end tell
  else
    tell application "Terminal"
      activate
      set t to do script "clear; command -v claude >/dev/null && claude || echo 'claude not found - see https://docs.claude.com/en/docs/claude-code/setup'"
      set background color of t to {$TBG}
      set normal text color of t to {$TFG}
      set bold text color of t to {$TFG}
      set cursor color of t to {$TFG}
      try
        set font name of t to "Inconsolata"
        set font size of t to 16
      end try
      set custom title of t to "CLAUDE.EXE"
    end tell
  end if
end run
EOF
rm -rf "$APPS/Claude Terminal.app" "$APPS/SomaFM.app"
osacompile -o "$APPS/Claude Terminal.app" "$SUPPORT/claude-terminal.applescript"
osacompile -o "$APPS/SomaFM.app" -e 'open location "https://somafm.com/"'
seticon "$ICNS/terminal.icns" "$APPS/Claude Terminal.app"
seticon "$ICNS/radio.icns" "$APPS/SomaFM.app"

# ------------------------------------------------------------------ start
open -a "Übersicht" 2>/dev/null || true
say "Done."
echo "   Widgets:   Übersicht > Preferences: tick 'Launch Übersicht when I log in'"
echo "   Settings:  $WIDGETS/retroterm.widget/lib/config.js"
echo "   Claude:    ~/Applications/Claude Terminal.app (drag it to the Dock)"
echo "   CRT look:  optional - brew install --cask cool-retro-term, then import"
echo "              $SUPPORT/terminal/cool-retro-term-$THEME.json"
