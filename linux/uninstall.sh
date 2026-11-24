#!/usr/bin/env bash
# RetroTerm for Linux - uninstaller. Keeps ~/.config/retroterm unless --purge.
# Packages (conky, curl, zenity, fonts) are left installed.
set -u
PURGE=0; [ "${1:-}" = "--purge" ] && PURGE=1
SHARE="$HOME/.local/share/retroterm"
CONFDIR="${XDG_CONFIG_HOME:-$HOME/.config}/retroterm"
ICONDIR="$HOME/.local/share/icons"

"$SHARE/bin/retroterm" stop 2>/dev/null

# restore the previous icon theme
if [ -f "$CONFDIR/icon-theme-applied" ]; then
  prev="$(cat "$CONFDIR/previous-icon-theme" 2>/dev/null)"; prev="${prev:-Adwaita}"
  case "${XDG_CURRENT_DESKTOP:-}" in
    *KDE*) for p in /usr/lib/*/libexec/plasma-changeicons /usr/libexec/plasma-changeicons; do [ -x "$p" ] && "$p" "$prev"; done ;;
    *XFCE*) xfconf-query -c xsettings -p /Net/IconThemeName -s "$prev" ;;
    *Cinnamon*) gsettings set org.cinnamon.desktop.interface icon-theme "$prev" ;;
    *MATE*) gsettings set org.mate.interface icon-theme "$prev" ;;
    *) gsettings set org.gnome.desktop.interface icon-theme "$prev" ;;
  esac 2>/dev/null
  rm -f "$CONFDIR/icon-theme-applied"
fi

rm -rf "$SHARE" "$ICONDIR/RetroTerm-Green" "$ICONDIR/RetroTerm-Amber" "${XDG_CACHE_HOME:-$HOME/.cache}/retroterm"
find "$ICONDIR/hicolor" -name 'retroterm-*' -delete 2>/dev/null
rm -f "$HOME/.local/bin/retroterm" "$HOME/.local/bin/retroterm-claude" "$HOME/.config/autostart/retroterm.desktop"
rm -f "$HOME/.local/share/applications/retroterm-claude.desktop" "$HOME/.local/share/applications/retroterm-somafm.desktop"
DESK="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"
rm -f "$DESK/retroterm-claude.desktop" "$DESK/retroterm-somafm.desktop"
rm -f "$HOME/.local/share/konsole/RetroTerm"{Green,Amber}.{colorscheme,profile}
rm -f "$HOME/.local/share/xfce4/terminal/colorschemes/retroterm-"{green,amber}.theme
rm -f "$HOME/.local/share/org.gnome.Ptyxis/palettes/retroterm-"{green,amber}.palette
if command -v dconf >/dev/null 2>&1; then
  for uuid in 7e7e7e7e-0000-4000-8000-00000000a001 7e7e7e7e-0000-4000-8000-00000000a002; do
    dconf reset -f "/org/gnome/terminal/legacy/profiles:/:$uuid/" 2>/dev/null
    list="$(dconf read /org/gnome/terminal/legacy/profiles:/list 2>/dev/null)"
    new="$(printf '%s' "$list" | sed "s/, '$uuid'//; s/'$uuid', //; s/'$uuid'//")"
    [ -n "$list" ] && dconf write /org/gnome/terminal/legacy/profiles:/list "$new" 2>/dev/null
  done
fi
[ "$PURGE" = 1 ] && rm -rf "$CONFDIR"
echo "RetroTerm removed.$([ "$PURGE" = 1 ] || echo " Settings kept in $CONFDIR (use --purge to remove).")"
