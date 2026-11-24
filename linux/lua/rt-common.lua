-- RetroTerm for Linux (Conky + Cairo) - shared drawing, config, async fetch and mouse helpers.
-- Works with Lua 5.1-5.4 and Conky 1.10+ (mouse clicks need Conky 1.19+).

require 'cairo'
pcall(require, 'cairo_xlib')

local M = {}
M.HOME = os.getenv('HOME') or '.'
M.SHARE = M.HOME .. '/.local/share/retroterm'
M.CACHE = (os.getenv('XDG_CACHE_HOME') or (M.HOME .. '/.cache')) .. '/retroterm'
os.execute('mkdir -p "' .. M.CACHE .. '"')

-- ---------------------------------------------------------------- config
local defaults = dofile(M.SHARE .. '/config.default.lua')
local user = {}
local cfgPath = (os.getenv('XDG_CONFIG_HOME') or (M.HOME .. '/.config')) .. '/retroterm/config.lua'
local ok, res = pcall(dofile, cfgPath)
if ok and type(res) == 'table' then user = res end
local function merge(a, b)
  local out = {}
  for k, v in pairs(a) do out[k] = v end
  for k, v in pairs(b) do
    if type(v) == 'table' and type(out[k]) == 'table' and #v == 0 then out[k] = merge(out[k], v) else out[k] = v end
  end
  return out
end
M.CONFIG = merge(defaults, user)

local THEMES = {
  green = { fg = { 51, 255, 102 }, dim = { 25, 120, 50 }, bg = { 4, 14, 6 }, warn = { 255, 90, 60 } },
  amber = { fg = { 255, 176, 0 }, dim = { 140, 90, 0 }, bg = { 16, 9, 0 }, warn = { 255, 70, 50 } },
}
M.T = THEMES[M.CONFIG.theme] or THEMES.green
M.GRIDS = dofile(M.SHARE .. '/lua/grids.lua')

-- ---------------------------------------------------------------- font
local function pickFont()
  local p = io.popen('fc-list : family 2>/dev/null')
  local have = p and p:read('*a') or ''
  if p then p:close() end
  for fam in tostring(M.CONFIG.font):gmatch('[^,]+') do
    fam = fam:gsub('^%s+', ''):gsub('%s+$', '')
    if fam == 'monospace' or have:find(fam, 1, true) then return fam end
  end
  return 'monospace'
end
M.FONT = pickFont()
M.SIZE = M.CONFIG.fontSize or 15
M.LH = math.floor(M.SIZE * 1.2 + 0.5)

