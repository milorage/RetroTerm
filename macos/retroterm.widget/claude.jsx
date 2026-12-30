// RetroTerm CLAUDE.EXE - Claude plan limits (whole account) and today's Claude Code tokens
// (every login and Mac that ran macos/claude-usage-setup.sh)
import { CONFIG } from "./lib/config.js";
import { barLine, pad, lpad, applyTheme } from "./lib/core.js";
import { S, Keyframes, Scanlines, Header, Rule, placement, panelMenu } from "./lib/ui.jsx";

applyTheme("claude");

const W = 340;

export const refreshFrequency = 30000;
export const command = "bash retroterm.widget/lib/claude.sh";
export const className = placement("claude");

export const initialState = { data: null };

export const updateState = (event, prev) => {
  if (event.error || !event.output) return prev;
  try { return { data: JSON.parse(event.output) }; } catch (e) { return prev; }
};

// 12345 -> "12.3K"
const count = (n) => {
  n = Number(n) || 0;
  if (n < 1000) return String(n);
  if (n < 999950) return (n / 1000).toFixed(1) + "K";
  if (n < 999950000) return (n / 1e6).toFixed(1) + "M";
  return (n / 1e9).toFixed(1) + "B";
};

const span = (secs) => {
  const m = Math.max(0, Math.floor(secs / 60)), h = Math.floor(m / 60), d = Math.floor(h / 24);
  if (d) return `${d}d ${h % 24}h`;
  return h ? `${h}h ${String(m % 60).padStart(2, "0")}m` : `${m}m`;
};

const Limit = ({ label, win }) => {
  const now = Date.now() / 1000;
  const over = win && win.resets_at <= now;
  const pct = win && !over ? win.used_percentage : 0;
  const note = !win ? "no data" : over ? "window has reset" : "resets in " + span(win.resets_at - now);
  const warnAt = (CONFIG.claude && CONFIG.claude.warnAt) || 80;
  return (
    <div style={{ marginTop: 4 }}>
      <div style={pct >= warnAt ? S.warn : null}>{barLine(label, pct)}</div>
      <div style={S.dim}>{"         " + note}</div>
    </div>
  );
};

export const render = ({ data }) => {
  const limits = data && data.limits;
  const logins = (data && data.logins) || [];
  const row = (label, key) => (
    <div>{label + lpad(data ? count(logins.reduce((sum, l) => sum + l.today[key], 0)) : "--", 34 - label.length)}</div>
  );
  return (
    <div style={S.panel(W)} onContextMenu={panelMenu("claude")}>
      <Keyframes />
      <Header drag="claude" prompt="C:\> CLAUDE.EXE" />
      <Rule />
      <div style={S.dim}>PLAN LIMITS</div>
      <Limit label="5 HOUR" win={limits && limits.five_hour} />
      <Limit label="WEEK" win={limits && limits.seven_day} />
      <Rule />
      <div style={S.dim}>{logins.length > 1 ? "TODAY /ALL LOGINS" : "TODAY /THIS LOGIN"}</div>
      {row("REPLIES", "replies")}
      {row("TOKENS OUT", "output")}
      {row("TOKENS IN", "input")}
      {row("CACHE READ", "cached")}
      {logins.length > 1 && <div style={{ ...S.dim, marginTop: 4 }}>TOKENS OUT BY LOGIN</div>}
      {logins.length > 1 && logins.map((l) => (
        <div key={l.id} style={S.dim}>{pad(l.id, 25) + lpad(count(l.today.output), 9)}</div>
      ))}
      <Rule />
      <div style={S.dim}>
        {limits ? "LIMITS AS OF " + span(Date.now() / 1000 - limits.asof) + " AGO" : "WAITING FOR CLAUDE CODE"}
      </div>
      <Scanlines />
    </div>
  );
};
