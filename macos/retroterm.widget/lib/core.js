// RetroTerm shared logic for the macOS widgets (no JSX in this file).
// Mirrors the Windows Lua scripts (bars.lua, weather.lua, news.lua).
import { CONFIG } from "./config.js";

export const THEMES = {
  green: { fg: [51, 255, 102], dim: [25, 120, 50], bg: [4, 14, 6], warn: [255, 90, 60] },
  amber: { fg: [255, 176, 0], dim: [140, 90, 0], bg: [16, 9, 0], warn: [255, 70, 50] },
  white: { fg: [232, 238, 255], dim: [118, 126, 145], bg: [8, 9, 13], warn: [255, 95, 70] },
  cyberpunk: { fg: [0, 240, 255], dim: [230, 0, 160], bg: [12, 3, 22], warn: [255, 225, 0] },
};
// The colors in use. Each widget is bundled separately, so every panel has its own T.
export const T = { ...(THEMES[CONFIG.theme] || THEMES.green) };

// A panel's own theme, picked in its right-click menu; "" = follow CONFIG.theme
const THEME_KEY = "rt.theme.";
export const panelTheme = (name) => {
  try {
    const key = localStorage.getItem(THEME_KEY + name);
    if (THEMES[key]) return key;
  } catch (e) {}
  return "";
};
export const setPanelTheme = (name, key) => {
  try {
    if (key) localStorage.setItem(THEME_KEY + name, key);
    else localStorage.removeItem(THEME_KEY + name);
  } catch (e) {}
};
// Called by each widget as it loads, before anything reads T
export const applyTheme = (name) => { Object.assign(T, THEMES[panelTheme(name)] || {}); };
export const rgba = (c, a = 1) => `rgba(${c[0]},${c[1]},${c[2]},${a})`;

// ---------- text helpers ----------
export const pad = (s, n) => {
  s = String(s == null ? "" : s);
  return s.length > n ? s.slice(0, n) : s + " ".repeat(n - s.length);
};
export const lpad = (s, n) => {
  s = String(s == null ? "" : s);
  return " ".repeat(Math.max(0, n - s.length)) + s;
};

// "CPU      [||||||............]  33%"
export const barLine = (label, pct, width = 18) => {
  pct = Math.max(0, Math.min(100, Number(pct) || 0));
  const n = Math.floor((pct / 100) * width + 0.5);
  return pad(label, 9) + "[" + "|".repeat(n) + ".".repeat(width - n) + "]" + lpad(Math.floor(pct + 0.5), 4) + "%";
};

// 1024-based, like Rainmeter AutoScale=1: "1.6 TB"
export const scale = (bytes) => {
  const units = ["B", "KB", "MB", "GB", "TB", "PB"];
  let i = 0;
  bytes = Number(bytes) || 0;
  while (bytes >= 1024 && i < units.length - 1) { bytes /= 1024; i++; }
  return bytes.toFixed(1) + " " + units[i];
};

