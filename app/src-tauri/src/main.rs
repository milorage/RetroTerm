// RetroTerm desktop widgets: one backend, three transparent always-on-bottom windows
// (sysmon, weather, news) that look the same on Windows, macOS and Linux.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod config;
mod sysmon;

use serde::Serialize;
use serde_json::{json, Value};
use std::path::PathBuf;
use std::sync::atomic::{AtomicU64, Ordering};
use std::sync::{Arc, Mutex};
use std::time::Duration;
use tauri::menu::{CheckMenuItem, IsMenuItem, Menu, MenuItem, PredefinedMenuItem, Submenu};
use tauri::tray::TrayIconBuilder;
use tauri::{AppHandle, Emitter, LogicalPosition, LogicalSize, Manager, State, WebviewUrl, WebviewWindow, WebviewWindowBuilder, WindowEvent, Wry};
use tauri_plugin_autostart::{MacosLauncher, ManagerExt};
use tauri_plugin_opener::OpenerExt;

const WIDGETS: [(&str, &str, f64); 3] = [("weather", "WEATHER.EXE", 340.0), ("sysmon", "SYSMON.EXE", 340.0), ("news", "NEWSFEED.EXE", 480.0)];
/// transparent margin around each panel so the glow isn't clipped
const PAD: f64 = 6.0;
const UA: &str = "Mozilla/5.0 (compatible; RetroTerm/0.1; +desktop widget)";

struct Shared {
    cfg: Mutex<Value>,
    path: PathBuf,
    sys: Mutex<sysmon::Sysmon>,
    move_gen: Arc<AtomicU64>,
    /// tray check items, kept so their ticks follow the settings
    theme_items: Mutex<Vec<(String, CheckMenuItem<Wry>)>>,
    panel_items: Mutex<Vec<(String, CheckMenuItem<Wry>)>>,
    autostart_item: Mutex<Option<CheckMenuItem<Wry>>>,
}

// ------------------------------------------------------------------ commands

#[tauri::command]
fn get_config(s: State<Shared>) -> Value {
    s.cfg.lock().unwrap().clone()
}

#[tauri::command]
fn sysmon(s: State<Shared>) -> Value {
    let cfg = s.cfg.lock().unwrap().clone();
    let snap = s.sys.lock().unwrap().snapshot(&cfg);
    serde_json::to_value(snap).unwrap_or(Value::Null)
}

fn agent() -> ureq::Agent {
    ureq::AgentBuilder::new().timeout(Duration::from_secs(20)).user_agent(UA).build()
}

fn get_text(agent: &ureq::Agent, url: &str) -> Result<String, String> {
    agent.get(url).call().map_err(|e| e.to_string())?.into_string().map_err(|e| e.to_string())
}

#[tauri::command]
async fn weather(s: State<'_, Shared>) -> Result<String, String> {
    let cfg = s.cfg.lock().unwrap().clone();
    let url = format!(
        "https://api.open-meteo.com/v1/forecast?latitude={}&longitude={}\
         &current=temperature_2m,apparent_temperature,relative_humidity_2m,weather_code,wind_speed_10m,is_day\
         &daily=weather_code,temperature_2m_max,temperature_2m_min\
         &temperature_unit=fahrenheit&wind_speed_unit=mph&timezone=auto&forecast_days=4",
        config::num(&cfg, "/weather/lat", 38.9696),
        config::num(&cfg, "/weather/lon", -77.3861)
    );
    tauri::async_runtime::spawn_blocking(move || get_text(&agent(), &url)).await.map_err(|e| e.to_string())?
}

#[derive(Serialize)]
struct FeedRaw {
    src: String,
    raw: String,
}

