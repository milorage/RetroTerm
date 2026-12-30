# RetroTerm

Green/amber phosphor-terminal desktop for **Windows, macOS and Linux**:

- **SYSMON.EXE**: CPU (with history graph), memory, uptime, and drives. Drives are detected
  automatically: USB, external and network drives appear when connected and disappear when removed.
- **WEATHER.EXE**: Open-Meteo forecast for ZIP 20170 (Herndon VA), °F, dot-matrix icons, 4-day outlook.
- **NEWSFEED.EXE**: security-news ticker (hacks, breaches, ransomware, exploits) from 7 RSS feeds,
  with tags, a search box, and CLR/WEB buttons. Outage headlines get an OUTAGE tag, and the footer counts
  them over 7 days ("OUTAGES 7D: n"); the counter turns the warning color at 3 or more.
- **CLAUDE.EXE** (macOS only): Claude plan limits (5-hour and weekly, whole account) and today's Claude Code
  tokens, added up over every login and Mac you set up. See the macOS notes.
- **TODO.EXE** (macOS only): to-do list. Click an item to tick it off; ADD, CLR (remove ticked) and EDIT buttons.
- **Claude Terminal**: Claude Code in a green or amber phosphor terminal.
- **Icons**: dot-matrix icons for Documents, Downloads, Pictures, Music and Videos, plus the
  Claude Terminal and SomaFM launchers. A second set, **Neon**, has contemporary line icons in lime,
  cyan and magenta (same 23 names; .ico, .icns and a Linux theme *RetroTerm-Neon*).

| | Windows | macOS | Linux |
|---|---|---|---|
| Widgets | Rainmeter (`Documents\Rainmeter\Skins\RetroTerm`) | Übersicht | Conky (Lua + Cairo) |
| Folder icons | `desktop.ini` | Finder custom icons | icon theme *RetroTerm-Green / -Amber* |
| Claude terminal | Windows Terminal profile | iTerm2 profile (Terminal.app fallback) | kitty / alacritty / konsole / gnome-terminal / xfce4-terminal / xterm |
| CRT effect | built in (`retroTerminalEffect`) | optional: cool-retro-term | optional: cool-retro-term (`crt = true`) |

## Install

Copy the `macos` or `linux` folder to the machine (USB stick, cloud drive, `scp`...), then:

```sh
# macOS
bash macos/install.sh                 # --theme amber  --no-folder-icons
# Linux (any distro: apt, dnf, pacman, zypper, xbps, apk)
bash linux/install.sh                 # --theme amber  --no-icons  --no-packages  --no-autostart
```

Each folder also has an `uninstall.sh`. It restores the previous icons/icon theme. On Linux, add
`--purge` to remove your settings too.

### Linux notes
- Needs Conky with Lua + Cairo. The installer picks the right package (`conky-all` on Debian/Ubuntu/Kali/Parrot).
- Clicking (headlines, drives, search box, buttons) needs **Conky 1.19+**. Older versions draw everything but ignore clicks.
- X11 sessions work everywhere. On Wayland the widgets run through XWayland; on GNOME Wayland they may not stay behind windows.
- Control: `retroterm start | stop | restart | status | theme green|amber`
- Settings: `~/.config/retroterm/config.lua` (location, feeds, positions, theme, `crt = true`).

### macOS notes
- Settings: `~/Library/Application Support/Übersicht/widgets/retroterm.widget/lib/config.js`.
- Tick *Launch Übersicht when I log in* in Übersicht's preferences.
- Right-click a panel for its menu: theme (this panel or all), reset position, hide, refresh. Bring a hidden panel back from Übersicht's menu bar icon.
- macOS may ask Terminal for permission to change the Documents/Downloads icons. Allow it, or use `--no-folder-icons`.
- CLAUDE.EXE: run `bash macos/claude-usage-setup.sh [name]` once in every login that uses Claude Code (`--remove` undoes it).
  It needs `jq` and a Pro or Max plan, and every login must use the same Claude account. It adds a silent `statusLine` command to
  `~/.claude/settings.json`; each time Claude Code replies, that saves the plan limits and today's token counts (no conversations)
  to `/Users/Shared/claude-usage/<name>.json`. To combine several Macs, sync that folder, for example with Syncthing
  (ignore permissions on). Keep scripts out of it: anyone who can write there could then run code in your other logins.
