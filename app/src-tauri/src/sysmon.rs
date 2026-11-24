// CPU, memory, uptime and drives on every platform.
// Drives match the old per-platform widgets:
//   Windows: every drive letter (fixed, USB, network, CD, RAM disk), like the Rainmeter skin
//   macOS:   / plus /Volumes/*
//   Linux:   / and /home plus anything under /media, /run/media or /mnt
use serde::Serialize;
use serde_json::Value;
use std::time::{Duration, Instant};
use sysinfo::System;

#[derive(Serialize, Clone)]
pub struct Drive {
    pub mount: String,
    pub name: String,
    pub total: u64,
    pub free: u64,
    pub tag: Option<String>,
}

#[derive(Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Snapshot {
    cpu: f32,
    mem_used: u64,
    mem_total: u64,
    uptime: u64,
    drives: Vec<Drive>,
}

pub struct Sysmon {
    sys: System,
    drives: Vec<Drive>,
    last_scan: Option<Instant>,
}

impl Sysmon {
    pub fn new() -> Self {
        let mut sys = System::new();
        sys.refresh_cpu_usage(); // first sample; usage is measured between refreshes
        Sysmon { sys, drives: Vec::new(), last_scan: None }
    }

    pub fn drives(&self) -> &[Drive] {
        &self.drives
    }

    pub fn snapshot(&mut self, cfg: &Value) -> Snapshot {
        self.sys.refresh_cpu_usage();
        self.sys.refresh_memory();
        let poll = Duration::from_secs_f64(crate::config::num(cfg, "/sysmon/drivePoll", 3.0).max(1.0));
        if self.last_scan.map_or(true, |t| t.elapsed() >= poll) {
            let labels = cfg.pointer("/sysmon/labels").cloned().unwrap_or(Value::Null);
            self.drives = scan_drives(&labels);
            self.last_scan = Some(Instant::now());
        }
        let total = self.sys.total_memory();
        let avail = self.sys.available_memory();
        Snapshot {
            cpu: self.sys.global_cpu_usage(),
            mem_used: total.saturating_sub(avail),
            mem_total: total,
            uptime: System::uptime(),
            drives: self.drives.clone(),
        }
    }
}

fn label_for(labels: &Value, mount: &str) -> Option<String> {
    labels.get(mount).and_then(Value::as_str).map(str::to_string)
}

// ---------------------------------------------------------------- Windows
#[cfg(windows)]
fn scan_drives(labels: &Value) -> Vec<Drive> {
    use windows_sys::Win32::Storage::FileSystem::{GetDiskFreeSpaceExW, GetDriveTypeW, GetLogicalDrives, GetVolumeInformationW};
    let mask = unsafe { GetLogicalDrives() };
    let mut out = Vec::new();
    for i in 0..26u32 {
        if mask & (1 << i) == 0 {
            continue;
        }
        let letter = (b'A' + i as u8) as char;
        let root = format!("{letter}:\\");
        let wide: Vec<u16> = root.encode_utf16().chain(std::iter::once(0)).collect();
        // 2 removable, 3 fixed, 4 network, 5 CD, 6 RAM disk
        let tag = match unsafe { GetDriveTypeW(wide.as_ptr()) } {
            2 => Some("USB"),
            3 => None,
            4 => Some("NET"),
            5 => Some("CD"),
            6 => Some("RAM"),
            _ => continue,
        };
        let (mut avail, mut total, mut free_all) = (0u64, 0u64, 0u64);
        let ok = unsafe { GetDiskFreeSpaceExW(wide.as_ptr(), &mut avail, &mut total, &mut free_all) };
        if ok == 0 || total == 0 {
            continue; // empty card reader / CD drive
        }
        let mut name_buf = [0u16; 261];
        let got = unsafe {
            GetVolumeInformationW(
                wide.as_ptr(),
                name_buf.as_mut_ptr(),
                name_buf.len() as u32,
                std::ptr::null_mut(),
                std::ptr::null_mut(),
                std::ptr::null_mut(),
                std::ptr::null_mut(),
                0,
            )
        };
        let vol = if got != 0 {
            let end = name_buf.iter().position(|&c| c == 0).unwrap_or(0);
            String::from_utf16_lossy(&name_buf[..end]).trim().to_uppercase()
        } else {
            String::new()
        };
        // "C: OS", like the Rainmeter skin: drive letter, then the settings label, the volume label, or DISK
        let label = label_for(labels, &root).unwrap_or_else(|| if vol.is_empty() { "DISK".to_string() } else { vol });
        let name = format!("{letter}: {label}");
        out.push(Drive { mount: root, name, total, free: avail, tag: tag.map(str::to_string) });
    }
    out
}

// ---------------------------------------------------------------- macOS / Linux
#[cfg(not(windows))]
fn scan_drives(labels: &Value) -> Vec<Drive> {
    use sysinfo::Disks;
    const NET_FS: &[&str] = &["nfs", "nfs4", "cifs", "smb3", "smbfs", "afpfs", "fuse.sshfs", "sshfs", "davfs", "fuse.rclone", "webdav"];
    let disks = Disks::new_with_refreshed_list();
    let mut out: Vec<Drive> = Vec::new();
    let mut seen: Vec<(String, u64)> = Vec::new();
    for d in disks.list() {
        let mount = d.mount_point().to_string_lossy().to_string();
        let fs = d.file_system().to_string_lossy().to_lowercase();
        let total = d.total_space();
        if total == 0 {
            continue;
        }
        let root = mount == "/";
        let wanted = if cfg!(target_os = "macos") {
            root || mount.starts_with("/Volumes/")
        } else {
            root || mount == "/home" || mount.starts_with("/media/") || mount.starts_with("/run/media/") || mount.starts_with("/mnt/")
        };
        if !wanted {
            continue;
        }
        // the same device mounted twice (bind mounts, btrfs subvolumes) is shown once
        let dev = (d.name().to_string_lossy().to_string(), total);
        if !dev.0.is_empty() && seen.contains(&dev) {
            continue;
        }
        seen.push(dev);
        let tag = if NET_FS.contains(&fs.as_str()) {
            Some("NET")
        } else if d.is_removable() {
            Some("USB")
        } else if !root && mount != "/home" {
            Some("EXT")
        } else {
            None
        };
        let name = label_for(labels, &mount)
            .or_else(|| if root && cfg!(target_os = "macos") { label_for(labels, "/System/Volumes/Data") } else { None })
            .unwrap_or_else(|| mount.rsplit('/').find(|s| !s.is_empty()).unwrap_or("/").to_uppercase());
        out.push(Drive { mount, name, total, free: d.available_space(), tag: tag.map(str::to_string) });
    }
    // root first, then home, then the rest alphabetically
    out.sort_by_key(|d| (d.mount != "/", d.mount != "/home", d.mount.clone()));
    out
}