/// Fetch every configured feed in parallel. A failed feed comes back empty.
#[tauri::command]
async fn feeds(s: State<'_, Shared>) -> Result<Vec<FeedRaw>, String> {
    let cfg = s.cfg.lock().unwrap().clone();
    let list: Vec<(String, String)> = cfg
        .pointer("/news/feeds")
        .and_then(Value::as_array)
        .map(|a| {
            a.iter()
                .filter_map(|f| Some((f.get("src")?.as_str()?.to_string(), f.get("url")?.as_str()?.to_string())))
                .filter(|(_, u)| u.starts_with("https://") || u.starts_with("http://"))
                .collect()
        })
        .unwrap_or_default();
    tauri::async_runtime::spawn_blocking(move || {
        let agent = agent();
        let handles: Vec<_> = list
            .into_iter()
            .map(|(src, url)| {
                let agent = agent.clone();
                std::thread::spawn(move || FeedRaw { raw: get_text(&agent, &url).unwrap_or_default(), src })
            })
            .collect();
        handles.into_iter().filter_map(|h| h.join().ok()).collect()
    })
    .await
    .map_err(|e| e.to_string())
}

/// Open a web link, or a drive that sysmon is currently showing. Nothing else.
#[tauri::command]
fn open_target(app: AppHandle, s: State<Shared>, target: String) -> Result<(), String> {
    if target.starts_with("https://") || target.starts_with("http://") {
        return app.opener().open_url(target, None::<&str>).map_err(|e| e.to_string());
    }
    let known = s.sys.lock().unwrap().drives().iter().any(|d| d.mount == target);
    if known {
        return app.opener().open_path(target, None::<&str>).map_err(|e| e.to_string());
    }
    Err("not allowed".into())
}

/// Resize the calling window to fit its panel (the panel grows when drives are plugged in).
#[tauri::command]
fn fit(window: WebviewWindow, width: f64, height: f64) {
    let _ = window.set_size(LogicalSize::new(width.ceil() + 2.0 * PAD, height.ceil() + 2.0 * PAD));
}

// ------------------------------------------------------------------ windows

/// Saved {x, y} wins; otherwise {top, right} from the primary monitor's top-right corner.
fn initial_position(app: &AppHandle, pos: &Value, width: f64) -> (f64, f64) {
    if let (Some(x), Some(y)) = (pos.get("x").and_then(Value::as_f64), pos.get("y").and_then(Value::as_f64)) {
        return (x, y);
    }
    let top = pos.get("top").and_then(Value::as_f64).unwrap_or(40.0);
    let right = pos.get("right").and_then(Value::as_f64).unwrap_or(20.0);
    let (mx, my, mw) = match app.primary_monitor().ok().flatten() {
        Some(m) => {
            let sf = m.scale_factor();
            let (p, sz) = (m.position().to_logical::<f64>(sf), m.size().to_logical::<f64>(sf));
            (p.x, p.y, sz.width)
        }
        None => (0.0, 0.0, 1920.0),
    };
    (mx + mw - right - width - PAD, my + top - PAD)
}

// Panels are independent, like Rainmeter skins: each can be closed (removed, not just hidden) or given
// its own color, and the others stay as they are. Settings: "panels": { "<label>": { "show", "theme" } };
// an empty "theme" means "follow the global theme" (tray > Color).

fn panel_title(label: &str) -> &'static str {
    WIDGETS.iter().find(|w| w.0 == label).map(|w| w.1).unwrap_or("PANEL")
}

fn panel_shown(cfg: &Value, label: &str) -> bool {
    cfg.pointer(&format!("/panels/{label}/show")).and_then(Value::as_bool).unwrap_or(true)
}

fn theme_exists(cfg: &Value, key: &str) -> bool {
    cfg.get("themes").and_then(|t| t.get(key)).is_some()
}

/// The theme a panel actually uses: its own if set (and still defined), otherwise the global one.
fn panel_theme(cfg: &Value, label: &str) -> String {
    match cfg.pointer(&format!("/panels/{label}/theme")).and_then(Value::as_str) {
        Some(t) if !t.is_empty() && theme_exists(cfg, t) => t.to_string(),
        _ => cfg["theme"].as_str().unwrap_or("green").to_string(),
    }
}