- TODO.EXE: the list is a plain text file, `~/.config/retroterm/todo.txt` (one `- [ ] item` per line, `- [ ] ! item` for urgent),
  so you can also edit it by hand. `todo.file` in `config.js` moves it; `uninstall.sh` leaves it alone.
- Claude Terminal: `~/Applications/Claude Terminal.app`. It uses iTerm2 if installed, otherwise recolors Terminal.app.
<<<<<<< HEAD
- Terminal.app profile: double-click `macos/terminal/RetroTerm-Cyberpunk.terminal` to add a profile that runs `claude` (it is named after the file; rename it in Settings > Profiles). Rebuild it on a Mac with `swift tools/build-terminal-app-profiles.swift [theme]`.
- Ghostty: if it is installed, `install.sh` copies the four themes to `~/.config/ghostty/themes`. Put `theme = RetroTerm-Cyberpunk` (or `-Green`, `-Amber`, `-White`) in your Ghostty config to use one. After uninstalling, remove that line.
=======
- Terminal.app and iTerm2 profiles: `install.sh` adds two sets in green, amber, white and cyberpunk. `RetroTerm-<Theme>` is a normal shell; `Claude-<Theme>` runs `claude` (in iTerm2: `RetroTerm <Theme>` and `Claude (RetroTerm <Theme>)`, green being just `Claude (RetroTerm)`).
  To add only the Terminal.app ones, run `bash macos/terminal-profiles.sh` (`--remove` deletes them); windows open and close while it works, and profiles you already have are left alone.
  Rebuild the files on a Mac with `swift tools/build-terminal-app-profiles.swift [theme ...]`.
>>>>>>> 9723ed2a68abdbb981e01f76b41952a543fd34fa

## Fonts
Windows uses **Consolas**. macOS and Linux use Consolas if you have it, otherwise **Inconsolata** (installed for you), which looks very close.
Small width differences are possible.

## Changing the art or colors
Everything is generated from three files, so all platforms stay identical:

- `shared/icon-grids.json`: every pixel icon (16×16; `#` bright, `+` dim)
- `shared/neon-icons.json`: the Neon line icons (24-unit grid, SVG shapes plus colors)
- `shared/palette.json`: widget and terminal colors

Rebuild on Windows (PowerShell):

```powershell
powershell -ExecutionPolicy Bypass -File tools\build-icons.ps1            # .ico, .icns, Linux icon themes, widget grids (-NeonNoGlow, -NeonNoTiles)
powershell -ExecutionPolicy Bypass -File tools\build-terminal-themes.ps1  # all terminal schemes
powershell -ExecutionPolicy Bypass -File tools\build-rainmeter-variants.ps1  # Rainmeter *-Amber/-White/-Cyberpunk.ini
powershell -ExecutionPolicy Bypass -File tools\build-vlc-skins.ps1        # players\vlc\RetroTerm-*.vlt (VLC skins, Windows/Linux)
powershell -ExecutionPolicy Bypass -File tools\build-player-themes.ps1    # players\musikcube\retroterm_*.json
```

Themes: **green** (P1), **amber** (P3), **white** (IBM P4), **cyberpunk** (cyan/magenta). Adding a theme to
`palette.json` and re-running the two scripts gives it a Rainmeter variant and a scheme for every terminal.
The Tauri app keeps its own copy of the colors in `app/src-tauri/default-config.json` (same values).
In Rainmeter, switch with right-click a skin > Variants. After adding new variant files, use Rainmeter's
*Refresh all* first, then choose the variant by name. Rainmeter stores the active variant as a position in the
sorted file list, so new files can shift which one loads.

## Layout

```
shared/        icon-grids.json, neon-icons.json, palette.json   (source of truth)
tools/         build-icons.ps1, build-terminal-themes.ps1, icon-lib.ps1, neon-lib.ps1
windows/       Windows Terminal scheme copies (the skins live in Documents\Rainmeter\Skins\RetroTerm)
macos/         install.sh, uninstall.sh, retroterm.widget/ (Übersicht), icons/*.icns, terminal/
linux/         install.sh, uninstall.sh, conky/, lua/, bin/, icons/ (icon themes), terminal/
```

## Test status (2026-12-27)
- Windows: running daily. Drive detection was tested by mapping and removing a drive letter.
- macOS: tested on a Mac Studio (two logins) and a MacBook. All four widgets work (SYSMON, WEATHER,
  NEWSFEED, CLAUDE), including the cyberpunk theme and CLAUDE.EXE combining both logins.
- Linux: tested in a Debian VM.
