// RetroTerm panel renderer. Every window loads this page; its window label
// ("sysmon", "weather" or "news") picks the panel. The Rust backend supplies
// system stats and fetches the web data, so this file is the same on every OS.
import * as K from "./core.js";
import { GRIDS } from "./grids.js";

const { invoke } = window.__TAURI__.core;
const { listen } = window.__TAURI__.event;
const win = window.__TAURI__.window.getCurrentWindow();
const WIDGET = win.label;
const panel = document.getElementById("panel");

let CFG = await invoke("get_config");
let T = K.THEMES.green;

// ---------------------------------------------------------------- helpers
const esc = (s) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const $ = (sel) => panel.querySelector(sel);
// panels use white-space:pre for column alignment, so template indentation must not reach the DOM
const tidy = (html) => html.replace(/>\s+</g, "><").trim();
const cls = (pct) => (pct >= CFG.sysmon.warnAt ? "warn" : "");
const open = (target) => invoke("open_target", { target }).catch(() => {});

// Colors go to the screen unchanged on every OS, like Rainmeter. Windows (WebView2 is told to skip
// color management) and Linux (WebKitGTK doesn't do it) take them as sRGB; macOS always color-manages,
// so there the same numbers are given in the Mac display's own space (Display P3).
const CS = /Macintosh|Mac OS X/.test(navigator.userAgent) ? "display-p3" : "srgb";
const comps = (c) => c.map((v) => +(v / 255).toFixed(4)).join(" ");
const col = (c, a = 1) => `color(${CS} ${comps(c)} / ${a})`;