fn set_panel_field(cfg: &mut Value, label: &str, key: &str, v: Value) {
    if !cfg.get("panels").map_or(false, Value::is_object) {
        cfg["panels"] = json!({});
    }
    if !cfg["panels"].get(label).map_or(false, Value::is_object) {
        cfg["panels"][label] = json!({});
    }
    cfg["panels"][label][key] = v;
}

fn open_widgets(app: &AppHandle) -> tauri::Result<()> {
    let cfg = app.state::<Shared>().cfg.lock().unwrap().clone();
    for (label, _, _) in WIDGETS {
        if panel_shown(&cfg, label) {
            open_panel(app, label)?;
        }
    }
    Ok(())
}

fn open_panel(app: &AppHandle, label: &str) -> tauri::Result<()> {
    if app.get_webview_window(label).is_some() {
        return Ok(());
    }
    let Some(&(_, title, width)) = WIDGETS.iter().find(|w| w.0 == label) else { return Ok(()) };
    let cfg = app.state::<Shared>().cfg.lock().unwrap().clone();
    let pos = cfg.pointer(&format!("/position/{label}")).cloned().unwrap_or(Value::Null);
    let (x, y) = initial_position(app, &pos, width);
    let builder = WebviewWindowBuilder::new(app, label, WebviewUrl::App("index.html".into()));
    // Send colors to the screen unchanged, like Rainmeter (WebView2 otherwise converts them with the
    // monitor's color profile, which shifts the green on wide-gamut screens). Tauri's default flags are kept.
    #[cfg(windows)]
    let builder = builder.additional_browser_args(
        "--force-color-profile=srgb --disable-features=msWebOOUI,msPdfOOUI,msSmartScreenProtection",
    );
    let win = builder
        .title(format!("RetroTerm {title}"))
        .inner_size(width + 2.0 * PAD, 200.0)
        .position(x, y)
        .transparent(true)
        .decorations(false)
        .shadow(false)
        .resizable(false)
        .maximizable(false)
        .minimizable(false)
        .skip_taskbar(true)
        .always_on_bottom(true)
        .visible_on_all_workspaces(true)
        .build()?;
    remember_position(app, &win);
    Ok(())
}

/// Show or remove one panel and remember the choice (it stays that way after a restart).
fn set_panel_shown(app: &AppHandle, label: &str, show: bool) {
    let s = app.state::<Shared>();
    {
        let mut cfg = s.cfg.lock().unwrap();
        set_panel_field(&mut cfg, label, "show", json!(show));
        config::save(&s.path, &cfg);
    }
    if show {
        if let Err(e) = open_panel(app, label) {
            eprintln!("retroterm: could not open {label}: {e}");
        }
    } else if let Some(w) = app.get_webview_window(label) {
        let _ = w.destroy(); // frees its WebView, like unloading a Rainmeter skin
    }
    sync_ticks(app);
}

/// After a drag, save where every open panel is (debounced: 1 s after the last move).
fn remember_position(app: &AppHandle, win: &WebviewWindow) {
    let app = app.clone();
    win.on_window_event(move |ev| {
        if let WindowEvent::Moved(_) = ev {
            let gen = app.state::<Shared>().move_gen.fetch_add(1, Ordering::SeqCst) + 1;
            let app = app.clone();
            std::thread::spawn(move || {
                std::thread::sleep(Duration::from_millis(1000));
                let s = app.state::<Shared>();
                if s.move_gen.load(Ordering::SeqCst) != gen {
                    return;
                }
                let mut cfg = s.cfg.lock().unwrap();
                for (label, _, _) in WIDGETS {
                    let Some(w) = app.get_webview_window(label) else { continue };
                    let (Ok(p), Ok(sf)) = (w.outer_position(), w.scale_factor()) else { continue };
                    let lp: LogicalPosition<f64> = p.to_logical(sf);
                    cfg["position"][label] = json!({ "x": lp.x.round(), "y": lp.y.round() });
                }
                config::save(&s.path, &cfg);
            });
        }
    });
}

// ------------------------------------------------------------------ themes

