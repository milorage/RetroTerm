// RetroTerm shared UI pieces for the macOS widgets.
import { run } from "uebersicht";
import { CONFIG } from "./config.js";
import { T, THEMES, rgba, hhmm, panelTheme, setPanelTheme, shellQuote } from "./core.js";
import { openMenu } from "./menu.js";

const glow = (c, r = 3, a = 0.47) => `0 0 ${r}px ${rgba(c, a)}`;

export const S = {
  panel: (width) => ({
    position: "relative",
    width,
    boxSizing: "border-box",
    padding: "10px 16px 12px",
    background: rgba(T.bg, 0.92),
    border: `2px solid ${rgba(T.fg, 0.67)}`,
    borderRadius: 4,
    color: rgba(T.fg),
    fontFamily: CONFIG.font,
    fontSize: CONFIG.fontSize,
    lineHeight: 1.2,
    whiteSpace: "pre",
    textShadow: glow(T.fg),
    overflow: "hidden",
  }),
  // getters: the panel's theme is applied after this file loads
  get dim() { return { color: rgba(T.dim), textShadow: glow(T.dim, 2, 0.35) }; },
  get warn() { return { color: rgba(T.warn), textShadow: glow(T.warn, 3, 0.4) }; },
  row: { display: "flex", justifyContent: "space-between", alignItems: "baseline" },
  click: { cursor: "pointer" },
};

// keyframes for the blinking cursor / ticker, injected once per widget
export const Keyframes = () => (
  <style>{`
    @keyframes rt-blink { 0%, 49% { opacity: 1 } 50%, 100% { opacity: 0 } }
    @keyframes rt-ticker { from { transform: translateX(0) } to { transform: translateX(-50%) } }
  `}</style>
);

export const Scanlines = () => (
  <div
    style={{
      position: "absolute", top: 0, left: 0, right: 0, bottom: 0, pointerEvents: "none",
      background: "repeating-linear-gradient(to bottom, transparent 0px, transparent 2px, rgba(0,0,0,0.27) 2px, rgba(0,0,0,0.27) 3px)",
    }}
  />
);

// ---------- moveable panels ----------
// A dragged panel's {top, right} is kept in localStorage, so it stays put across reloads and restarts.
const POS_KEY = "rt.pos.";
// Panels newer than the user's config.js (install.sh keeps the old one) start here.
const defaultPos = (name) => CONFIG.position[name] || { claude: { top: 40, right: 880 }, todo: { top: 450, right: 880 } }[name];
const savedPos = (name) => {
  try {
    const p = JSON.parse(localStorage.getItem(POS_KEY + name) || "null");
    if (p && Number.isFinite(p.top) && Number.isFinite(p.right)) return p;
  } catch (e) {}
  return defaultPos(name);
};

// For a widget's className: its saved position, else the one in config.js
export const placement = (name) => {
  const p = savedPos(name);
  return `top: ${p.top}px; right: ${p.right}px;`;
};

// Übersicht puts each widget in an absolutely positioned div.widget; that is what we move.
const widgetEl = (node) => {
  while (node && !(node.classList && node.classList.contains("widget"))) node = node.parentElement;
  return node;
};
const clamp = (v, lo, hi) => Math.max(lo, Math.min(hi, v));
const SNAP = 5;

const startDrag = (name) => (e) => {
  if (e.button !== 0 || e.ctrlKey) return; // control-click is a right-click
  const el = widgetEl(e.currentTarget);
  if (!el) return;
  e.preventDefault();
  const r = el.getBoundingClientRect(), x0 = e.clientX, y0 = e.clientY;
  const W = window.innerWidth, H = window.innerHeight;
  let pos = null;
  const move = (ev) => {
    // keep at least 60px of the panel (and its title bar) on screen
    const top = clamp(Math.round((r.top + ev.clientY - y0) / SNAP) * SNAP, 0, H - 30);
    const right = clamp(Math.round((W - r.right - (ev.clientX - x0)) / SNAP) * SNAP, 60 - r.width, W - 60);
    el.style.top = top + "px";
    el.style.right = right + "px";
    pos = { top, right };
  };
  const up = () => {
    window.removeEventListener("mousemove", move);
    window.removeEventListener("mouseup", up);
    document.body.style.cursor = "";
    if (pos) try { localStorage.setItem(POS_KEY + name, JSON.stringify(pos)); } catch (err) {}
  };
  document.body.style.cursor = "grabbing";
  window.addEventListener("mousemove", move);
  window.addEventListener("mouseup", up);
};

