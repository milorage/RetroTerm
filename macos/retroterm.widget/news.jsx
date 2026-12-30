// RetroTerm NEWSFEED.EXE - security news ticker (hacks, breaches, ransomware, exploits).
// Click a headline to open it; click the search box to search; middle-click to re-poll.
import { run } from "uebersicht";
import { CONFIG } from "./lib/config.js";
import { T, rgba, parseFeeds, filterNews, metaLine, webSearchUrl, shellQuote, outageHistory, OUTAGE_DAYS, OUTAGE_ALERT, applyTheme } from "./lib/core.js";
import { S, Keyframes, Scanlines, Header, Rule, placement, panelMenu } from "./lib/ui.jsx";

applyTheme("news");

const W = 480;
const POLL = CONFIG.news.pollMinutes * 60000;
const UA = "Mozilla/5.0 (Macintosh) RetroTerm";
const cache = { all: [], next: 0, outages: {} };
// 7-day outage history survives restarts (the feeds themselves only reach back a day or two)
try { cache.outages = JSON.parse(localStorage.getItem("rt.outages") || "{}") || {}; } catch (e) {}

export const refreshFrequency = 1000;
export const className = placement("news");

const fetchFeed = (f) =>
  run(`curl -sL -m 20 -A ${shellQuote(UA)} ${shellQuote(f.url)}`)
    .then((raw) => ({ src: f.src, raw: raw || "" }))
    .catch(() => ({ src: f.src, raw: "" }));

export const command = async (dispatch) => {
  if (Date.now() >= cache.next) {
    cache.next = Date.now() + POLL;
    const feeds = await Promise.all(CONFIG.news.feeds.map(fetchFeed));
    const all = parseFeeds(feeds);
    if (all.length) {
      cache.all = all;
      cache.outages = outageHistory(cache.outages, all);
      try { localStorage.setItem("rt.outages", JSON.stringify(cache.outages)); } catch (e) {}
    } else cache.next = Date.now() + 60000;
  }
  dispatch({ type: "TICK", all: cache.all, outages: Object.keys(outageHistory(cache.outages, [])).length });
};

export const initialState = { all: [], query: "", outages: 0 };
export const updateState = (event, prev) => {
  if (event.type === "TICK") return { ...prev, all: event.all, outages: event.outages };
  if (event.type === "SEARCH") return { ...prev, query: event.query };
  return prev;
};

const askSearch = (dispatch, current) =>
  run(
    "osascript -e " +
      shellQuote(`text returned of (display dialog "SEARCH>" default answer "${current.replace(/["\\]/g, "")}" with title "RetroTerm News")`)
  )
    .then((q) => dispatch({ type: "SEARCH", query: (q || "").trim().replace(/[\[\]#"]/g, "") }))
    .catch(() => {});

const open = (url) => run("open " + shellQuote(url));
const refresh = (e) => { if (e.button === 1) cache.next = 0; };

const button = {
  ...S.click, width: 44, height: 22, boxSizing: "border-box", display: "flex", alignItems: "center", justifyContent: "center",
  background: rgba(T.dim, 0.35), border: `1px solid ${rgba(T.fg, 0.67)}`,
};

export const render = ({ all, query, outages }, dispatch) => {
  const tagged = all.filter((i) => i.onTopic);
  const items = filterNews(all, query);
  const shown = items.slice(0, CONFIG.news.items);

  const tickerText = tagged.length
    ? "  +++  " + tagged.slice(0, 12).map((i) => i.tag + ": " + i.title.toUpperCase()).join("  +++  ")
    : "  +++  NO CARRIER - WAITING FOR FEEDS  ";
  const tickerSecs = Math.max(5, tickerText.length / CONFIG.news.tickerCharsPerSecond);

  const poll = "  .  POLL " + CONFIG.news.pollMinutes + "M";
  const footer = query ? (
    `${items.length} HITS FOR '${query.toUpperCase().slice(0, 18)}' IN ${all.length} ITEMS` + poll
  ) : (
    // a <span>, not a <>fragment</>: Übersicht's JSX pragma has no React in scope, so React.Fragment throws
    <span>
      {`${items.length} ITEMS  .  ${CONFIG.news.feeds.length} FEEDS  .  `}
      <span style={outages >= OUTAGE_ALERT ? S.warn : null} title={`Outage headlines in the last ${OUTAGE_DAYS} days`}>
        {`OUTAGES ${OUTAGE_DAYS}D: ${outages}`}
      </span>
      {poll}
    </span>
  );

  return (
    <div style={S.panel(W)} onContextMenu={panelMenu("news")} onMouseUp={refresh}>
      <Keyframes />
      <style>{`.rt-title:hover { text-decoration: underline; }`}</style>
      <Header drag="news" prompt="C:\> NEWSFEED.EXE /SEC /BREACH" />
      <Rule />

      {/* search bar */}
      <div style={{ display: "flex", gap: 6, marginTop: 6 }}>
        <div
          style={{ ...S.click, flex: 1, height: 22, boxSizing: "border-box", border: `1px solid ${rgba(T.fg, 0.67)}`,
            background: rgba(T.bg), padding: "0 6px", display: "flex", alignItems: "center", overflow: "hidden" }}
          onClick={() => askSearch(dispatch, query)}
          title="Click to search recent headlines"
        >
          <span>SEARCH&gt; </span>
          <span style={query ? null : S.dim}>{query || "type to search recent events..."}</span>
        </div>
        <div style={button} title="Clear search" onClick={() => dispatch({ type: "SEARCH", query: "" })}>CLR</div>
        <div style={button} title="Search DuckDuckGo News" onClick={() => open(webSearchUrl(query))}>WEB</div>
      </div>

      {/* reverse-video ticker */}
      <div style={{ marginTop: 8, height: 22, overflow: "hidden", background: rgba(T.fg, 0.9),
        boxShadow: `0 0 4px ${rgba(T.fg, 0.2)}`, color: rgba(T.bg), fontWeight: 700, textShadow: "none",
        display: "flex", alignItems: "center" }}>
        <div key={tickerText} style={{ display: "inline-block", paddingLeft: 4, animation: `rt-ticker ${tickerSecs}s linear infinite` }}>
          {tickerText + tickerText}
        </div>
      </div>
      <Rule gap={8} />

      {/* headlines */}
      {shown.length === 0 && (
        <div style={{ marginTop: 8, whiteSpace: "normal" }}>
          {query ? "No matches in recent feeds. Click WEB to search the wider news." : "Waiting for feeds..."}
        </div>
      )}
      {shown.map((it) => (
        <div key={it.link + it.title} style={{ marginTop: 8 }}>
          <div style={{ ...(it.severe ? S.warn : S.dim), fontSize: Math.round(CONFIG.fontSize * 0.82) }}>{metaLine(it)}</div>
          <div
            className="rt-title"
            title={it.title}
            onClick={() => it.link && open(it.link)}
            style={{ ...S.click, whiteSpace: "normal", display: "-webkit-box", WebkitLineClamp: 2,
              WebkitBoxOrient: "vertical", overflow: "hidden", marginTop: 1 }}
          >
            {it.title}
          </div>
        </div>
      ))}

      <Rule gap={8} />
      <div style={S.dim}>{footer}</div>
      <Scanlines />
    </div>
  );
};