/// (key, display name) for every theme in the settings, in file order.
fn theme_list(cfg: &Value) -> Vec<(String, String)> {
    cfg.get("themes")
        .and_then(Value::as_object)
        .map(|m| m.iter().map(|(k, v)| (k.clone(), v.get("name").and_then(Value::as_str).unwrap_or(k).to_string())).collect())
        .unwrap_or_default()
}

fn save_and_broadcast(app: &AppHandle, change: impl FnOnce(&mut Value)) {
    let s = app.state::<Shared>();
    let cfg = {
        let mut cfg = s.cfg.lock().unwrap();
        change(&mut cfg);
        config::save(&s.path, &cfg);
        cfg.clone()
    };
    sync_ticks(app);
    let _ = app.emit("config", cfg);
}

/// Tray > Color: every panel to this theme (clears per-panel colors).
fn set_theme(app: &AppHandle, theme: &str) {
    if !theme_exists(&app.state::<Shared>().cfg.lock().unwrap(), theme) {
        eprintln!("retroterm: unknown theme '{theme}'");
        return;
    }
    let theme = theme.to_string();
    save_and_broadcast(app, |cfg| {
        cfg["theme"] = json!(theme);
        for (label, _, _) in WIDGETS {
            set_panel_field(cfg, label, "theme", json!(""));
        }
    });
}

/// Right-click a panel > Color: just that panel.
fn set_panel_theme(app: &AppHandle, label: &str, theme: &str) {
    if !theme_exists(&app.state::<Shared>().cfg.lock().unwrap(), theme) {
        return;
    }
    let (label, theme) = (label.to_string(), theme.to_string());
    save_and_broadcast(app, |cfg| set_panel_field(cfg, &label, "theme", json!(theme)));
}

/// Keep the tray ticks in line with the settings: a theme is ticked when every panel uses it.
fn sync_ticks(app: &AppHandle) {
    let s = app.state::<Shared>();
    let cfg = s.cfg.lock().unwrap().clone();
    let used: Vec<String> = WIDGETS.iter().map(|w| panel_theme(&cfg, w.0)).collect();
    for (key, item) in s.theme_items.lock().unwrap().iter() {
        let _ = item.set_checked(used.iter().all(|u| u == key));
    }
    for (label, item) in s.panel_items.lock().unwrap().iter() {
        let _ = item.set_checked(panel_shown(&cfg, label));
    }
}

fn reload_config(app: &AppHandle) {
    let s = app.state::<Shared>();
    let cfg = config::load(&s.path);
    *s.cfg.lock().unwrap() = cfg.clone();
    // themes may have been added or removed: rebuild the tray menu
    if let (Some(tray), Ok(menu)) = (app.tray_by_id("retroterm"), build_menu(app)) {
        let _ = tray.set_menu(Some(menu));
    }
    for (label, _, _) in WIDGETS {
        set_panel_shown(app, label, panel_shown(&cfg, label));
    }
    let _ = app.emit("config", cfg);
}

// ------------------------------------------------------------------ menus

/// Right-click menu for one panel (like right-clicking a Rainmeter skin).
#[tauri::command]
fn panel_menu(app: AppHandle, window: WebviewWindow) -> Result<(), String> {
    let label = window.label().to_string();
    let cfg = app.state::<Shared>().cfg.lock().unwrap().clone();
    let current = panel_theme(&cfg, &label);
    let menu = (|| -> tauri::Result<Menu<Wry>> {
        let mut themes = Vec::new();
        for (key, name) in theme_list(&cfg) {
            themes.push(CheckMenuItem::with_id(&app, format!("panel:{label}:theme:{key}"), name, true, key == current, None::<&str>)?);
        }
        let refs: Vec<&dyn IsMenuItem<Wry>> = themes.iter().map(|i| i as &dyn IsMenuItem<Wry>).collect();
        let color = Submenu::with_items(&app, "Color (this panel)", true, &refs)?;
        Menu::with_items(
            &app,
            &[
                &MenuItem::with_id(&app, "noop", format!("RetroTerm {}", panel_title(&label)), false, None::<&str>)?,
                &PredefinedMenuItem::separator(&app)?,
                &color,
                &MenuItem::with_id(&app, format!("panel:{label}:refresh"), "Refresh", label != "sysmon", None::<&str>)?,
                &PredefinedMenuItem::separator(&app)?,
                &MenuItem::with_id(&app, format!("panel:{label}:close"), "Close panel", true, None::<&str>)?,
            ],
        )
    })()
    .map_err(|e| e.to_string())?;
    window.popup_menu(&menu).map_err(|e| e.to_string())
}

