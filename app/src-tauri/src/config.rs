// Settings: <config dir>/RetroTerm/config.json (Windows %APPDATA%, macOS ~/Library/Application Support,
// Linux ~/.config). Missing keys fall back to default-config.json, so a user file only needs what it changes.
use serde_json::{Map, Value};
use std::path::{Path, PathBuf};

pub const DEFAULT: &str = include_str!("../default-config.json");

pub fn defaults() -> Value {
    serde_json::from_str(DEFAULT).expect("default-config.json is valid JSON")
}

/// Recursively fill keys missing from `user` with values from `base`.
fn merge(base: &Value, user: &Value) -> Value {
    match (base, user) {
        (Value::Object(b), Value::Object(u)) => {
            let mut out: Map<String, Value> = b.clone();
            for (k, uv) in u {
                let merged = match b.get(k) {
                    Some(bv) => merge(bv, uv),
                    None => uv.clone(),
                };
                out.insert(k.clone(), merged);
            }
            Value::Object(out)
        }
        (_, u) => u.clone(),
    }
}

pub fn load(path: &Path) -> Value {
    let base = defaults();
    match std::fs::read_to_string(path) {
        Ok(text) => match serde_json::from_str::<Value>(&text) {
            Ok(user) => merge(&base, &user),
            Err(e) => {
                eprintln!("retroterm: {} is not valid JSON ({e}); using defaults", path.display());
                base
            }
        },
        Err(_) => {
            // first run: write the defaults so the user has something to edit
            if let Some(dir) = path.parent() {
                let _ = std::fs::create_dir_all(dir);
            }
            let _ = std::fs::write(path, DEFAULT);
            base
        }
    }
}

pub fn save(path: &Path, cfg: &Value) {
    if let Some(dir) = path.parent() {
        let _ = std::fs::create_dir_all(dir);
    }
    if let Ok(text) = serde_json::to_string_pretty(cfg) {
        let tmp: PathBuf = path.with_extension("json.tmp");
        if std::fs::write(&tmp, text).is_ok() {
            let _ = std::fs::rename(&tmp, path);
        }
    }
}

pub fn num(v: &Value, ptr: &str, fallback: f64) -> f64 {
    v.pointer(ptr).and_then(Value::as_f64).unwrap_or(fallback)
}
