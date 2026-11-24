-- RetroTerm for Linux - default settings.
-- Don't edit this file: copy any setting you want to change into ~/.config/retroterm/config.lua
-- (install.sh creates it), e.g.
--   return { theme = 'amber', weather = { zip = '10001', place = 'NEW YORK NY', lat = 40.75, lon = -73.99 } }
-- Then run: retroterm restart

return {
  theme = 'green',              -- 'green' or 'amber'
  -- First installed family wins. Consolas matches Windows exactly; Inconsolata is installed by install.sh.
  font = 'Consolas, Inconsolata, DejaVu Sans Mono, monospace',
  fontSize = 15,

  -- Panel positions (pixels from the top-right corner of the screen)
  position = {
    weather = { x = 20,  y = 40 },
    sysmon  = { x = 20,  y = 390 },   -- below weather; grows downward when drives are plugged in
    news    = { x = 380, y = 40 },
  },

  sysmon = {
    warnAt = 90,
    maxDrives = 10,
    drivePoll = 3,                   -- seconds between drive scans (plug/unplug detection)
    labels = { ['/'] = 'ROOT', ['/home'] = 'HOME' },
  },

  weather = {
    zip = '20170', place = 'HERNDON VA', lat = 38.9696, lon = -77.3861,
    pollMinutes = 15,
  },

  news = {
    pollMinutes = 15,
    items = 7,
    tickerCharsPerSecond = 4,
    feeds = {
      { src = 'BLEEPINGCOMPUTER', url = 'https://www.bleepingcomputer.com/feed/' },
      { src = 'HACKERNEWS',       url = 'https://feeds.feedburner.com/TheHackersNews' },
      { src = 'KREBS',            url = 'https://krebsonsecurity.com/feed/' },
      { src = 'DATABREACHES',     url = 'https://databreaches.net/feed/' },
      { src = 'THE RECORD',       url = 'https://therecord.media/feed' },
      { src = 'SECURITYWEEK',     url = 'https://www.securityweek.com/feed/' },
      { src = 'DARKREADING',      url = 'https://www.darkreading.com/rss.xml' },
    },
  },
}
