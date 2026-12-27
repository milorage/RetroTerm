#!/bin/bash
# Today's Claude Code tokens for this login, from its own logs. Prints one JSON object.
# A reply is logged once per content block, so each message id is counted once.
export LC_ALL=C
LOGS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects"
day=$(date +%Y-%m-%d)
since=$(date -u -r "$(date -j -f '%Y-%m-%d %H:%M:%S' "$day 00:00:00" +%s)" +%Y-%m-%dT%H:%M:%S)
find "$LOGS" -name '*.jsonl' -newermt "$day 00:00:00" -exec grep -h '"usage"' {} + 2>/dev/null |
jq -nRc --arg since "$since" --arg day "$day" '
  reduce (inputs | fromjson? | select(.type == "assistant" and .timestamp >= $since and .message.usage)) as $m
    ({}; .[$m.message.id] = $m.message.usage)
  | [.[]] as $u
  | { date: $day,
      replies: ($u | length),
      output: ([$u[].output_tokens // 0] | add // 0),
      input: ([$u[] | (.input_tokens // 0) + (.cache_creation_input_tokens // 0)] | add // 0),
      cached: ([$u[].cache_read_input_tokens // 0] | add // 0) }'