const resetPos = (name, el) => {
  try { localStorage.removeItem(POS_KEY + name); } catch (err) {}
  const p = defaultPos(name);
  if (el && p) { el.style.top = p.top + "px"; el.style.right = p.right + "px"; }
};

// ---------- right-click menu ----------
const CFG = "retroterm.widget/lib/config.js"; // run() starts in the widgets folder

const setAllThemes = (key) => {
  Object.keys(CONFIG.position).concat("claude").forEach((name) => setPanelTheme(name, ""));
  if (key === CONFIG.theme) window.location.reload();
  else run(`sed -i '' 's/^\\( *theme: \\)"[a-z]*"/\\1"${key}"/' ${CFG}`); // Übersicht then rebuilds every panel
};

const hide = (id) =>
  run("osascript -e " + shellQuote(`tell application id "tracesOf.Uebersicht" to set hidden of widget id "${id}" to true`));

// onContextMenu handler for a panel
export const panelMenu = (name) => (e) => {
  e.preventDefault();
  const el = widgetEl(e.currentTarget), own = panelTheme(name);
  const pick = (key) => () => { setPanelTheme(name, key); window.location.reload(); };
  const themes = Object.keys(THEMES);
  openMenu(e.clientX, e.clientY, [
    { head: "THEME /THIS PANEL" },
    { label: "SAME AS ALL", on: !own, action: pick("") },
    ...themes.map((k) => ({ label: k.toUpperCase(), on: own === k, action: pick(k) })),
    { rule: true },
    { head: "THEME /ALL PANELS" },
    ...themes.map((k) => ({ label: k.toUpperCase(), on: CONFIG.theme === k, action: () => setAllThemes(k) })),
    { rule: true },
    { label: "RESET POSITION", action: () => resetPos(name, el) },
    { label: "HIDE PANEL", action: () => hide(el.id) }, // back again from Übersicht's menu bar icon
    { label: "REFRESH ALL", action: () => window.location.reload() },
  ]);
};

// Title bar; with `drag` set to the panel's name (a key of CONFIG.position) it is also the drag handle.
export const Header = ({ prompt, drag }) => (
  <div
    style={drag ? { ...S.row, cursor: "grab", userSelect: "none" } : S.row}
    onMouseDown={drag ? startDrag(drag) : undefined}
    onDoubleClick={drag ? (e) => resetPos(drag, widgetEl(e.currentTarget)) : undefined}
    title={drag ? "Drag to move. Double-click to put back. Right-click for the menu." : undefined}
  >
    <span>
      {prompt}
      <span style={{ animation: "rt-blink 2s step-end infinite" }}>_</span>
    </span>
    <span style={S.dim}>{hhmm()}</span>
  </div>
);

export const Rule = ({ gap = 6 }) => (
  <div style={{ margin: `${gap}px 0 4px`, borderTop: `1px dashed ${rgba(T.dim)}`, height: 0 }} />
);

// Dot-matrix icon from a 16x16 grid ('#' bright, '+' dim)
export const Pixel = ({ grid, cell = 5, gap = 1, glowPx = 0 }) => {
  const rects = [];
  grid.forEach((row, y) =>
    row.split("").forEach((ch, x) => {
      if (ch === "#" || ch === "+")
        rects.push(
          <rect key={x + "-" + y} x={x * cell} y={y * cell} width={cell - gap} height={cell - gap}
            fill={ch === "#" ? rgba(T.fg) : rgba(T.fg, 0.47)} />
        );
    })
  );
  return (
    <svg width={16 * cell} height={16 * cell} style={{ display: "block", overflow: "visible",
      filter: glowPx ? `drop-shadow(0 0 ${glowPx}px ${rgba(T.fg, 0.6)})` : "none" }}>
      {rects}
    </svg>
  );
};

// CPU histogram: one 1px column per sample, newest on the right
export const Histogram = ({ samples, width, height = 36 }) => {
  const cols = samples.slice(-width);
  const offset = width - cols.length;
  const d = cols.map((v, i) => {
    const h = Math.max(0, Math.min(100, v)) / 100 * height;
    return `M${offset + i + 0.5} ${height}V${height - h}`;
  }).join("");
  return (
    <div style={{ margin: "5px 0 0", border: `1px solid ${rgba(T.dim, 0.63)}`, background: rgba(T.dim, 0.12), height: height + 2 }}>
      <svg width={width} height={height} style={{ display: "block", margin: 1 }}>
        <path d={d} stroke={rgba(T.fg, 0.67)} strokeWidth="1" />
      </svg>
    </div>
  );
};
