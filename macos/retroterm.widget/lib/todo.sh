#!/bin/bash
# RetroTerm to-do list - one plain text file, one "- [ ] text" or "- [x] text" per line.
#   todo.sh <file> list | ask | toggle <line number> <exact line> | clear | edit
# Prints the file afterwards, so the widget can redraw at once. Lines in any other form are left alone.
export LC_ALL=en_US.UTF-8
FILE="$1"; ACTION="${2:-list}"
case "$FILE" in "~/"*) FILE="$HOME/${FILE#"~/"}" ;; esac
[ -n "$FILE" ] || exit 2

if [ "$ACTION" != list ] && [ ! -e "$FILE" ]; then mkdir -p "$(dirname "$FILE")" && : > "$FILE" || exit 1; fi

# Write through the file rather than replacing it, so a symlinked or synced list stays in place
rewrite() {
  local new; new="$(mktemp)" || exit 1
  awk "$1" "$FILE" > "$new" && cat "$new" > "$FILE"
  rm -f "$new"
}

case "$ACTION" in
  list) ;;
  ask)
    text="$(osascript -e 'text returned of (display dialog "ADD>  (start with ! for urgent)" default answer "" with title "RetroTerm To-do")' 2>/dev/null \
      | tr '\r\n\t' '   ' | sed 's/^ *//; s/ *$//')"
    if [ -n "$text" ]; then
      [ -s "$FILE" ] && [ -n "$(tail -c 1 "$FILE")" ] && echo >> "$FILE"  # last line had no newline
      printf -- '- [ ] %s\n' "$text" >> "$FILE"
    fi ;;
  toggle)
    # the line must still read the same, in case the file was edited since the panel was drawn
    export N="$3" LINE="$4"
    rewrite 'NR == ENVIRON["N"] + 0 && $0 "" == ENVIRON["LINE"] "" {
        if ($0 ~ /^[ \t]*[-*] \[ \]/) sub(/\[ \]/, "[x]"); else sub(/\[[xX]\]/, "[ ]")
      } { print }' ;;
  clear) rewrite '!/^[ \t]*[-*] \[[xX]\] /' ;;
  edit) open -t "$FILE" ;;
  *) echo "unknown action: $ACTION" >&2; exit 2 ;;
esac
cat "$FILE" 2>/dev/null
exit 0