function applyTheme() {
  // themes live in the settings ("themes": { key: { fg, dim, bg, warn } }) so users can add their own
  // each panel may have its own color ("panels": { news: { theme: "amber" } }); empty = the global theme
  const themes = CFG.themes || {};
  const own = CFG.panels && CFG.panels[WIDGET] && CFG.panels[WIDGET].theme;
  const key = own && themes[own] ? own : CFG.theme;
  const th = themes[key] || themes.green;
  const ok = th && ["fg", "dim", "bg", "warn"].every((k) => Array.isArray(th[k]) && th[k].length === 3);
  T = ok ? th : K.THEMES[key] || K.THEMES.green;
  const r = document.documentElement.style;
  r.setProperty("--cs", CS);
  for (const k of ["fg", "dim", "bg", "warn"]) r.setProperty("--" + k, comps(T[k]));
  // the bundled font comes first unless the user's settings name a different font
  r.setProperty("--font", CFG.font && !/^\s*"?RetroTerm Mono/.test(CFG.font) ? CFG.font + ', "RetroTerm Mono", monospace' : '"RetroTerm Mono", monospace');
  r.setProperty("--size", CFG.fontSize + "px");
}

const header = (prompt) =>
  `<div class="row"><span>${esc(prompt)}<span class="cursor">_</span></span><span class="dim clock">${K.hhmm()}</span></div><div class="rule"></div>`;

// dot-matrix icon from a 16x16 grid ('#' bright, '+' dim)
function pixel(grid, cell, gap) {
  grid = grid || GRIDS.weather.none;
  let rects = "";
  grid.forEach((row, y) => [...row].forEach((ch, x) => {
    if (ch === "#" || ch === "+")
      rects += `<rect x="${x * cell}" y="${y * cell}" width="${cell - gap}" height="${cell - gap}" fill="${col(T.fg, ch === "#" ? 1 : 0.47)}"/>`;
  }));
  return `<svg width="${16 * cell}" height="${16 * cell}">${rects}</svg>`;
}

// keep the window exactly the size of the panel (it grows when a drive is plugged in)
let lastSize = "";
new ResizeObserver(() => {
  const size = panel.offsetWidth + "x" + panel.offsetHeight;
  if (size !== lastSize) { lastSize = size; invoke("fit", { width: panel.offsetWidth, height: panel.offsetHeight }); }
}).observe(panel);

// drag the panel anywhere that isn't clickable; positions are saved by the backend
panel.addEventListener("mousedown", (e) => {
  if (e.button === 0 && !e.target.closest(".click, .btn, input, .title")) win.startDragging();
});
setInterval(() => panel.querySelectorAll(".clock").forEach((c) => (c.textContent = K.hhmm())), 1000);

// ---------------------------------------------------------------- SYSMON.EXE
function sysmonWidget() {
  const W = 340;
  panel.style.width = W + "px";
  const hist = [];
  let data = null;
  const uptime = (s) => `${Math.floor(s / 86400)}d ${String(Math.floor((s % 86400) / 3600)).padStart(2, "0")}:${String(Math.floor((s % 3600) / 60)).padStart(2, "0")}`;

  panel.innerHTML = tidy(header("C:\\> SYSMON.EXE") + `
    <div id="cpu"></div>
    <div class="hist"><canvas></canvas></div>
    <div id="up" class="dim" style="margin-top:6px"></div>
    <div id="mem" style="margin-top:6px"></div>
    <div id="memd" class="dim"></div>
    <div class="rule"></div>
    <div class="dim">DIR /DRIVES</div>
    <div id="drives"></div>`);
  const canvas = $("canvas");
  $("#drives").addEventListener("click", (e) => { const d = e.target.closest(".drive"); if (d) open(d.dataset.mount); });

  function drawHist() {
    const box = $(".hist"), w = box.clientWidth - 2, h = 36, dpr = window.devicePixelRatio || 1;
    if (canvas.width !== w * dpr) { canvas.width = w * dpr; canvas.height = h * dpr; canvas.style.width = w + "px"; canvas.style.height = h + "px"; }
    const g = canvas.getContext("2d", { colorSpace: CS }) || canvas.getContext("2d");
    g.setTransform(dpr, 0, 0, dpr, 0, 0);
    g.clearRect(0, 0, w, h);
    g.fillStyle = col(T.fg, 0.67);
    const cols = hist.slice(-w);
    cols.forEach((v, i) => { const bh = Math.max(0, Math.min(100, v)) / 100 * h; g.fillRect(w - cols.length + i, h - bh, 1, bh); });
  }

  function render() {
    const cpu = data ? data.cpu : 0;
    const memPct = data && data.memTotal ? (data.memUsed / data.memTotal) * 100 : 0;
    $("#cpu").className = cls(cpu); $("#cpu").textContent = K.barLine("CPU", cpu);
    $("#up").textContent = "UPTIME   " + (data ? uptime(data.uptime) : "--");
    $("#mem").className = cls(memPct); $("#mem").textContent = K.barLine("MEM", memPct);
    $("#memd").textContent = "         " + (data ? `${K.scale(data.memUsed)} used of ${K.scale(data.memTotal)}` : "");
    const drives = data ? data.drives.slice(0, CFG.sysmon.maxDrives) : [];
    $("#drives").innerHTML = drives.map((d) => {
      const pct = d.total > 0 ? 100 - (d.free / d.total) * 100 : 0;
      return `<div class="drive click" data-mount="${esc(d.mount)}" title="Open ${esc(d.mount)}">` +
        `<div class="${cls(pct)}">${esc(K.barLine(d.name, pct))}</div>` +
        `<div class="dim">${esc("         " + K.scale(d.free) + " free of " + K.scale(d.total) + (d.tag ? "  . " + d.tag : ""))}</div></div>`;
    }).join("");
    drawHist();
  }

  async function tick() {
    try { data = await invoke("sysmon"); hist.push(data.cpu); if (hist.length > 400) hist.shift(); } catch (e) { /* keep last */ }
    render();
  }
  tick(); setInterval(tick, 2000);
  return { rerender: render };
}

// ---------------------------------------------------------------- WEATHER.EXE
function weatherWidget() {
  const W = 340;
  panel.style.width = W + "px";
  let w = null, timer = 0;

  function render() {
    const c = CFG.weather, days = w ? w.days.slice(0, 4) : [];
    panel.innerHTML = tidy(header("C:\\> WEATHER.EXE " + c.zip) + `
      <div class="wx-now">
        <div class="wx-icon click" id="nws" title="Open the National Weather Service forecast">${pixel(GRIDS.weather[w ? w.kind : "none"], 5, 1)}</div>
        <div style="margin-left:24px">
          <div class="wx-temp">${w ? w.temp : "--"}°F</div>
          <div style="margin-top:4px">${esc(w ? w.label : "NO CARRIER")}</div>
          <div class="dim" style="margin-top:2px">FEELS ${w ? w.feels : "--"}°F</div>
          <div class="dim">HUM ${w ? w.hum : "--"}%  WIND ${w ? w.wind : "--"} MPH</div>
        </div>
      </div>
      <div class="rule wide"></div>
      <div class="dim">FORECAST  (HI / LO °F)</div>
      <div class="wx-days">${[0, 1, 2, 3].map((i) => {
        const d = days[i];
        return `<div class="wx-day" title="${esc(d ? d.label : "NO DATA")}"><div>${d ? d.name : "---"}</div>${pixel(GRIDS.weather[d ? d.kind : "none"], 3, 1)}<div>${d ? `${d.hi} / ${d.lo}` : "-- / --"}</div></div>`;
      }).join("")}</div>
      <div class="dim" style="margin-top:8px">${esc(`${c.place} ${c.zip}  .  OBS ${w ? w.time : "--:--"}`)}</div>`);
    $("#nws").onclick = () => open(`https://forecast.weather.gov/MapClick.php?lat=${c.lat}&lon=${c.lon}`);
  }

  async function poll() {
    clearTimeout(timer);
    let next = CFG.weather.pollMinutes * 60000;
    try { const parsed = K.parseWeather(await invoke("weather")); if (parsed) w = parsed; else next = 60000; }
    catch (e) { next = 60000; } // offline: retry in a minute
    render();
    timer = setTimeout(poll, next);
  }
  render(); poll();
  return { rerender: render, refresh: poll };
}

// ---------------------------------------------------------------- NEWSFEED.EXE
function newsWidget() {
  const W = 480;
  panel.style.width = W + "px";
  let all = [], query = "", timer = 0, lastTicker = "";

  panel.innerHTML = tidy(header("C:\\> NEWSFEED.EXE /SEC /BREACH") + `
    <div class="search">
      <input id="q" type="text" spellcheck="false" autocomplete="off" placeholder="SEARCH> type to search recent events...">
      <div class="btn" id="clr" title="Clear search">CLR</div>
      <div class="btn" id="web" title="Search DuckDuckGo News">WEB</div>
    </div>
    <div class="ticker"><span></span></div>
    <div class="rule wide"></div>
    <div id="items"></div>
    <div class="rule wide"></div>
    <div id="foot" class="dim"></div>`);
  const q = $("#q");
  q.addEventListener("input", () => { query = q.value.trim().replace(/[\[\]#"]/g, ""); renderItems(); });
  q.addEventListener("keydown", (e) => {
    if (e.key === "Escape") { q.value = ""; query = ""; renderItems(); q.blur(); }
    if (e.key === "Enter" && query && !K.filterNews(all, query).length) open(K.webSearchUrl(query));
  });
  $("#clr").onclick = () => { q.value = ""; query = ""; renderItems(); };
  $("#web").onclick = () => open(K.webSearchUrl(query));
  $("#items").addEventListener("click", (e) => { const t = e.target.closest(".title"); if (t && t.dataset.link) open(t.dataset.link); });

  function renderTicker() {
    const tagged = all.filter((i) => i.onTopic);
    const text = tagged.length
      ? "  +++  " + tagged.slice(0, 12).map((i) => i.tag + ": " + i.title.toUpperCase()).join("  +++  ")
      : "  +++  NO CARRIER - WAITING FOR FEEDS  ";
    if (text === lastTicker) return; // don't restart the scroll on every redraw
    lastTicker = text;
    const span = $(".ticker span");
    span.textContent = text + text;
    span.style.animationDuration = Math.max(5, text.length / CFG.news.tickerCharsPerSecond) + "s";
  }

  function renderItems() {
    const items = K.filterNews(all, query);
    const shown = items.slice(0, CFG.news.items);
    $("#items").innerHTML = shown.length
      ? shown.map((it) => `<div class="item"><div class="meta ${it.severe ? "warn" : "dim"}">${esc(K.metaLine(it))}</div>` +
          `<div class="title" title="${esc(it.title)}" data-link="${esc(it.link)}">${esc(it.title)}</div></div>`).join("")
      : `<div class="empty">${query ? "No matches in recent feeds. Press Enter or click WEB to search the wider news." : "Waiting for feeds..."}</div>`;
    const n = Object.keys(K.outageHistory(outages, [])).length;
    const out = `<span class="${n >= K.OUTAGE_ALERT ? "warn" : ""}" title="Outage headlines in the last ${K.OUTAGE_DAYS} days">OUTAGES ${K.OUTAGE_DAYS}D: ${n}</span>`;
    $("#foot").innerHTML = query
      ? `${items.length} HITS FOR '${esc(query.toUpperCase().slice(0, 18))}' IN ${all.length} ITEMS  .  POLL ${CFG.news.pollMinutes}M`
      : `${items.length} ITEMS  .  ${CFG.news.feeds.length} FEEDS  .  ${out}  .  POLL ${CFG.news.pollMinutes}M`;
  }

  // 7-day outage history survives restarts (the feeds themselves only reach back a day or two)
  let outages = {};
  try { outages = JSON.parse(localStorage.getItem("rt.outages") || "{}") || {}; } catch (e) {}

  async function poll() {
    clearTimeout(timer);
    let next = CFG.news.pollMinutes * 60000;
    try {
      const parsed = K.parseFeeds(await invoke("feeds"));
      if (parsed.length) {
        all = parsed;
        outages = K.outageHistory(outages, all);
        try { localStorage.setItem("rt.outages", JSON.stringify(outages)); } catch (e) {}
      } else next = 60000;
    }
    catch (e) { next = 60000; }
    renderTicker(); renderItems();
    timer = setTimeout(poll, next);
  }
  renderTicker(); renderItems(); poll();
  setInterval(renderItems, 60000); // keep the "12m" ages current
  return { rerender: () => { lastTicker = ""; renderTicker(); renderItems(); }, refresh: poll };
}

// ---------------------------------------------------------------- start
applyTheme();
const widget = { sysmon: sysmonWidget, weather: weatherWidget, news: newsWidget }[WIDGET]();

listen("config", (e) => { CFG = e.payload; applyTheme(); widget.rerender(); });
// "refresh" carries a panel name (right-click > Refresh) or nothing (tray: every panel)
listen("refresh", (e) => { if ((!e.payload || e.payload === WIDGET) && widget.refresh) widget.refresh(); });
panel.addEventListener("auxclick", (e) => { if (e.button === 1 && widget.refresh) widget.refresh(); }); // middle-click: re-poll now
// right-click: this panel's own menu (color, refresh, close), like a Rainmeter skin.
// The search box keeps the normal copy/paste menu.
document.addEventListener("contextmenu", (e) => {
  if (e.target.closest("input")) return;
  e.preventDefault();
  invoke("panel_menu").catch(() => {});
});
