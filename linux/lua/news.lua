-- RetroTerm NEWSFEED.EXE for Conky - security news ticker (hacks, breaches, ransomware, exploits).
-- Click a headline to open it, click the search box to search, CLR / WEB buttons, middle-click to re-poll.

local RT = dofile((os.getenv('HOME') or '.') .. '/.local/share/retroterm/lua/rt-common.lua')
local C, T = RT.CONFIG, RT.T
local W = 480
local POLL = (C.news.pollMinutes or 15) * 60
local QFILE = RT.CACHE .. '/query.txt'

-- Outage wording. Deliberately no bare "down" (takedown, shutdown) or "disrupt" (police "disrupt botnet").
local OUTAGE = { 'outage', 'downtime', '%f[%w]went down%f[%W]', '%f[%w]goes down%f[%W]', '%f[%w]go down%f[%W]', '%f[%w]is down%f[%W]',
  'knock.-offline', 'taken offline', 'went offline', 'goes offline', 'service disruption', 'disrupts service', 'disrupted service' }
local OUTAGE_DAYS, OUTAGE_ALERT = 7, 3
local OUTFILE = RT.CACHE .. '/outages.txt'

-- first matching rule wins: { tag, severe, patterns... }
-- OUTAGE sits after the attribution tags (a ransomware outage stays RANSOM) but ahead of PHISH/VULN/HACK,
-- so "bug caused outage" or "rules out cyberattack in outage" reads as an outage.
local TAGS = {
  { 'RANSOM', true, 'ransom' },
  { '0-DAY', true, 'zero%-day', '0%-day', 'zeroday' },
  { 'BREACH', true, 'breach', 'leak', 'exposed', 'stolen', 'data theft', 'records', 'customer data', 'personal data', 'extort' },
  { 'BUSTED', false, 'arrest', 'charged', 'sentenced', 'extradit', 'indict', 'pleads guilty', 'seiz', 'takedown', 'dismantl' },
  { 'APT', false, 'apt%d', 'state%-sponsored', 'nation%-state', 'espionage', 'chinese hack', 'russian hack', 'north korea', 'iranian hack', 'lazarus', 'typhoon' },
  { 'OUTAGE', false, (unpack or table.unpack)(OUTAGE) },
  { 'PHISH', false, 'phish', 'scam', 'fraud', 'social engineering', 'smish', 'vish' },
  { 'MALWR', false, 'malware', 'trojan', 'botnet', 'spyware', 'backdoor', 'stealer', 'rootkit', 'worm', 'loader', 'rat ', 'wiper', 'malicious' },
  { 'VULN', false, 'vulnerab', 'flaw', 'cve%-', 'exploit', 'patch', ' bug', 'remote code', 'known exploited' },
  { 'HACK', false, 'hack', 'attack', 'compromis', 'intrusion', 'cyberattack', 'cyber attack', 'cybercrim', 'cyber%-attack', 'ddos', 'threat actor', 'credential', 'account takeover', 'supply chain', 'cisa' },
}

local everything, tagged, items, query = {}, {}, {}, ''
local nextFetch, tickX = 0, 0

-- ---------- text ----------
local UTF8 = { ['\226\128\152'] = "'", ['\226\128\153'] = "'", ['\226\128\156'] = '"', ['\226\128\157'] = '"',
  ['\226\128\147'] = '-', ['\226\128\148'] = '-', ['\226\128\166'] = '...', ['\194\160'] = ' ' }
local ENT = { amp = '&', lt = '<', gt = '>', quot = '"', apos = "'", nbsp = ' ', rsquo = "'", lsquo = "'", ldquo = '"', rdquo = '"', ndash = '-', mdash = '-', hellip = '...' }
local NUMENT = { [8216] = "'", [8217] = "'", [8220] = '"', [8221] = '"', [8211] = '-', [8212] = '-', [8230] = '...', [160] = ' ' }
local function numEntity(n)
  n = tonumber(n)
  if not n then return '' end
  if NUMENT[n] then return NUMENT[n] end
  if n >= 32 and n < 127 then return string.char(n) end
  return ''
end
local function clean(s)
  if not s then return '' end
  s = s:gsub('<!%[CDATA%[(.-)%]%]>', '%1'):gsub('<[^>]+>', '')
  for k, v in pairs(UTF8) do s = s:gsub(k, v) end
  s = s:gsub('&#[xX](%x+);', function(h) return numEntity(tonumber(h, 16)) end)
  s = s:gsub('&#(%d+);', numEntity)
  s = s:gsub('&(%a+);', function(e) return ENT[e] or '' end)
  s = s:gsub('[\128-\255]', '')            -- keep it 7-bit like the Windows skin
  s = s:gsub('%s+', ' '):gsub('^ ', ''):gsub(' $', '')
  return s
