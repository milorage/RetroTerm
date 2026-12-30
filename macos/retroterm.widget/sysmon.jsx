// RetroTerm SYSMON.EXE - CPU / memory / drives (drives appear and vanish as they are plugged in)
import { run } from "uebersicht";
import { CONFIG } from "./lib/config.js";
import { T, rgba, barLine, scale, shellQuote, applyTheme } from "./lib/core.js";
import { S, Keyframes, Scanlines, Header, Rule, Histogram, placement, panelMenu } from "./lib/ui.jsx";

applyTheme("sysmon");

const W = 340;

export const refreshFrequency = 2000;
export const command = "bash retroterm.widget/lib/sysmon.sh";
export const className = placement("sysmon");

export const initialState = { data: null, cpuHist: [] };

export const updateState = (event, prev) => {
  if (event.error || !event.output) return prev;
  let data;
  try { data = JSON.parse(event.output); } catch (e) { return prev; }
  return { data, cpuHist: prev.cpuHist.concat([data.cpu]).slice(-400) };
};

const uptimeText = (secs) => {
  secs = Number(secs) || 0;
  const d = Math.floor(secs / 86400), h = Math.floor((secs % 86400) / 3600), m = Math.floor((secs % 3600) / 60);
  return `${d}d ${String(h).padStart(2, "0")}:${String(m).padStart(2, "0")}`;
};

export const render = ({ data, cpuHist }) => {
  const warnAt = CONFIG.sysmon.warnAt;
  const color = (pct) => (pct >= warnAt ? S.warn : null);
  const cpu = data ? data.cpu : 0;
  const memPct = data && data.memTotal ? (data.memUsed / data.memTotal) * 100 : 0;
  const drives = data ? data.drives.slice(0, CONFIG.sysmon.maxDrives) : [];

  return (
    <div style={S.panel(W)} onContextMenu={panelMenu("sysmon")}>
      <Keyframes />
      <Header drag="sysmon" prompt="C:\> SYSMON.EXE" />
      <Rule />
      <div style={color(cpu)}>{barLine("CPU", cpu)}</div>
      <Histogram samples={cpuHist} width={W - 34} />
      <div style={{ ...S.dim, marginTop: 6 }}>{"UPTIME   " + (data ? uptimeText(data.uptime) : "--")}</div>
      <div style={{ ...color(memPct), marginTop: 6 }}>{barLine("MEM", memPct)}</div>
      <div style={S.dim}>{"         " + (data ? `${scale(data.memUsed)} used of ${scale(data.memTotal)}` : "")}</div>
      <Rule />
      <div style={S.dim}>DIR /DRIVES</div>
      {drives.map((d) => {
        const pct = d.total > 0 ? 100 - (d.free / d.total) * 100 : 0;
        const label = CONFIG.sysmon.labels[d.mount] || d.name;
        return (
          <div key={d.mount} style={{ ...S.click, marginTop: 4 }} onClick={() => run("open " + shellQuote(d.mount))}>
            <div style={color(pct)}>{barLine(label, pct)}</div>
            <div style={S.dim}>
              {"         " + scale(d.free) + " free of " + scale(d.total) + (d.tag ? "  . " + d.tag : "")}
            </div>
          </div>
        );
      })}
      <Scanlines />
    </div>
  );
};
