// RetroTerm shared UI pieces for the macOS widgets.
import { CONFIG } from "./config.js";
import { T, rgba, hhmm } from "./core.js";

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
  dim: { color: rgba(T.dim), textShadow: glow(T.dim, 2, 0.35) },
  warn: { color: rgba(T.warn), textShadow: glow(T.warn, 3, 0.4) },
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

export const Header = ({ prompt }) => (
  <div style={S.row}>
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
