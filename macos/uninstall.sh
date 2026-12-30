#!/bin/bash
# RetroTerm for macOS - uninstaller. Leaves Übersicht, iTerm2 and fonts installed.
set -u
WIDGETS="$HOME/Library/Application Support/Übersicht/widgets"
SUPPORT="$HOME/Library/Application Support/RetroTerm"

if [ -f "$SUPPORT/folder-icons-applied" ]; then
  for d in Documents Downloads Pictures Music Movies; do
    osascript -l JavaScript - "$HOME/$d" <<'JXA' >/dev/null
ObjC.import('AppKit');
function run(argv) { return $.NSWorkspace.sharedWorkspace.setIconForFileOptions(null, argv[0], 0); }
JXA
  done
fi
bash "$(dirname "$0")/terminal-profiles.sh" --remove
rm -rf "$WIDGETS/retroterm.widget" "$HOME/Applications/Claude Terminal.app" "$HOME/Applications/SomaFM.app" "$SUPPORT"
rm -f "$HOME/Library/Application Support/iTerm2/DynamicProfiles/RetroTerm.json"
for t in Amber Cyberpunk Green White; do rm -f "$HOME/.config/ghostty/themes/RetroTerm-$t"; done
echo "RetroTerm removed."
