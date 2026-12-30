// RetroTerm TODO.EXE - a to-do list kept in a plain text file (CONFIG.todo.file).
// Click an item to tick it off; ADD asks for a new one, CLR removes ticked ones, EDIT opens the file.
import { run } from "uebersicht";
import { CONFIG } from "./lib/config.js";
import { T, rgba, parseTodo, shellQuote } from "./lib/core.js";
import { S, Keyframes, Scanlines, Header, Rule, placement } from "./lib/ui.jsx";

const W = 340;
// defaults, for a config.js from before this widget (install.sh keeps the old one)
const { file, items: maxItems } = { file: "~/.config/retroterm/todo.txt", items: 12, ...CONFIG.todo };
const script = (...args) => ["bash retroterm.widget/lib/todo.sh", ...[file, ...args].map(shellQuote)].join(" ");

export const refreshFrequency = 5000;
export const command = script("list");
export const className = placement("todo");

export const initialState = { items: null };

export const updateState = (event, prev) =>
  event.error || typeof event.output !== "string" ? prev : { items: parseTodo(event.output) };

const button = {
  ...S.click, flex: 1, height: 22, boxSizing: "border-box", display: "flex", alignItems: "center", justifyContent: "center",
  background: rgba(T.dim, 0.35), border: `1px solid ${rgba(T.fg, 0.67)}`,
};

export const render = ({ items }, dispatch) => {
  const act = (...args) => () => run(script(...args)).then((output) => dispatch({ output })).catch(() => {});
  const open = (items || []).filter((i) => !i.done);
  const done = (items || []).filter((i) => i.done);
  const shown = open.concat(done).slice(0, maxItems);
  const more = open.length + done.length - shown.length;

  return (
    <div style={S.panel(W)}>
      <Keyframes />
      <style>{`.rt-todo:hover { text-decoration: underline; }`}</style>
      <Header drag="todo" prompt="C:\> TODO.EXE" />
      <Rule />
      <div style={{ display: "flex", gap: 6, marginTop: 6 }}>
        <div style={button} title="Add an item" onClick={act("ask")}>ADD</div>
        <div style={button} title="Remove ticked items" onClick={act("clear")}>CLR</div>
        <div style={button} title="Open the list in your text editor" onClick={act("edit")}>EDIT</div>
      </div>
      <Rule gap={8} />

      {shown.length === 0 && <div style={{ ...S.dim, marginTop: 4 }}>{items ? "NOTHING TO DO" : "LOADING..."}</div>}
      {shown.map((i) => (
        <div
          key={i.n + i.line}
          title={i.text}
          onClick={act("toggle", i.n, i.line)}
          style={{ ...S.click, ...(i.done ? S.dim : i.urgent ? S.warn : null), display: "flex", marginTop: 4 }}
        >
          <span style={{ flex: "none" }}>{i.done ? "[X] " : "[ ] "}</span>
          <span
            className="rt-todo"
            style={{ flex: 1, minWidth: 0, whiteSpace: "normal", overflowWrap: "anywhere", display: "-webkit-box",
              WebkitLineClamp: 2, WebkitBoxOrient: "vertical", overflow: "hidden",
              ...(i.done ? { textDecoration: "line-through" } : null) }}
          >
            {i.text}
          </span>
        </div>
      ))}

      <Rule gap={8} />
      <div style={S.dim}>
        {`${open.length} OPEN  .  ${done.length} DONE` + (more > 0 ? `  .  ${more} NOT SHOWN` : "")}
      </div>
      <Scanlines />
    </div>
  );
};