fn build_menu(app: &AppHandle) -> tauri::Result<Menu<Wry>> {
    let s = app.state::<Shared>();
    let cfg = s.cfg.lock().unwrap().clone();
    let used: Vec<String> = WIDGETS.iter().map(|w| panel_theme(&cfg, w.0)).collect();

    let mut themes = Vec::new();
    for (key, name) in theme_list(&cfg) {
        let all = used.iter().all(|u| *u == key);
        themes.push((key.clone(), CheckMenuItem::with_id(app, format!("theme:{key}"), name, true, all, None::<&str>)?));
    }
    let refs: Vec<&dyn IsMenuItem<Wry>> = themes.iter().map(|(_, i)| i as &dyn IsMenuItem<Wry>).collect();
    let color = Submenu::with_items(app, "Color (all panels)", true, &refs)?;
    *s.theme_items.lock().unwrap() = themes;

    let mut panels = Vec::new();
    for (label, _, _) in WIDGETS {
        let name = match label { "weather" => "Weather", "sysmon" => "System monitor", _ => "Security news" };
        panels.push((label.to_string(), CheckMenuItem::with_id(app, format!("toggle:{label}"), name, true, panel_shown(&cfg, label), None::<&str>)?));
    }
    let panel_refs: Vec<&dyn IsMenuItem<Wry>> = panels.iter().map(|(_, i)| i as &dyn IsMenuItem<Wry>).collect();
    let panel_menu = Submenu::with_items(app, "Panels", true, &panel_refs)?;
    *s.panel_items.lock().unwrap() = panels;

    let autostart = CheckMenuItem::with_id(app, "autostart", "Start at login", true, app.autolaunch().is_enabled().unwrap_or(false), None::<&str>)?;
    *s.autostart_item.lock().unwrap() = Some(autostart.clone());

    Menu::with_items(
        app,
        &[
            &panel_menu,
            &color,
            &PredefinedMenuItem::separator(app)?,
            &MenuItem::with_id(app, "refresh", "Refresh weather + news", true, None::<&str>)?,
            &MenuItem::with_id(app, "settings", "Edit settings...", true, None::<&str>)?,
            &MenuItem::with_id(app, "reload", "Reload settings", true, None::<&str>)?,
            &MenuItem::with_id(app, "reset", "Reset panel positions", true, None::<&str>)?,
            &autostart,
            &PredefinedMenuItem::separator(app)?,
            &MenuItem::with_id(app, "quit", "Quit RetroTerm", true, None::<&str>)?,
        ],
    )
}

/// One handler for every menu (tray and panel right-click menus).
fn on_menu(app: &AppHandle, id: &str) {
    if let Some(theme) = id.strip_prefix("theme:") {
        return set_theme(app, theme);
    }
    if let Some(label) = id.strip_prefix("toggle:") {
        let shown = app.get_webview_window(label).is_some();
        return set_panel_shown(app, label, !shown);
    }
    if let Some(rest) = id.strip_prefix("panel:") {
        let mut parts = rest.splitn(3, ':');
        let (label, action, arg) = (parts.next().unwrap_or(""), parts.next().unwrap_or(""), parts.next().unwrap_or(""));
        match action {
            "theme" => set_panel_theme(app, label, arg),
            "refresh" => {
                let _ = app.emit("refresh", label);
            }
            "close" => set_panel_shown(app, label, false),
            _ => {}
        }
        return;
    }
    match id {
        "refresh" => {
            let _ = app.emit("refresh", Value::Null);
        }
        "settings" => {
            let path = app.state::<Shared>().path.to_string_lossy().to_string();
            let _ = app.opener().open_path(path, None::<&str>);
        }
        "reload" => reload_config(app),
        "reset" => {
            let s = app.state::<Shared>();
            let cfg = {
                let mut cfg = s.cfg.lock().unwrap();
                cfg["position"] = config::defaults()["position"].clone();
                config::save(&s.path, &cfg);
                cfg.clone()
            };
            for (label, _, width) in WIDGETS {
                if let Some(w) = app.get_webview_window(label) {
                    let (x, y) = initial_position(app, &cfg["position"][label], width);
                    let _ = w.set_position(LogicalPosition::new(x, y));
                }
            }
        }
        "autostart" => {
            let al = app.autolaunch();
            let on = al.is_enabled().unwrap_or(false);
            let _ = if on { al.disable() } else { al.enable() };
            if let Some(item) = app.state::<Shared>().autostart_item.lock().unwrap().as_ref() {
                let _ = item.set_checked(al.is_enabled().unwrap_or(!on));
            }
        }
        "quit" => app.exit(0),
        _ => {}
    }
}

