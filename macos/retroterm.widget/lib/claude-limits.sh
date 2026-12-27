#!/bin/bash
# Claude Code status line command for CLAUDE.EXE (set up by macos/claude-usage-setup.sh).
# Saves this login's plan limits and today's token counts to its own file in the shared
# folder: only counts, percentages, times and the login's name. Prints nothing.
export LC_ALL=C
HERE="$(cd "$(dirname "$0")" && pwd)"
SHARE="${RETROTERM_CLAUDE_SHARE:-/Users/Shared/claude-usage}"
input=$(cat)
id=$(cat "$HERE/id" 2>/dev/null)
[ -n "$id" ] && [ -d "$SHARE" ] || exit 0
out="$SHARE/$id.json"
transcript=$(printf '%s' "$input" | jq -r '.transcript_path // empty' 2>/dev/null)
# when that session was last active, not when this script ran
asof=$(stat -f %m "$transcript" 2>/dev/null || date +%s)
old=$(jq -c .limits "$out" 2>/dev/null); [ -n "$old" ] || old=null
today=$(bash "$HERE/claude-tokens.sh"); [ -n "$today" ] || today=null
# written outside the synced folder, then moved in whole (same disk)
tmp="$HERE/out.$$"
trap 'rm -f "$tmp"' EXIT
if printf '%s' "$input" | jq -ce --arg id "$id" --argjson old "$old" --argjson today "$today" --argjson asof "$asof" \
  "$(cat "$HERE/claude-limits.jq")"'
  (.rate_limits // {}) as $r
  | { id: $id, today: $today,
      limits: (if $r.five_hour or $r.seven_day then merge($old; $r + {asof: $asof}) else $old end) }' > "$tmp" 2>/dev/null
then chmod 644 "$tmp"; mv -f "$tmp" "$out"; fi
exit 0
