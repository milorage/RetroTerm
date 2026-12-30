#!/bin/bash
# RetroTerm: add the Terminal.app profiles (install.sh runs this too).
#
#   bash terminal-profiles.sh            add the ones Terminal does not have yet
#   bash terminal-profiles.sh --remove   delete them
#
#   RetroTerm-Green, -Amber, -White, -Cyberpunk   a normal shell
#   Claude-Green, -Amber, -White, -Cyberpunk      runs claude
#
# Profiles you already have are left alone, so your own changes are kept. To get the
# original back, delete the profile in Terminal > Settings > Profiles and re-run this.
# Terminal overwrites profiles written straight to its preferences while it is running, so
# each file is opened the normal way; that opens a window, which is closed again.
set -u
DIR="$(cd "$(dirname "$0")" && pwd)/terminal"

osascript - "$DIR" "${1:-}" <<'AS'
on run argv
  set dir to item 1 of argv
  set removing to (item 2 of argv) is "--remove"
  set failed to 0
  repeat with kind in {"RetroTerm", "Claude"}
    repeat with theme in {"Green", "Amber", "White", "Cyberpunk"}
      set p to (kind as text) & "-" & (theme as text)
      if removing then
        if my hasProfile(p) then
          if my inUse(p) then
            log "   kept " & p & " (it is a default or open in a window)"
          else
            tell application "Terminal" to delete settings set p
            log "   removed " & p
          end if
        end if
      else if my hasProfile(p) then
        log "   already there: " & p
      else
        set oldIds to my windowIds()
        do shell script "open -g -a Terminal " & quoted form of (dir & "/" & p & ".terminal")
        set tries to 0
        repeat until (my hasProfile(p) and my closeNew(p, oldIds)) or tries > 40
          delay 0.25
          set tries to tries + 1
        end repeat
        if my hasProfile(p) then
          if tries > 40 then
            log "   added " & p & " (close its window yourself)"
          else
            log "   added " & p
          end if
        else
          log "   FAILED " & p
          set failed to failed + 1
        end if
      end if
    end repeat
  end repeat
  if failed > 0 then error (failed as text) & " profile(s) could not be added"
end run

on hasProfile(p)
  tell application "Terminal" to return (name of every settings set) contains p
end hasProfile

on windowIds()
  tell application "Terminal" to return id of every window
end windowIds

-- Close the window the import opened: only one that is new and uses this profile.
-- Terminal asks before closing a window with something running, so what the import started
-- there (a shell or claude) is ended first. True once the window is gone; the caller repeats this.
on closeNew(p, oldIds)
  set ids to my windowIds()
  tell application "Terminal"
    repeat with i in ids
      set i to contents of i
      if i is not missing value and oldIds does not contain i then
        try
          if name of current settings of selected tab of window id i is p then
            set t to tty of selected tab of window id i
            if t starts with "/dev/ttys" then my hangUp(text 6 thru -1 of t)
            delay 0.5
            if exists window id i then close window id i saving no
            delay 0.3
            return not (exists window id i) or not (visible of window id i)
          end if
        end try
      end if
    end repeat
  end tell
  return false
end closeNew

-- end this user's processes on one tty (pkill -t finds nothing on macOS)
on hangUp(t)
  do shell script "ps -o pid=,uid= -t " & quoted form of t & " | awk -v u=$(id -u) '$2 == u {print $1}' | xargs kill -HUP 2>/dev/null || true"
end hangUp

on inUse(p)
  tell application "Terminal"
    if name of default settings is p or name of startup settings is p then return true
    set ids to my windowIds()
    repeat with i in ids
      try
        if (name of current settings of every tab of window id (contents of i)) contains p then return true
      end try
    end repeat
  end tell
  return false
end inUse
AS
