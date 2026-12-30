// RetroTerm right-click menu for the macOS widgets (plain DOM, no JSX).
// It is drawn on document.body, not inside the panel, because panels clip their contents.
import { T, rgba } from "./core.js";
import { CONFIG } from "./config.js";

const ID = "rt-menu"; // one menu at a time, shared by all panels

export const closeMenu = () => {
  const old = document.getElementById(ID);
  if (old) old.rtClose();
};

// items: { head: "TEXT" } | { rule: true } | { label, on (shows a mark), action }
export const openMenu = (x, y, items) => {
  closeMenu();
  const menu = document.createElement("div");
  menu.id = ID;
  Object.assign(menu.style, {
    position: "absolute", zIndex: 9999, left: "0", top: "0", padding: "6px 0", cursor: "default",
    background: rgba(T.bg, 0.97), border: `2px solid ${rgba(T.fg, 0.67)}`, borderRadius: "4px",
    color: rgba(T.fg), fontFamily: CONFIG.font, fontSize: CONFIG.fontSize + "px", lineHeight: "1.4",
    whiteSpace: "pre", userSelect: "none", webkitUserSelect: "none",
  });

  let timer = null;
  const outside = (e) => { if (!menu.contains(e.target)) menu.rtClose(); };
  menu.rtClose = () => {
    clearTimeout(timer);
    window.removeEventListener("mousedown", outside, true);
    menu.remove();
  };

  items.forEach((it) => {
    const row = document.createElement("div");
    if (it.rule) {
      Object.assign(row.style, { margin: "5px 10px", borderTop: `1px dashed ${rgba(T.dim)}` });
    } else if (it.head) {
      row.textContent = it.head;
      Object.assign(row.style, { padding: "0 12px", color: rgba(T.dim) });
    } else {
      row.textContent = (it.on ? "> " : "  ") + it.label;
      row.style.padding = "0 12px";
      row.style.cursor = "pointer";
      row.onmouseenter = () => { row.style.background = rgba(T.fg, 0.9); row.style.color = rgba(T.bg); };
      row.onmouseleave = () => { row.style.background = ""; row.style.color = ""; };
      row.onclick = () => { menu.rtClose(); it.action(); };
    }
    menu.appendChild(row);
  });

  // Clicks on the bare desktop never reach Übersicht, so also close once the pointer has left.
  menu.onmouseleave = () => { timer = setTimeout(menu.rtClose, 700); };
  menu.onmouseenter = () => clearTimeout(timer);
  window.addEventListener("mousedown", outside, true);

  document.body.appendChild(menu);
  menu.style.left = Math.max(0, Math.min(x - 4, window.innerWidth - menu.offsetWidth)) + "px";
  menu.style.top = Math.max(0, Math.min(y - 4, window.innerHeight - menu.offsetHeight)) + "px";
};