fn build_tray(app: &AppHandle) -> tauri::Result<()> {
    let menu = build_menu(app)?;
    TrayIconBuilder::with_id("retroterm")
        .icon(app.default_window_icon().cloned().expect("app icon"))
        .tooltip("RetroTerm")
        .menu(&menu)
        .build(app)?;
    Ok(())
}

/// Command line (sent to the running copy if there is one):
///   retroterm --theme amber                  every panel
///   retroterm --panel news --theme cyberpunk one panel
///   retroterm --show weather | --hide weather
fn handle_args(app: &AppHandle, args: &[String]) {
    let mut panel: Option<String> = None;
    let mut it = args.iter().skip(1);
    while let Some(a) = it.next() {
        let (flag, inline) = match a.split_once('=') {
            Some((f, v)) => (f, Some(v.to_string())),
            None => (a.as_str(), None),
        };
        let mut value = || inline.clone().or_else(|| it.next().cloned());
        match flag {
            "--panel" => panel = value(),
            "--theme" => {
                if let Some(t) = value() {
                    match &panel {
                        Some(p) => set_panel_theme(app, p, &t),
                        None => set_theme(app, &t),
                    }
                }
            }
            "--show" => {
                if let Some(p) = value() {
                    set_panel_shown(app, &p, true)
                }
            }
            "--hide" => {
                if let Some(p) = value() {
                    set_panel_shown(app, &p, false)
                }
            }
            _ => {}
        }
    }
}

// ------------------------------------------------------------------ main

fn main() {
    tauri::Builder::default()
        .plugin(tauri_plugin_single_instance::init(|app, args, _cwd| handle_args(app, &args)))
        .plugin(tauri_plugin_opener::init())
        .plugin(tauri_plugin_autostart::init(MacosLauncher::LaunchAgent, None))
        .on_menu_event(|app, ev| on_menu(app, ev.id().as_ref()))
        .setup(|app| {
            let dir = app.path().config_dir()?.join("RetroTerm");
            let path = dir.join("config.json");
            let cfg = config::load(&path);
            app.manage(Shared {
                cfg: Mutex::new(cfg),
                path,
                sys: Mutex::new(sysmon::Sysmon::new()),
                move_gen: Arc::new(AtomicU64::new(0)),
                theme_items: Mutex::new(Vec::new()),
                panel_items: Mutex::new(Vec::new()),
                autostart_item: Mutex::new(None),
            });
            #[cfg(target_os = "macos")]
            app.set_activation_policy(tauri::ActivationPolicy::Accessory); // no Dock icon
            let handle = app.handle().clone();
            // command-line choices first, so panels open in the right color and hidden ones never appear
            handle_args(&handle, &std::env::args().collect::<Vec<_>>());
            open_widgets(&handle)?;
            build_tray(&handle)?;
            Ok(())
        })
        .invoke_handler(tauri::generate_handler![get_config, sysmon, weather, feeds, open_target, fit, panel_menu])
        .run(tauri::generate_context!())
        .expect("error while running RetroTerm");
}

