-- RetroTerm WEATHER.EXE for Conky - Open-Meteo (no API key), dot-matrix icons.
-- Click the icon for the NWS forecast; middle-click to refresh.

local RT = dofile((os.getenv('HOME') or '.') .. '/.local/share/retroterm/lua/rt-common.lua')
local C, T = RT.CONFIG, RT.T
local W = 340
local FILE = RT.CACHE .. '/weather.json'
local POLL = (C.weather.pollMinutes or 15) * 60

local Wx = { ok = false }
local nextFetch = 0

local function kind(code, isDay)
  code = tonumber(code) or -1
  if code == 0 or code == 1 then return isDay and 'sun' or 'moon', (code == 0 and 'CLEAR' or 'MOSTLY CLEAR') end
  if code == 2 then return isDay and 'partly' or 'partlynight', 'PARTLY CLOUDY' end
  if code == 3 then return 'cloud', 'OVERCAST' end
  if code == 45 or code == 48 then return 'fog', 'FOG' end
  if code >= 51 and code <= 57 then return 'drizzle', 'DRIZZLE' end
  if code == 66 or code == 67 then return 'rain', 'FREEZING RAIN' end
  if code >= 61 and code <= 65 then return 'rain', 'RAIN' end
  if code >= 80 and code <= 82 then return 'rain', 'SHOWERS' end
  if (code >= 71 and code <= 77) or code == 85 or code == 86 then return 'snow', 'SNOW' end
  if code >= 95 then return 'storm', 'T-STORMS' end
  return 'none', 'UNKNOWN'
end

local function num(block, key) return tonumber(block:match('"' .. key .. '":(%-?[%d%.]+)')) end
local function arr(block, key)
  local t, s = {}, block:match('"' .. key .. '":%[(.-)%]')
  if s then for v in s:gmatch('[^,]+') do t[#t + 1] = (v:gsub('"', '')) end end
  return t
end
local function round(x) return x and math.floor(x + 0.5) or nil end
local function dow(date)
  local y, m, d = date:match('(%d+)-(%d+)-(%d+)')
  if not y then return '---' end
  return os.date('%a', os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 })):upper()
end

local function parse(raw)
  local cur, daily = raw:match('"current":(%b{})'), raw:match('"daily":(%b{})')
  if not cur or not daily then return false end
  local k, label = kind(num(cur, 'weather_code'), num(cur, 'is_day') == 1)
  local w = { ok = true, temp = round(num(cur, 'temperature_2m')), feels = round(num(cur, 'apparent_temperature')),
    hum = round(num(cur, 'relative_humidity_2m')), wind = round(num(cur, 'wind_speed_10m')),
    kind = k, label = label, time = cur:match('"time":"[^"]*T(%d%d:%d%d)"') or '--:--', days = {} }
  local dates, codes, hi, lo = arr(daily, 'time'), arr(daily, 'weather_code'), arr(daily, 'temperature_2m_max'), arr(daily, 'temperature_2m_min')
  for i = 1, #dates do
    local dk, dl = kind(codes[i], true)
    w.days[i] = { name = i == 1 and 'TODAY' or dow(dates[i]), kind = dk, label = dl, hi = round(tonumber(hi[i])), lo = round(tonumber(lo[i])) }
  end
  Wx = w
  return true
end

local function url()
  local w = C.weather
  return 'https://api.open-meteo.com/v1/forecast?latitude=' .. w.lat .. '&longitude=' .. w.lon
    .. '&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day'
    .. '&daily=weather_code,temperature_2m_max,temperature_2m_min&temperature_unit=fahrenheit&wind_speed_unit=mph&timezone=auto&forecast_days=4'
end

-- show the last cached result straight away
do local raw = RT.readfile(FILE); if raw then parse(raw) end end

local function g(v) return v == nil and '--' or tostring(v) end

function conky_rt_spacer() return RT.spacer() end

function conky_rt_draw()
  local cr, cs = RT.begin()
  if not cr then return end
  if os.time() >= nextFetch then RT.fetch(url(), FILE); nextFetch = os.time() + POLL end
  if RT.fetched(FILE) then
    local raw = RT.readfile(FILE)
    if not (raw and parse(raw)) then nextFetch = os.time() + 60 end
  end

  -- layout first, so the panel background is drawn at the right height
  local LH = RT.LH
  local yIcon = 10 + LH + 12 + 8
  local tyEnd = yIcon - 6 + 48 + (LH + 2) + LH + LH
  local yRule2 = math.max(yIcon + 80, tyEnd) + 8
  local yFcHead = yRule2 + 12
  local yCols = yFcHead + LH + 6
  local yFoot = yCols + LH + 4 + 48 + 4 + LH + 8
  local H = yFoot + LH + 14
  RT.contentH = H

  RT.panel(cr, W, H)
  local y = RT.header(cr, W, 'C:\\> WEATHER.EXE ' .. C.weather.zip, 10)
  RT.rule(cr, y + 6, W)

  -- icon + current conditions
  RT.pixel(cr, RT.GRIDS.weather[Wx.ok and Wx.kind or 'none'], 20, yIcon, 5, 1, true)
  RT.region(20, yIcon, 80, 80, function()
    RT.open('https://forecast.weather.gov/MapClick.php?lat=' .. C.weather.lat .. '&lon=' .. C.weather.lon)
  end)
  local tx = 126
  RT.text(cr, tx - 2, yIcon - 6, g(Wx.temp) .. '°F', T.fg, { size = 40, glowAlpha = 0.22 })
  local ty = yIcon - 6 + 48
  RT.text(cr, tx, ty, Wx.ok and Wx.label or 'NO CARRIER', T.fg); ty = ty + LH + 2
  RT.text(cr, tx, ty, 'FEELS ' .. g(Wx.feels) .. '°F', T.dim); ty = ty + LH
  RT.text(cr, tx, ty, 'HUM ' .. g(Wx.hum) .. '%  WIND ' .. g(Wx.wind) .. ' MPH', T.dim)
  RT.rule(cr, yRule2, W)

  RT.text(cr, 16, yFcHead, 'FORECAST  (HI / LO °F)', T.dim)
  for i = 1, 4 do
    local d = Wx.ok and Wx.days[i] or nil
    local cx = 54 + (i - 1) * 77
    RT.text(cr, cx, yCols, d and d.name or '---', T.fg, { align = 'center' })
    RT.pixel(cr, RT.GRIDS.weather[d and d.kind or 'none'], cx - 24, yCols + LH + 4, 3, 1, false)
    RT.text(cr, cx, yCols + LH + 4 + 48 + 4, d and (g(d.hi) .. ' / ' .. g(d.lo)) or '-- / --', T.fg, { align = 'center' })
  end
  RT.text(cr, 16, yFoot, C.weather.place .. ' ' .. C.weather.zip .. '  .  OBS ' .. (Wx.ok and Wx.time or '--:--'), T.dim)

  RT.scanlines(cr, W, H)
  RT.finish(cr, cs)
end

function conky_rt_mouse(event)
  return RT.mouse(event, function() nextFetch = 0 end)
end