end

-- ---------- dates (UTC arithmetic) ----------
local MON = { Jan = 1, Feb = 2, Mar = 3, Apr = 4, May = 5, Jun = 6, Jul = 7, Aug = 8, Sep = 9, Oct = 10, Nov = 11, Dec = 12 }
local TZ = { GMT = 0, UTC = 0, UT = 0, Z = 0, EST = -5, EDT = -4, CST = -6, CDT = -5, MST = -7, MDT = -6, PST = -8, PDT = -7 }
local function days(y, m, d)
  y = (m <= 2) and (y - 1) or y
  local era = math.floor(y / 400); local yoe = y - era * 400
  local doy = math.floor((153 * ((m + 9) % 12) + 2) / 5) + d - 1
  return era * 146097 + yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy - 719468
end
local function utc(y, m, d, h, mi, s) return days(y, m, d) * 86400 + h * 3600 + mi * 60 + s end
local function parseDate(str)
  if not str then return 0 end
  local d, mon, y, h, mi, s, tz = str:match('(%d+)%s+(%a+)%s+(%d+)%s+(%d+):(%d+):?(%d*)%s*([%+%-]?%w*)')
  if not d or not MON[mon] then return 0 end
  local t = utc(tonumber(y), MON[mon], tonumber(d), tonumber(h), tonumber(mi), tonumber(s) or 0)
  local sign, oh, om = tz:match('^([%+%-])(%d%d)(%d%d)$')
  if sign then return t - (tonumber(oh) * 3600 + tonumber(om) * 60) * (sign == '-' and -1 or 1) end
  return t - (TZ[tz] or 0) * 3600
end
local function nowUtc() local u = os.date('!*t'); return utc(u.year, u.month, u.day, u.hour, u.min, u.sec) end
local function age(t)
  if t == 0 then return '--' end
  local s = math.max(0, nowUtc() - t)
  if s < 3600 then return math.floor(s / 60) .. 'm' end
  if s < 86400 then return math.floor(s / 3600) .. 'h' end
  return math.floor(s / 86400) .. 'd'
end

-- ---------- parsing / filtering ----------
local function classify(title)
  local low = title:lower() .. ' '
  for _, rule in ipairs(TAGS) do
    for i = 3, #rule do if low:find(rule[i]) then return rule[1], rule[2] end end
  end
  return nil
end

local function isOutage(title)
  local low = title:lower() .. ' '
  for _, p in ipairs(OUTAGE) do if low:find(p) then return true end end
  return false
end

-- Outage counter: headlines that mention an outage, whatever their tag (a ransomware outage counts too).
-- Feeds only hold the last day or two, so the 7-day window is kept in a small file: "<time>\t<key>" per line.
local outages, outageCount = nil, 0
local function updateOutages(all)
  if not outages then
    outages = {}
    for line in ((RT.readfile(OUTFILE) or '') .. ''):gmatch('[^\n]+') do
      local t, k = line:match('^(%d+)\t(.+)$')
      if t then outages[k] = tonumber(t) end
    end
  end
  local cut, changed = nowUtc() - OUTAGE_DAYS * 86400, false
  for k, t in pairs(outages) do if t < cut then outages[k] = nil; changed = true end end
  for _, it in ipairs(all) do
    if it.outage and it.t >= cut and outages[it.key] ~= it.t then outages[it.key] = it.t; changed = true end
  end
  local n = 0
  for _ in pairs(outages) do n = n + 1 end
  outageCount = n
  if changed then
    local f = io.open(OUTFILE, 'w')
    if f then for k, t in pairs(outages) do f:write(t, '\t', k, '\n') end f:close() end
  end
end

