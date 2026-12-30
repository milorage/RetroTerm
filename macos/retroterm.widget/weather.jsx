// RetroTerm WEATHER.EXE - Open-Meteo (no API key), dot-matrix icons.
// Click the icon for the NWS forecast; middle-click to refresh.
import { run } from "uebersicht";
import { CONFIG } from "./lib/config.js";
import { T, rgba, weatherUrl, parseWeather, shellQuote, applyTheme } from "./lib/core.js";
import { GRIDS } from "./lib/grids.js";
import { S, Keyframes, Scanlines, Header, Rule, Pixel, placement, panelMenu } from "./lib/ui.jsx";

applyTheme("weather");

const W = 340;
const POLL = CONFIG.weather.pollMinutes * 60000;
const cache = { data: null, next: 0 };

export const refreshFrequency = 1000;
export const className = placement("weather");

export const command = async (dispatch) => {
  if (Date.now() >= cache.next) {
    cache.next = Date.now() + POLL;
    try {
      const data = parseWeather(await run("curl -s -m 20 " + shellQuote(weatherUrl())));
      if (data) cache.data = data;
      else cache.next = Date.now() + 60000;
    } catch (e) {
      cache.next = Date.now() + 60000; // retry in a minute
    }
  }
  dispatch({ type: "TICK", data: cache.data });
};

export const initialState = { data: null };
export const updateState = (event, prev) => (event.type === "TICK" ? { data: event.data } : prev);

const nws = () => run("open " + shellQuote(`https://forecast.weather.gov/MapClick.php?lat=${CONFIG.weather.lat}&lon=${CONFIG.weather.lon}`));
const refresh = (e) => { if (e.button === 1) cache.next = 0; };

export const render = ({ data }) => {
  const w = data;
  const days = w ? w.days.slice(0, 4) : [];
  return (
    <div style={S.panel(W)} onContextMenu={panelMenu("weather")} onMouseUp={refresh}>
      <Keyframes />
      <Header drag="weather" prompt={"C:\\> WEATHER.EXE " + CONFIG.weather.zip} />
      <Rule />
      <div style={{ display: "flex", alignItems: "flex-start", marginTop: 8 }}>
        <div style={{ ...S.click, marginLeft: 4 }} onClick={nws} title="Open NWS forecast">
          <Pixel grid={GRIDS.weather[w ? w.kind : "none"]} cell={5} gap={1} glowPx={3} />
        </div>
        <div style={{ marginLeft: 24 }}>
          <div style={{ fontSize: 40, lineHeight: 1, textShadow: `0 0 6px ${rgba(T.fg, 0.6)}` }}>
            {(w ? w.temp : "--") + "°F"}
          </div>
          <div style={{ marginTop: 4 }}>{w ? w.label : "NO CARRIER"}</div>
          <div style={{ ...S.dim, marginTop: 2 }}>{"FEELS " + (w ? w.feels : "--") + "°F"}</div>
          <div style={S.dim}>{"HUM " + (w ? w.hum : "--") + "%  WIND " + (w ? w.wind : "--") + " MPH"}</div>
        </div>
      </div>
      <Rule gap={8} />
      <div style={S.dim}>FORECAST  (HI / LO °F)</div>
      <div style={{ display: "flex", marginTop: 6 }}>
        {[0, 1, 2, 3].map((i) => {
          const d = days[i];
          return (
            <div key={i} title={d ? d.label : "NO DATA"} style={{ width: 77, display: "flex", flexDirection: "column", alignItems: "center" }}>
              <div>{d ? d.name : "---"}</div>
              <div style={{ margin: "4px 0" }}>
                <Pixel grid={GRIDS.weather[d ? d.kind : "none"]} cell={3} gap={1} />
              </div>
              <div>{d ? `${d.hi} / ${d.lo}` : "-- / --"}</div>
            </div>
          );
        })}
      </div>
      <div style={{ ...S.dim, marginTop: 8 }}>
        {`${CONFIG.weather.place} ${CONFIG.weather.zip}  .  OBS ${w ? w.time : "--:--"}`}
      </div>
      <Scanlines />
    </div>
  );
};