export const shellQuote = (s) => "'" + String(s).replace(/'/g, "'\\''") + "'";

// ---------- weather ----------
export const weatherKind = (code, isDay) => {
  code = Number(code);
  if (code === 0 || code === 1) return [isDay ? "sun" : "moon", code === 0 ? "CLEAR" : "MOSTLY CLEAR"];
  if (code === 2) return [isDay ? "partly" : "partlynight", "PARTLY CLOUDY"];
  if (code === 3) return ["cloud", "OVERCAST"];
  if (code === 45 || code === 48) return ["fog", "FOG"];
  if (code >= 51 && code <= 57) return ["drizzle", "DRIZZLE"];
  if (code === 66 || code === 67) return ["rain", "FREEZING RAIN"];
  if (code >= 61 && code <= 65) return ["rain", "RAIN"];
  if (code >= 80 && code <= 82) return ["rain", "SHOWERS"];
  if ((code >= 71 && code <= 77) || code === 85 || code === 86) return ["snow", "SNOW"];
  if (code >= 95) return ["storm", "T-STORMS"];
  return ["none", "UNKNOWN"];
};

export const weatherUrl = () => {
  const w = CONFIG.weather;
  return (
    "https://api.open-meteo.com/v1/forecast?latitude=" + w.lat + "&longitude=" + w.lon +
    "&current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day" +
    "&daily=weather_code,temperature_2m_max,temperature_2m_min" +
    "&temperature_unit=fahrenheit&wind_speed_unit=mph&timezone=auto&forecast_days=4"
  );
};

export const parseWeather = (raw) => {
  const j = JSON.parse(raw);
  const c = j.current, d = j.daily;
  if (!c || !d) return null;
  const [kind, label] = weatherKind(c.weather_code, c.is_day === 1);
  const days = d.time.map((date, i) => {
    const [dk, dl] = weatherKind(d.weather_code[i], true);
    const name = i === 0 ? "TODAY" : new Date(date + "T12:00:00").toLocaleDateString("en-US", { weekday: "short" }).toUpperCase();
    return { name, kind: dk, label: dl, hi: Math.round(d.temperature_2m_max[i]), lo: Math.round(d.temperature_2m_min[i]) };
  });
  return {
    temp: Math.round(c.temperature_2m), feels: Math.round(c.apparent_temperature),
    hum: Math.round(c.relative_humidity_2m), wind: Math.round(c.wind_speed_10m),
    kind, label, time: (c.time || "").split("T")[1] || "--:--", days,
  };
};

// ---------- to-do ----------
// "- [ ] call Bob" / "- [x] done" / "- [ ] ! urgent"; n is the line number, line the exact text (for todo.sh)
export const parseTodo = (raw) =>
  raw.split("\n").flatMap((line, i) => {
    const m = line.match(/^[ \t]*[-*] \[([ xX])\] (.*)$/);
    if (!m || !m[2].trim()) return [];
    const text = m[2].trim(), urgent = /^!\s*\S/.test(text);
    return [{ n: i + 1, line, done: m[1] !== " ", urgent, text: urgent ? text.replace(/^!\s*/, "") : text }];
  });

// ---------- news ----------
// Outage wording. Deliberately no bare "down" (takedown, shutdown) or "disrupt" (police "disrupt botnet").
const OUTAGE_RE = /outage|downtime|\b(went|goes|go|is) down\b|knock.*offline|(taken|went|goes) offline|service disruption|disrupt(s|ed) service/;

// first matching rule wins: [tag, severe, patterns...]
// OUTAGE sits after the attribution tags (a ransomware outage stays RANSOM) but ahead of PHISH/VULN/HACK,
// so "bug caused outage" or "rules out cyberattack in outage" reads as an outage.
const TAGS = [
  ["RANSOM", true, /ransom/],
  ["0-DAY", true, /zero-day|0-day|zeroday/],
  ["BREACH", true, /breach|leak|exposed|stolen|data theft|records|customer data|personal data|extort/],
  ["BUSTED", false, /arrest|charged|sentenced|extradit|indict|pleads guilty|seiz|takedown|dismantl/],
  ["APT", false, /apt\d|state-sponsored|nation-state|espionage|chinese hack|russian hack|north korea|iranian hack|lazarus|typhoon/],
  ["OUTAGE", false, OUTAGE_RE],
  ["PHISH", false, /phish|scam|fraud|social engineering|smish|vish/],
  ["MALWR", false, /malware|trojan|botnet|spyware|backdoor|stealer|rootkit|worm|loader|rat |wiper|malicious/],
  ["VULN", false, /vulnerab|flaw|cve-|exploit|patch| bug|remote code|known exploited/],
  ["HACK", false, /hack|attack|compromis|intrusion|cyberattack|cyber attack|cybercrim|cyber-attack|ddos|threat actor|credential|account takeover|supply chain|cisa/],
];
const classify = (title) => {
  const low = title.toLowerCase() + " ";
  for (const [tag, severe, re] of TAGS) if (re.test(low)) return [tag, severe];
  return [null, false];
};

// Outage counter: headlines that mention an outage, whatever their tag (a ransomware outage counts too).
// Feeds only hold the last day or two, so the 7-day window is kept in a small history {key: time}.
export const OUTAGE_DAYS = 7, OUTAGE_ALERT = 3;
export const outageHistory = (prev, all, now = Date.now()) => {
  const cut = now - OUTAGE_DAYS * 86400000, out = {};
  for (const [k, t] of Object.entries(prev || {})) if (t >= cut) out[k] = t;
  for (const i of all) if (i.outage && i.t >= cut) out[i.key] = i.t;
  return out;
};

const ENT = { amp: "&", lt: "<", gt: ">", quot: '"', apos: "'", nbsp: " ", rsquo: "'", lsquo: "'", ldquo: '"', rdquo: '"', ndash: "-", mdash: "-", hellip: "..." };
const NUMENT = { 8216: "'", 8217: "'", 8220: '"', 8221: '"', 8211: "-", 8212: "-", 8230: "...", 160: " " };
const numEnt = (n) => (n in NUMENT ? NUMENT[n] : n >= 32 ? String.fromCodePoint(n) : "");
const clean = (s) =>
  String(s || "")
    .replace(/<!\[CDATA\[([\s\S]*?)\]\]>/g, "$1")
    .replace(/<[^>]+>/g, "")
    .replace(/&#[xX]([0-9a-fA-F]+);/g, (_, h) => numEnt(parseInt(h, 16)))
    .replace(/&#(\d+);/g, (_, d) => numEnt(parseInt(d, 10)))
    .replace(/&([a-zA-Z]+);/g, (_, e) => (e in ENT ? ENT[e] : ""))
    .replace(/[‘’]/g, "'").replace(/[“”]/g, '"').replace(/[–—]/g, "-").replace(/…/g, "...")
    .replace(/\s+/g, " ").trim();

export const parseFeeds = (feeds) => {
  // feeds: [{src, raw}]
  const all = [], seen = new Set();
  for (const f of feeds) {
    const items = f.raw.match(/<item[\s>][\s\S]*?<\/item>/g) || [];
    for (const block of items) {
      const title = clean((block.match(/<title[^>]*>([\s\S]*?)<\/title>/) || [])[1]);
      const link = clean((block.match(/<link[^>]*>([\s\S]*?)<\/link>/) || [])[1]);
      const date = Date.parse(clean((block.match(/<pubDate>([\s\S]*?)<\/pubDate>/) || [])[1])) || 0;
      const key = title.toLowerCase().replace(/\W/g, "").slice(0, 60);
      if (!title || seen.has(key)) continue;
      seen.add(key);
      const [tag, severe] = classify(title);
      all.push({ title, link, t: date, src: f.src, tag: tag || "INFO", severe, onTopic: !!tag, key, outage: OUTAGE_RE.test(title.toLowerCase()) });
    }
  }
  all.sort((a, b) => b.t - a.t);
  return all;
};

export const filterNews = (all, query) => {
  if (!query) return all.filter((i) => i.onTopic);
  const words = query.toLowerCase().split(/\s+/).filter(Boolean);
  return all.filter((i) => {
    const hay = (i.title + " " + i.tag + " " + i.src).toLowerCase();
    return words.every((w) => hay.includes(w));
  });
};

export const age = (t) => {
  if (!t) return "--";
  const s = Math.max(0, (Date.now() - t) / 1000);
  if (s < 3600) return Math.floor(s / 60) + "m";
  if (s < 86400) return Math.floor(s / 3600) + "h";
  return Math.floor(s / 86400) + "d";
};

export const metaLine = (it) => pad(it.tag, 7) + lpad(age(it.t), 4) + "  " + it.src;

export const webSearchUrl = (query) =>
  "https://duckduckgo.com/?q=" + encodeURIComponent((query || "data breach") + " hack OR breach OR cyberattack") + "&iar=news&ia=news";

export const hhmm = () => {
  const d = new Date();
  return String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0");
};