local function applyFilter()
  if query == '' then items = tagged; return end
  local words = {}
  for w in query:lower():gmatch('%S+') do words[#words + 1] = w end
  local out = {}
  for _, it in ipairs(everything) do
    local hay = (it.title .. ' ' .. it.tag .. ' ' .. it.src):lower()
    local ok = true
    for _, w in ipairs(words) do if not hay:find(w, 1, true) then ok = false; break end end
    if ok then out[#out + 1] = it end
  end
  items = out
end

local function feedFile(i) return RT.CACHE .. '/feed' .. i .. '.xml' end

local function rebuild()
  local all, seen = {}, {}
  for i, f in ipairs(C.news.feeds) do
    local raw = RT.readfile(feedFile(i)) or ''
    for block in raw:gmatch('<item[%s>].-</item>') do
      local title = clean(block:match('<title[^>]*>(.-)</title>'))
      local link = clean(block:match('<link[^>]*>(.-)</link>'))
      local key = title:lower():gsub('%W', ''):sub(1, 60)
      if title ~= '' and not seen[key] then
        seen[key] = true
        local tag, severe = classify(title)
        all[#all + 1] = { title = title, link = link, t = parseDate(block:match('<pubDate>(.-)</pubDate>')),
          src = f.src, tag = tag or 'INFO', severe = severe, onTopic = tag ~= nil, key = key, outage = isOutage(title) }
      end
    end
  end
  table.sort(all, function(a, b) return a.t > b.t end)
  updateOutages(all)
  everything, tagged = all, {}
  for _, it in ipairs(all) do if it.onTopic then tagged[#tagged + 1] = it end end
  applyFilter()
end
rebuild()   -- show cached headlines immediately

local function fetchAll()
  for i, f in ipairs(C.news.feeds) do RT.fetch(f.url, feedFile(i)) end
  nextFetch = os.time() + POLL
end

local function setQuery(q)
  query = tostring(q or ''):gsub('[%c%[%]#"]', ''):gsub('^%s+', ''):gsub('%s+$', '')
  applyFilter()
end

local function urlencode(s)
  return (s:gsub('[^%w%-%._~ ]', function(c) return string.format('%%%02X', c:byte()) end):gsub(' ', '+'))
end

-- word-wrap to at most 2 lines of n chars
local function wrap2(s, n)
  local lines, line = {}, ''
  for word in s:gmatch('%S+') do
    if line == '' then line = word
    elseif #line + 1 + #word <= n then line = line .. ' ' .. word
    else lines[#lines + 1] = line; line = word end
  end
  if line ~= '' then lines[#lines + 1] = line end
  if #lines > 2 then lines = { lines[1], lines[2] } ; lines[2] = lines[2]:sub(1, n - 3) .. '...' end
  for i, l in ipairs(lines) do if #l > n then lines[i] = l:sub(1, n - 3) .. '...' end end
  return lines
end

function conky_rt_spacer() return RT.spacer() end

function conky_rt_draw()
  local cr, cs = RT.begin()
  if not cr then return end

  if os.time() >= nextFetch then fetchAll() end
  local any = false
  for i = 1, #C.news.feeds do if RT.fetched(feedFile(i)) then any = true end end
  if any then rebuild() end
  if RT.exists(QFILE) then setQuery(RT.readfile(QFILE)); os.remove(QFILE) end

  local LH, cw = RT.LH, RT.charw(cr)
  local metaSize = math.floor(RT.SIZE * 0.82 + 0.5)
  local metaLH = math.floor(metaSize * 1.2 + 0.5)
  local maxChars = math.floor((W - 32) / cw)

  -- layout pass: wrap titles to know the height
  local shown = {}
  for i = 1, math.min(#items, C.news.items) do shown[i] = { it = items[i], lines = wrap2(items[i].title, maxChars) } end
  local listH = 0
  for _, s in ipairs(shown) do listH = listH + 8 + metaLH + 1 + #s.lines * LH end
  if #shown == 0 then listH = 8 + LH * 2 end
  local H = 10 + LH + 12 + 6 + 22 + 8 + 22 + 8 + 12 + listH + 8 + 12 + LH + 14
  RT.contentH = H

  RT.panel(cr, W, H)
  local y = RT.header(cr, W, 'C:\\> NEWSFEED.EXE /SEC /BREACH', 10)
  RT.rule(cr, y + 6, W); y = y + 12 + 6

  -- search bar
  local boxW = W - 32 - 100
  RT.rgba(cr, T.bg, 1); cairo_rectangle(cr, 16, y, boxW, 22); cairo_fill(cr)
  RT.rgba(cr, T.fg, 0.67); cairo_set_line_width(cr, 1); cairo_rectangle(cr, 16.5, y + 0.5, boxW - 1, 21); cairo_stroke(cr)
  local tx = RT.text(cr, 22, y + 2, 'SEARCH> ', T.fg)
  local qtext = query ~= '' and query or 'type to search recent events...'
  local room = math.floor((boxW - (tx - 16) - 6) / cw)
  RT.text(cr, tx, y + 2, qtext:sub(1, room), query ~= '' and T.fg or T.dim)
  RT.region(16, y, boxW, 22, function()
    RT.spawn(RT.shq(RT.SHARE .. '/bin/retroterm-search') .. ' ' .. RT.shq(query) .. ' > ' .. RT.shq(QFILE .. '.tmp')
      .. ' && mv -f ' .. RT.shq(QFILE .. '.tmp') .. ' ' .. RT.shq(QFILE))
  end)
  for b, label in ipairs({ 'CLR', 'WEB' }) do
    local bx = 16 + boxW + 6 + (b - 1) * 50
    RT.rgba(cr, T.dim, 0.35); cairo_rectangle(cr, bx, y, 44, 22); cairo_fill(cr)
    RT.rgba(cr, T.fg, 0.67); cairo_rectangle(cr, bx + 0.5, y + 0.5, 43, 21); cairo_stroke(cr)
    RT.text(cr, bx + 22, y + 2, label, T.fg, { align = 'center' })
  end
  RT.region(16 + boxW + 6, y, 44, 22, function() setQuery('') end)
  RT.region(16 + boxW + 56, y, 44, 22, function()
    RT.open('https://duckduckgo.com/?q=' .. urlencode((query ~= '' and query or 'data breach') .. ' hack OR breach OR cyberattack') .. '&iar=news&ia=news')
  end)
  y = y + 22 + 8

  -- reverse-video ticker
  local parts = {}
  for i = 1, math.min(12, #tagged) do parts[#parts + 1] = tagged[i].tag .. ': ' .. tagged[i].title:upper() end
  local ticker = #parts > 0 and ('  +++  ' .. table.concat(parts, '  +++  ')) or '  +++  NO CARRIER - WAITING FOR FEEDS  '
  local tw = #ticker * RT.charw(cr)
  local dt = (conky_info and tonumber(conky_info.update_interval)) or 0.15
  tickX = (tickX + (C.news.tickerCharsPerSecond or 4) * cw * dt) % math.max(1, tw)
  RT.rgba(cr, T.fg, 0.9); cairo_rectangle(cr, 16, y, W - 32, 22); cairo_fill(cr)
  cairo_save(cr)
  cairo_rectangle(cr, 16, y, W - 32, 22); cairo_clip(cr)
  RT.text(cr, 20 - tickX, y + 2, ticker, T.bg, { bold = true, noglow = true })
  RT.text(cr, 20 - tickX + tw, y + 2, ticker, T.bg, { bold = true, noglow = true })
  cairo_restore(cr)
  y = y + 22 + 8
  RT.rule(cr, y, W); y = y + 12

  -- headlines
  if #shown == 0 then
    RT.text(cr, 16, y + 8, query ~= '' and 'No matches in recent feeds.' or 'Waiting for feeds...', T.fg)
    if query ~= '' then RT.text(cr, 16, y + 8 + LH, 'Click WEB to search the wider news.', T.fg) end
    y = y + 8 + LH * 2
  end
  for _, s in ipairs(shown) do
    local it = s.it
    y = y + 8
    local meta = RT.pad(it.tag, 7) .. RT.lpad(age(it.t), 4) .. '  ' .. it.src
    RT.text(cr, 16, y, meta, it.severe and T.warn or T.dim, { size = metaSize })
    y = y + metaLH + 1
    local top = y
    for _, l in ipairs(s.lines) do RT.text(cr, 16, y, l, T.fg); y = y + LH end
    local link = it.link
    RT.region(16, top, W - 32, #s.lines * LH, function() if link ~= '' then RT.open(link) end end)
  end

  y = y + 8
  RT.rule(cr, y, W); y = y + 12
  local poll = '  .  POLL ' .. (C.news.pollMinutes or 15) .. 'M'
  if query ~= '' then
    RT.text(cr, 16, y, #items .. " HITS FOR '" .. query:upper():sub(1, 18) .. "' IN " .. #everything .. ' ITEMS' .. poll, T.dim)
  else
    -- 3+ outage headlines in 7 days = possible pattern: counter in the warning color
    local x = RT.text(cr, 16, y, #items .. ' ITEMS  .  ' .. #C.news.feeds .. ' FEEDS  .  ', T.dim)
    x = RT.text(cr, x, y, 'OUTAGES ' .. OUTAGE_DAYS .. 'D: ' .. outageCount, outageCount >= OUTAGE_ALERT and T.warn or T.dim)
    RT.text(cr, x, y, poll, T.dim)
  end

  RT.scanlines(cr, W, H)
  RT.finish(cr, cs)
end

function conky_rt_mouse(event)
  return RT.mouse(event, function() nextFetch = 0 end)
end
