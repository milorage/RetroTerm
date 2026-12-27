#!/bin/bash
# RetroTerm Claude usage data - prints one JSON object, combined from every login's file.
#   limits: newest account-wide plan limits seen by any of them (null if none yet)
#   logins: today's tokens per login; this login is counted live
export LC_ALL=C
HERE="$(cd "$(dirname "$0")" && pwd)"
SHARE="${RETROTERM_CLAUDE_SHARE:-/Users/Shared/claude-usage}"
me=$(cat "$HOME/.claude/retroterm/id" 2>/dev/null); [ -n "$me" ] || me=$(id -un)
live=$(bash "$HERE/claude-tokens.sh"); [ -n "$live" ] || live=null
# Syncthing keeps clashing copies as *.sync-conflict-*; those would count twice
find "$SHARE" -maxdepth 1 -type f -name '*.json' ! -name '*.sync-conflict-*' ! -name '.*' -exec cat {} + 2>/dev/null |
jq -nRc --arg me "$me" --arg day "$(date +%Y-%m-%d)" --argjson live "$live" "$(cat "$HERE/claude-limits.jq")"'
  def n: if type == "number" then . else 0 end;
  [inputs | fromjson? | select((.id | type) == "string")] as $f
  | { limits: (reduce ($f[].limits | select(type == "object")) as $l (null; merge(.; $l))),
      logins: ([{id: $me, today: $live}] + [$f[] | select(.id != $me)]
        | map({id, today: (if (.today | type) == "object" and .today.date == $day
            then .today | {replies: (.replies | n), output: (.output | n), input: (.input | n), cached: (.cached | n)}
            else {replies: 0, output: 0, input: 0, cached: 0} end)})
        | sort_by(.id)) }'
