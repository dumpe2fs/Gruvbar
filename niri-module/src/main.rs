use serde::Deserialize;
use std::io::{self, BufRead, BufReader, Write};
use std::process::{Command, Stdio};
use std::thread;

#[derive(Deserialize, Debug, Clone)]
struct Window {
    id: u64,
    title: Option<String>,
    app_id: Option<String>,
    is_focused: bool,
}

fn print_layout(names: &[String], idx: usize) {
    if let Some(name) = names.get(idx) {
        let lower = name.to_lowercase();
        let out_name = if lower.contains("english") {
            "EN".to_string()
        } else if lower.contains("russian") {
            "RU".to_string()
        } else if name.len() >= 2 {
            name[..2].to_uppercase()
        } else {
            name.clone()
        };
        println!("L:{}", out_name);
        let _ = io::stdout().flush();
    }
}

fn get_mem_usage() -> Option<u64> {
    let content = std::fs::read_to_string("/proc/meminfo").ok()?;
    let mut total = 0;
    let mut available = 0;
    for line in content.lines() {
        if line.starts_with("MemTotal:") {
            total = line.split_whitespace().nth(1)?.parse::<u64>().ok()?;
        } else if line.starts_with("MemAvailable:") {
            available = line.split_whitespace().nth(1)?.parse::<u64>().ok()?;
        }
    }
    if total > 0 {
        Some((total - available) * 100 / total)
    } else {
        None
    }
}

fn main() {
    // Thread: Stdin (commands from Quickshell)
    thread::spawn(|| {
        let stdin = io::stdin();
        for line in stdin.lock().lines().flatten() {
            if line.trim() == "switch" {
                let _ = Command::new("niri")
                    .args(["msg", "action", "switch-layout", "next"])
                    .spawn();
            }
        }
    });

    // Thread: Memory Monitoring
    thread::spawn(|| loop {
        if let Some(usage) = get_mem_usage() {
            println!("M:{}", usage);
            let _ = io::stdout().flush();
        }
        thread::sleep(std::time::Duration::from_secs(10));
    });

    // Thread: Network Monitoring
    thread::spawn(|| loop {
        let output = Command::new("nmcli")
            .args(["-t", "-f", "active,type,device,name", "connection", "show"])
            .output();
        if let Ok(out) = output {
            let s = String::from_utf8_lossy(&out.stdout);
            let active = s.lines().find(|l| l.starts_with("yes"));
            if let Some(line) = active {
                let parts: Vec<&str> = line.split(':').collect();
                if parts.len() >= 4 {
                    let net_type = parts[1];
                    let dev = parts[2];
                    let name = parts[3];
                    let status = if net_type.contains("wireless") { "wifi" } else { "ethernet" };
                    println!("N:{}|{}|{}", status, dev, name);
                }
            } else {
                println!("N:disconnected||");
            }
            let _ = io::stdout().flush();
        }
        thread::sleep(std::time::Duration::from_secs(30));
    });

    // Thread: Audio Monitoring
    thread::spawn(|| {
        let mut child = Command::new("pactl")
            .args(["subscribe"])
            .stdout(Stdio::piped())
            .spawn()
            .expect("Failed to start pactl subscribe");

        let stdout = child.stdout.take().expect("Failed to get pactl stdout");
        let reader = BufReader::new(stdout);

        let update_audio = || {
            let out = Command::new("wpctl")
                .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
                .output();
            if let Ok(o) = out {
                let s = String::from_utf8_lossy(&o.stdout);
                let muted = s.contains("[MUTED]");
                let vol_str = s.replace("Volume:", "").replace("[MUTED]", "").trim().to_string();
                if let Ok(vol_f) = vol_str.parse::<f32>() {
                    let vol = (vol_f * 100.0).round() as i32;
                    println!("A:{}|{}", vol, if muted { "1" } else { "0" });
                    let _ = io::stdout().flush();
                }
            }
        };

        update_audio(); // Initial update
        for line in reader.lines().flatten() {
            if line.contains("sink") {
                update_audio();
            }
        }
    });

    // Main Loop: Niri Events
    let niri_msg = Command::new("niri")
        .args(["msg", "-j", "event-stream"])
        .stdout(Stdio::piped())
        .spawn()
        .expect("Failed to start niri msg -j event-stream");

    let stdout = niri_msg.stdout.expect("Failed to get stdout");
    let reader = BufReader::new(stdout);

    let mut cached_names: Vec<String> = Vec::new();
    let mut cached_windows: std::collections::HashMap<u64, Window> = std::collections::HashMap::new();

    for line in reader.lines().flatten() {
        if let Ok(v) = serde_json::from_str::<serde_json::Value>(&line) {
            if let Some(obj) = v.as_object() {
                let event_type = obj.keys().next().map(|s| s.as_str()).unwrap_or("");
                let data = obj.values().next().unwrap();

                match event_type {
                    "KeyboardLayoutsChanged" => {
                        if let Some(kb) = data.get("keyboard_layouts") {
                            if let Ok(names) = serde_json::from_value::<Vec<String>>(kb.get("names").cloned().unwrap_or_default()) {
                                cached_names = names;
                                if let Some(idx) = kb.get("current_idx").and_then(|idx| idx.as_u64()) {
                                    print_layout(&cached_names, idx as usize);
                                }
                            }
                        }
                    }
                    "KeyboardLayoutSwitched" => {
                        if let Some(idx) = data.get("idx").and_then(|idx| idx.as_u64()) {
                            print_layout(&cached_names, idx as usize);
                        }
                    }
                    "WindowsChanged" | "WorkspaceActivated" | "WindowOpened" | "WindowClosed" => {
                        // Niri often updates full windows list
                        if let Some(windows) = data.get("windows").and_then(|w| w.as_array()) {
                            for win_val in windows {
                                if let Ok(win) = serde_json::from_value::<Window>(win_val.clone()) {
                                    // If this window is focused, set others to false in our cache
                                    if win.is_focused {
                                        for w in cached_windows.values_mut() {
                                            w.is_focused = false;
                                        }
                                    }
                                    cached_windows.insert(win.id, win);
                                }
                            }
                        }
                        
                        // Print currently focused window
                        if let Some(focused) = cached_windows.values().find(|w| w.is_focused) {
                            let out = focused.title.as_deref().or(focused.app_id.as_deref()).unwrap_or("");
                            println!("W:{}", out);
                            let _ = io::stdout().flush();
                        }
                    }
                    "WindowFocused" => {
                        if let Some(id) = data.get("window_id").and_then(|id| id.as_u64()) {
                            for w in cached_windows.values_mut() {
                                w.is_focused = w.id == id;
                            }
                            if let Some(focused) = cached_windows.get(&id) {
                                let out = focused.title.as_deref().or(focused.app_id.as_deref()).unwrap_or("");
                                println!("W:{}", out);
                                let _ = io::stdout().flush();
                            }
                        }
                    }
                    _ => {}
                }
            }
        }
    }
}