-- ---------------------------------------------------------------- text helpers
function M.pad(s, n)
  s = tostring(s or '')
  if #s > n then return s:sub(1, n) end
  return s .. string.rep(' ', n - #s)
end
function M.lpad(s, n)
  s = tostring(s or '')
  return string.rep(' ', math.max(0, n - #s)) .. s
end
function M.bar(label, pct, width)
  pct = tonumber(pct) or 0
  width = width or 18
  if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end
  local n = math.floor(pct / 100 * width + 0.5)
  return M.pad(label, 9) .. '[' .. string.rep('|', n) .. string.rep('.', width - n) .. ']'
      .. M.lpad(tostring(math.floor(pct + 0.5)), 4) .. '%'
end
function M.scale(bytes)
  local units = { 'B', 'KB', 'MB', 'GB', 'TB', 'PB' }
  local i = 1
  bytes = tonumber(bytes) or 0
  while bytes >= 1024 and i < #units do bytes = bytes / 1024; i = i + 1 end
  return string.format('%.1f %s', bytes, units[i])
end
function M.shq(s) return "'" .. tostring(s):gsub("'", "'\\''") .. "'" end

-- ---------------------------------------------------------------- files / processes
function M.readfile(path)
  local f = io.open(path, 'rb')
  if not f then return nil end
  local s = f:read('*a'); f:close(); return s
end
function M.exists(path)
  local f = io.open(path, 'rb')
  if f then f:close(); return true end
  return false
end
function M.spawn(cmd) os.execute('(' .. cmd .. ') >/dev/null 2>&1 &') end
function M.open(target) M.spawn('xdg-open ' .. M.shq(target)) end

-- Download in the background; when finished, <file> is replaced and <file>.done appears.
function M.fetch(url, file, ua)
  M.spawn('curl -sL -m 25 -A ' .. M.shq(ua or 'Mozilla/5.0 (X11; Linux) RetroTerm') .. ' -o ' .. M.shq(file .. '.tmp') .. ' ' .. M.shq(url)
    .. ' && mv -f ' .. M.shq(file .. '.tmp') .. ' ' .. M.shq(file) .. '; touch ' .. M.shq(file .. '.done'))
end
-- returns true once after a fetch() of <file> has completed
function M.fetched(file)
  if M.exists(file .. '.done') then os.remove(file .. '.done'); return true end
  return false
end

-- ---------------------------------------------------------------- cairo
local function rgba(cr, c, a) cairo_set_source_rgba(cr, c[1] / 255, c[2] / 255, c[3] / 255, a or 1) end
M.rgba = rgba

function M.begin()
  if conky_window == nil then return nil end
  local cs = cairo_xlib_surface_create(conky_window.display, conky_window.drawable, conky_window.visual,
    conky_window.width, conky_window.height)
  local cr = cairo_create(cs)
  cairo_select_font_face(cr, M.FONT, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, M.SIZE)
  M.regions = {}
  return cr, cs
end
function M.finish(cr, cs)
  cairo_destroy(cr); cairo_surface_destroy(cs)
end

local cwCache = {}
function M.charw(cr, size)
  size = size or M.SIZE
  if cwCache[size] then return cwCache[size] end
  local w = size * 0.55
  local ok = pcall(function()
    local ext = cairo_text_extents_t:create()
    cairo_set_font_size(cr, size)
    cairo_text_extents(cr, 'MMMMMMMMMM', ext)
    w = ext.x_advance / 10
    if cairo_text_extents_t.destroy then cairo_text_extents_t:destroy(ext) end
  end)
  cairo_set_font_size(cr, M.SIZE)
  cwCache[size] = w
  return w
end

local function roundRect(cr, x, y, w, h, r)
  cairo_new_path(cr)
  cairo_arc(cr, x + w - r, y + r, r, -math.pi / 2, 0)
  cairo_arc(cr, x + w - r, y + h - r, r, 0, math.pi / 2)
  cairo_arc(cr, x + r, y + h - r, r, math.pi / 2, math.pi)
  cairo_arc(cr, x + r, y + r, r, math.pi, 3 * math.pi / 2)
  cairo_close_path(cr)
end

function M.panel(cr, w, h)
  roundRect(cr, 1, 1, w - 2, h - 2, 4)
  rgba(cr, M.T.bg, 0.92); cairo_fill_preserve(cr)
  rgba(cr, M.T.fg, 0.67); cairo_set_line_width(cr, 2); cairo_stroke(cr)
end

function M.scanlines(cr, w, h)
  cairo_set_source_rgba(cr, 0, 0, 0, 0.27)
  for y = 4, h - 3, 3 do cairo_rectangle(cr, 3, y, w - 6, 1) end
  cairo_fill(cr)
end

-- dashed divider at y
function M.rule(cr, y, w)
  rgba(cr, M.T.dim, 1)
  for x = 16, w - 18, 4 do cairo_rectangle(cr, x, y, 2, 1) end
  cairo_fill(cr)
end

-- text with phosphor glow; (x, top) is the top-left of the line box
function M.text(cr, x, top, s, color, opts)
  opts = opts or {}
  local size = opts.size or M.SIZE
  local lh = math.floor(size * 1.2 + 0.5)
  local base = top + math.floor(lh * 0.8)
  cairo_select_font_face(cr, M.FONT, CAIRO_FONT_SLANT_NORMAL, opts.bold and CAIRO_FONT_WEIGHT_BOLD or CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, size)
  if opts.align == 'right' then x = x - #s * M.charw(cr, size)
  elseif opts.align == 'center' then x = x - #s * M.charw(cr, size) / 2 end
  if not opts.noglow then
    rgba(cr, color, opts.glowAlpha or 0.16)
    for _, d in ipairs({ { -1, 0 }, { 1, 0 }, { 0, -1 }, { 0, 1 } }) do
      cairo_move_to(cr, x + d[1], base + d[2]); cairo_show_text(cr, s)
    end
  end
  rgba(cr, color, opts.alpha or 1)
  cairo_move_to(cr, x, base); cairo_show_text(cr, s)
  cairo_select_font_face(cr, M.FONT, CAIRO_FONT_SLANT_NORMAL, CAIRO_FONT_WEIGHT_NORMAL)
  cairo_set_font_size(cr, M.SIZE)
  return x + #s * M.charw(cr, size)
end

-- 16x16 dot-matrix icon ('#' bright, '+' dim)
function M.pixel(cr, grid, x, y, cell, gap, glow)
  if not grid then return end
  if glow then
    rgba(cr, M.T.fg, 0.15)
    for gy = 1, 16 do
      local row = grid[gy] or ''
      for gx = 1, 16 do
        if row:sub(gx, gx) == '#' then cairo_rectangle(cr, x + (gx - 1) * cell - 1, y + (gy - 1) * cell - 1, cell - gap + 2, cell - gap + 2) end
      end
    end
    cairo_fill(cr)
  end
  for pass = 1, 2 do
    local want = pass == 1 and '#' or '+'
    rgba(cr, M.T.fg, pass == 1 and 1 or 0.47)
    for gy = 1, 16 do
      local row = grid[gy] or ''
      for gx = 1, 16 do
        if row:sub(gx, gx) == want then cairo_rectangle(cr, x + (gx - 1) * cell, y + (gy - 1) * cell, cell - gap, cell - gap) end
      end
    end
    cairo_fill(cr)
  end
end

-- blinking prompt + clock header; returns the y below it
function M.header(cr, w, prompt, y)
  y = y or 10
  local x = M.text(cr, 16, y, prompt, M.T.fg)
  if os.time() % 2 == 0 then M.text(cr, x, y, '_', M.T.fg) end
  M.text(cr, w - 16, y, os.date('%H:%M'), M.T.dim, { align = 'right' })
  return y + M.LH
end

-- ---------------------------------------------------------------- mouse (Conky 1.19+)
M.regions = {}
function M.region(x, y, w, h, fn) M.regions[#M.regions + 1] = { x, y, x + w, y + h, fn } end
local function btn(b)
  if b == 1 or b == 'left' then return 'left' end
  if b == 2 or b == 'middle' then return 'middle' end
  if b == 3 or b == 'right' then return 'right' end
  return tostring(b)
end
function M.mouse(event, onMiddle)
  if event.type ~= 'button_down' then return false end
  local b = btn(event.button)
  if b == 'middle' then if onMiddle then onMiddle() end; return true end
  if b ~= 'left' then return false end
  for i = #M.regions, 1, -1 do
    local r = M.regions[i]
    if event.x >= r[1] and event.x <= r[3] and event.y >= r[2] and event.y <= r[4] then r[5](); return true end
  end
  return false
end

-- window height follows content: conky.text = '${lua_parse rt_spacer}'
M.contentH = 200
function M.spacer() return '${voffset ' .. math.max(0, M.contentH - M.LH) .. '}' end

return M
