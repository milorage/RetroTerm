#!/bin/bash
# RetroTerm: make this login report its Claude usage to the CLAUDE.EXE widget.
# Run it once in every login that uses Claude Code, on every Mac:
#
#   bash claude-usage-setup.sh [name]     name defaults to <computer>-<login>
#   bash claude-usage-setup.sh --remove   undo
#
# It copies three small files to ~/.claude/retroterm, adds a statusLine command to
# ~/.claude/settings.json (backed up first), and creates /Users/Shared/claude-usage.
# Every name must be different: two logins with the same name overwrite each other.
set -eu
SRC="$(cd "$(dirname "$0")" && pwd)/retroterm.widget/lib"
CONF="$HOME/.claude"; DIR="$CONF/retroterm"; SET="$CONF/settings.json"
SHARE=/Users/Shared/claude-usage
CMD='bash "$HOME/.claude/retroterm/claude-limits.sh"'
die() { echo "!! $*" >&2; exit 1; }
command -v jq >/dev/null || die "jq is needed (brew install jq)"
[ -z "${CLAUDE_CONFIG_DIR:-}" ] || die "CLAUDE_CONFIG_DIR is set; this script only handles ~/.claude"

save() { # save <jq args...>: edit settings.json, keeping a backup
  local tmp; tmp=$(mktemp)
  jq "$@" "$SET" > "$tmp" || die "could not read $SET"
  cp "$SET" "$SET.before-retroterm-$(date +%Y%m%d-%H%M%S)"
  cat "$tmp" > "$SET"; rm -f "$tmp"
}
cur=""; [ -f "$SET" ] && cur=$(jq -r '.statusLine.command // empty' "$SET")

if [ "${1:-}" = --remove ]; then
  case "$cur" in *claude-limits.sh*) save 'del(.statusLine)' ;; esac
  [ -f "$DIR/id" ] && rm -f "$SHARE/$(cat "$DIR/id").json"
  rm -rf "$DIR"; echo "Removed."; exit 0
fi

case "$cur" in ""|*claude-limits.sh*) ;; *) die "you already have a status line, left alone: $cur" ;; esac
# kept from the first run: macOS can rename the computer by itself, which would count this login twice
if [ -n "${1:-}" ]; then id="$1"; elif [ -f "$DIR/id" ]; then id=$(cat "$DIR/id")
else id="$(scutil --get LocalHostName)-$(id -un)"; fi
case "$id" in *[!A-Za-z0-9_-]*|-*) die "the name may only use letters, numbers, - and _" ;; esac

[ -d "$SHARE" ] || mkdir "$SHARE"
# every login may add files, only the owner may change them (like /tmp)
[ -O "$SHARE" ] && chmod 1777 "$SHARE"
[ -w "$SHARE" ] || die "$SHARE is not writable; run this script first in the login that owns it: $(stat -f %Su "$SHARE")"

mkdir -p "$DIR"
[ -f "$DIR/id" ] && [ "$(cat "$DIR/id")" != "$id" ] && rm -f "$SHARE/$(cat "$DIR/id").json"
cp "$SRC/claude-limits.sh" "$SRC/claude-limits.jq" "$SRC/claude-tokens.sh" "$DIR/"
echo "$id" > "$DIR/id"
[ -f "$SET" ] || echo '{}' > "$SET"
[ "$cur" = "$CMD" ] || save --arg c "$CMD" '.statusLine = {type: "command", command: $c}'

echo "Done. This login reports as: $id"
echo "Claude account here: $(jq -r '.oauthAccount.emailAddress // "not found, check /status"' "$HOME/.claude.json" 2>/dev/null || echo "not found, check /status")"
echo "It must be the same account in every login, or the plan limits will be mixed up."
echo "The first numbers arrive with the next Claude Code reply."
