-- RetroTerm SYSMON.EXE for Conky: CPU / memory / drives.
-- Drives: / and /home plus anything mounted under /media, /run/media or /mnt
-- (USB sticks, external disks, network shares). They appear when plugged in
-- and disappear when unmounted. Click a drive to open it.

local RT = dofile((os.getenv('HOME') or '.') .. '/.local/share/retroterm/lua/rt-common.lua')
local C, T = RT.CONFIG, RT.T
local W = 340

local state = { cpu = 0, hist = {}, memUsed = 0, memTotal = 0, uptime = 0, drives = {}, lastDrives = -1000, prevTotal = nil, prevIdle = nil }

local SKIP_FS = { tmpfs = 1, devtmpfs = 1, squashfs = 1, overlay = 1, efivarfs = 1, ramfs = 1, autofs = 1, proc = 1, sysfs = 1,
  ['fuse.snapfuse'] = 1, ['fuse.portal'] = 1, ['fuse.gvfsd-fuse'] = 1, nsfs = 1, cgroup2 = 1, iso9660 = 0 }
local NET_FS = { nfs = 1, nfs4 = 1, cifs = 1, smb3 = 1, ['fuse.sshfs'] = 1, sshfs = 1, davfs = 1, ['fuse.rclone'] = 1 }

local function readCpu()
  local s = RT.readfile('/proc/stat') or ''
  local nums = {}
  for n in (s:match('^cpu%s+([^\n]+)') or ''):gmatch('%d+') do nums[#nums + 1] = tonumber(n) end
  local total = 0
  for i = 1, math.min(#nums, 8) do total = total + nums[i] end
  local idle = (nums[4] or 0) + (nums[5] or 0)
  if state.prevTotal and total > state.prevTotal then
    state.cpu = 100 * (1 - (idle - state.prevIdle) / (total - state.prevTotal))
  end
  state.prevTotal, state.prevIdle = total, idle
  state.hist[#state.hist + 1] = state.cpu
  if #state.hist > 400 then table.remove(state.hist, 1) end
end

local function readMem()
  local s = RT.readfile('/proc/meminfo') or ''
  local total = tonumber(s:match('MemTotal:%s+(%d+)')) or 0
  local avail = tonumber(s:match('MemAvailable:%s+(%d+)')) or 0
  state.memTotal, state.memUsed = total * 1024, (total - avail) * 1024
  state.uptime = tonumber((RT.readfile('/proc/uptime') or '0'):match('^(%d+)')) or 0
end

local function readDrives()
  local p = io.popen('LC_ALL=C df -P -T -B1 2>/dev/null')
  if not p then return end
  local out = p:read('*a'); p:close()
  local list, seenDev = {}, {}
  for line in out:gmatch('[^\n]+') do
    local dev, fstype, size, used, avail, mnt = line:match('^(%S+)%s+(%S+)%s+(%d+)%s+(%d+)%s+(%d+)%s+%S+%s+(.+)$')
    if dev and SKIP_FS[fstype] ~= 1 and tonumber(size) > 0 then
      mnt = mnt:gsub('\\040', ' ')
      local wanted = mnt == '/' or mnt == '/home' or mnt:match('^/media/') or mnt:match('^/run/media/') or mnt:match('^/mnt/')
      if wanted and not seenDev[dev] then
        seenDev[dev] = true
        local tag = nil
        if NET_FS[fstype] then tag = 'NET'
        elseif mnt ~= '/' and mnt ~= '/home' then tag = 'EXT' end
        local name = C.sysmon.labels[mnt] or (mnt:match('([^/]+)$') or mnt):upper()
        list[#list + 1] = { mount = mnt, name = name, total = tonumber(size), free = tonumber(avail), tag = tag }
      end
    end
  end
  state.drives = list
end

local function uptimeText(s)
  return string.format('%dd %02d:%02d', math.floor(s / 86400), math.floor(s % 86400 / 3600), math.floor(s % 3600 / 60))
end

function conky_rt_spacer() return RT.spacer() end

function conky_rt_draw()
  local cr, cs = RT.begin()
  if not cr then return end
  readCpu(); readMem()
  if os.time() - state.lastDrives >= (C.sysmon.drivePoll or 3) then readDrives(); state.lastDrives = os.time() end

  local LH, warnAt = RT.LH, C.sysmon.warnAt
  local function col(p) return p >= warnAt and T.warn or T.fg end
  local drives = {}
  for i = 1, math.min(#state.drives, C.sysmon.maxDrives) do drives[i] = state.drives[i] end
  local H = 10 + LH + 12 + LH + 5 + 38 + 6 + LH + 6 + LH * 2 + 12 + LH + #drives * (LH * 2 + 4) + 14
  RT.contentH = H

  RT.panel(cr, W, H)
  local y = RT.header(cr, W, 'C:\\> SYSMON.EXE', 10)
  RT.rule(cr, y + 6, W); y = y + 12

  RT.text(cr, 16, y, RT.bar('CPU', state.cpu), col(state.cpu)); y = y + LH + 5
  -- histogram
  local gw, gh = W - 32, 38
  RT.rgba(cr, T.dim, 0.12); cairo_rectangle(cr, 16, y, gw, gh); cairo_fill(cr)
  RT.rgba(cr, T.dim, 0.63); cairo_set_line_width(cr, 1); cairo_rectangle(cr, 16.5, y + 0.5, gw - 1, gh - 1); cairo_stroke(cr)
  RT.rgba(cr, T.fg, 0.67)
  local n = #state.hist
  for i = 0, math.min(n, gw - 2) - 1 do
    local v = state.hist[n - i] or 0
    local h = math.max(0, math.min(100, v)) / 100 * (gh - 2)
    cairo_rectangle(cr, 16 + gw - 2 - i, y + gh - 1 - h, 1, h)
  end
  cairo_fill(cr)
  y = y + gh + 6

  RT.text(cr, 16, y, 'UPTIME   ' .. uptimeText(state.uptime), T.dim); y = y + LH + 6
  local memPct = state.memTotal > 0 and state.memUsed / state.memTotal * 100 or 0
  RT.text(cr, 16, y, RT.bar('MEM', memPct), col(memPct)); y = y + LH
  RT.text(cr, 16, y, '         ' .. RT.scale(state.memUsed) .. ' used of ' .. RT.scale(state.memTotal), T.dim); y = y + LH
  RT.rule(cr, y + 6, W); y = y + 12

  RT.text(cr, 16, y, 'DIR /DRIVES', T.dim); y = y + LH
  for _, d in ipairs(drives) do
    y = y + 4
    local pct = d.total > 0 and 100 - d.free / d.total * 100 or 0
    RT.text(cr, 16, y, RT.bar(d.name, pct), col(pct))
    RT.text(cr, 16, y + LH, '         ' .. RT.scale(d.free) .. ' free of ' .. RT.scale(d.total) .. (d.tag and ('  . ' .. d.tag) or ''), T.dim)
    local m = d.mount
    RT.region(0, y, W, LH * 2, function() RT.open(m) end)
    y = y + LH * 2
  end

  RT.scanlines(cr, W, H)
  RT.finish(cr, cs)
end

function conky_rt_mouse(event) return RT.mouse(event) end
