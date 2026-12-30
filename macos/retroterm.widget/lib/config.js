// RetroTerm for macOS (Übersicht) - all user settings live here.
// After editing, Übersicht reloads the widgets automatically.

export const CONFIG = {
  theme: "green", // "green", "amber", "white" or "cyberpunk"

  // Consolas matches Windows exactly if you have it (it ships with Microsoft Office);
  // otherwise Inconsolata (installed by install.sh), then Menlo.
  font: "Consolas, Inconsolata, Menlo, monospace",
  fontSize: 15,

  // Starting position of each panel (pixels from the top/right edge of the screen).
  // Drag a panel by its title bar to move it; double-click the title bar to put it back here.
  position: {
    weather: { top: 40, right: 20 },
    sysmon: { top: 390, right: 20 }, // below weather; grows downward as drives are plugged in
    news: { top: 40, right: 380 },
    claude: { top: 40, right: 880 }, // left of news
    todo: { top: 450, right: 880 }, // below claude; grows downward as items are added
  },

  sysmon: {
    warnAt: 90, // % at which a bar turns red
    maxDrives: 10,
    // Names shown for particular mount points (otherwise the volume name is used)
    labels: { "/System/Volumes/Data": "MAC HD", "/": "MAC HD" },
  },

  claude: {
    warnAt: 80, // % of a plan limit at which its bar changes color
  },

  todo: {
    file: "~/.config/retroterm/todo.txt", // plain text, one "- [ ] item" per line
    items: 12, // most items shown at once
  },

  weather: {
    zip: "20170",
    place: "HERNDON VA",
    lat: 38.9696,
    lon: -77.3861,
    pollMinutes: 15,
  },

  news: {
    pollMinutes: 15,
    items: 7,
    tickerCharsPerSecond: 4, // Windows default (TickSpeed 0.6)
    feeds: [
      { src: "BLEEPINGCOMPUTER", url: "https://www.bleepingcomputer.com/feed/" },
      { src: "HACKERNEWS", url: "https://feeds.feedburner.com/TheHackersNews" },
      { src: "KREBS", url: "https://krebsonsecurity.com/feed/" },
      { src: "DATABREACHES", url: "https://databreaches.net/feed/" },
      { src: "THE RECORD", url: "https://therecord.media/feed" },
      { src: "SECURITYWEEK", url: "https://www.securityweek.com/feed/" },
      { src: "DARKREADING", url: "https://www.darkreading.com/rss.xml" },
    ],
  },
};
