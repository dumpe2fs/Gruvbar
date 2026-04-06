use serde::Deserialize;
use std::collections::HashMap;
use std::io::{self, BufRead, BufReader, Write};
use std::process::{Command, Stdio};
use std::thread;
use std::time::Duration;
use zbus::blocking::Connection;
use zbus::names::InterfaceName;
use zbus::zvariant::OwnedValue;

const SPOTIFY_BUS: &str = "org.mpris.MediaPlayer2.spotify_player";
const MPRIS_PATH: &str = "/org/mpris/MediaPlayer2";
const PLAYER_IFACE: &str = "org.mpris.MediaPlayer2.Player";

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

fn emit_spotify(status: &str, meta: &str, art: &str) {
    println!("S:{}|{}|{}", status, meta, art);
    let _ = io::stdout().flush();
}

fn extract_spotify_state(props: &HashMap<String, OwnedValue>) -> (String, String, String) {
    let status = props
        .get("PlaybackStatus")
        .and_then(|v| <String>::try_from(v.clone()).ok())
        .unwrap_or_else(|| "Stopped".into());

    let (meta_str, art_url) = props
        .get("Metadata")
        .and_then(|v| HashMap::<String, OwnedValue>::try_from(v.clone()).ok())
        .map(|meta| {
            let artist = meta
                .get("xesam:artist")
                .and_then(|v| Vec::<String>::try_from(v.clone()).ok())
                .and_then(|a| a.into_iter().next())
                .unwrap_or_default();
            let title = meta
                .get("xesam:title")
                .and_then(|v| <String>::try_from(v.clone()).ok())
                .unwrap_or_default();
            let art = meta
                .get("mpris:artUrl")
                .and_then(|v| <String>::try_from(v.clone()).ok())
                .unwrap_or_default();
            (format!("{} - {}", artist, title), art)
        })
        .unwrap_or_else(|| ("Not running".into(), String::new()));

    (status, meta_str, art_url)
}

fn spotify_command(conn: &Connection, method: &str) {
    let _ = conn.call_method(
        Some(SPOTIFY_BUS),
        MPRIS_PATH,
        Some(PLAYER_IFACE),
        method,
        &(),
    );
}

fn main() {
    // Shared D-Bus connection for stdin commands
    let dbus_conn = Connection::session().ok();

    // Thread: Stdin (commands from Quickshell)
    let stdin_conn = dbus_conn.clone();
    thread::spawn(move || {
        let stdin = io::stdin();
        for line in stdin.lock().lines().flatten() {
            match line.trim() {
                "switch" => {
                    let _ = Command::new("niri")
                        .args(["msg", "action", "switch-layout", "next"])
                        .spawn();
                }
                "prev" => {
                    if let Some(ref c) = stdin_conn {
                        spotify_command(c, "Previous");
                    }
                }
                "play" => {
                    if let Some(ref c) = stdin_conn {
                        spotify_command(c, "PlayPause");
                    }
                }
                "next" => {
                    if let Some(ref c) = stdin_conn {
                        spotify_command(c, "Next");
                    }
                }
                _ => {}
            }
        }
    });

    // Thread: Memory Monitoring
    thread::spawn(|| loop {
        if let Some(usage) = get_mem_usage() {
            println!("M:{}", usage);
            let _ = io::stdout().flush();
        }
        thread::sleep(Duration::from_secs(10));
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
        thread::sleep(Duration::from_secs(30));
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

        update_audio();
        for line in reader.lines().flatten() {
            if line.contains("sink") {
                update_audio();
            }
        }
    });

    // Thread: Spotify D-Bus Monitor
    thread::spawn(|| loop {
        let conn = match Connection::session() {
            Ok(c) => c,
            Err(_) => {
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        };

        let proxy = match zbus::blocking::fdo::PropertiesProxy::builder(&conn)
            .destination(SPOTIFY_BUS)
            .and_then(|b| b.path(MPRIS_PATH))
            .and_then(|b| b.build())
        {
            Ok(p) => p,
            Err(_) => {
                emit_spotify("Stopped", "Not running", "");
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        };

        // Read initial state
        let iface: InterfaceName = PLAYER_IFACE.try_into().unwrap();
        match proxy.get_all(iface.clone()) {
            Ok(props) => {
                let (s, m, a) = extract_spotify_state(&props);
                emit_spotify(&s, &m, &a);
            }
            Err(_) => {
                emit_spotify("Stopped", "Not running", "");
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        }

        // Listen for property changes
        let iter = match proxy.receive_properties_changed() {
            Ok(i) => i,
            Err(_) => {
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        };

        for signal in iter {
            if let Ok(args) = signal.args() {
                if args.interface_name() == PLAYER_IFACE {
                    // Re-read full state on any change for consistency
                    if let Ok(props) = proxy.get_all(iface.clone()) {
                        let (s, m, a) = extract_spotify_state(&props);
                        emit_spotify(&s, &m, &a);
                    }
                }
            }
        }

        // Signal iterator ended — spotify likely exited
        emit_spotify("Stopped", "Not running", "");
        thread::sleep(Duration::from_secs(3));
    });

    // Thread: Spotify Exit Detector (NameOwnerChanged)
    thread::spawn(|| {
        let conn = match Connection::session() {
            Ok(c) => c,
            Err(_) => return,
        };
        let dbus_proxy = match zbus::blocking::fdo::DBusProxy::new(&conn) {
            Ok(p) => p,
            Err(_) => return,
        };
        let iter = match dbus_proxy.receive_name_owner_changed() {
            Ok(i) => i,
            Err(_) => return,
        };
        for signal in iter {
            if let Ok(args) = signal.args() {
                if args.name().as_str() == SPOTIFY_BUS {
                    let gone = args
                        .new_owner()
                        .as_ref()
                        .map_or(true, |o| o.as_str().is_empty());
                    if gone {
                        emit_spotify("Stopped", "Not running", "");
                    }
                }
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
                    "WindowsChanged" => {
                        if let Some(windows) = data.get("windows").and_then(|w| w.as_array()) {
                            cached_windows.clear();
                            for win_val in windows {
                                if let Ok(win) = serde_json::from_value::<Window>(win_val.clone()) {
                                    cached_windows.insert(win.id, win);
                                }
                            }
                        }
                    }
                    "WindowOpenedOrChanged" => {
                        if let Some(win_val) = data.get("window") {
                            if let Ok(win) = serde_json::from_value::<Window>(win_val.clone()) {
                                let was_focused = cached_windows.get(&win.id).map_or(false, |w| w.is_focused);
                                let is_focused = win.is_focused || was_focused;
                                cached_windows.insert(win.id, win);
                                if is_focused {
                                    if let Some(f) = cached_windows.values().find(|w| w.is_focused) {
                                        let out = f.title.as_deref().or(f.app_id.as_deref()).unwrap_or("");
                                        println!("W:{}", out);
                                        let _ = io::stdout().flush();
                                    }
                                }
                            }
                        }
                    }
                    "WindowClosed" => {
                        if let Some(id) = data.get("id").and_then(|id| id.as_u64()) {
                            cached_windows.remove(&id);
                        }
                    }
                    "WorkspaceActivated" => {}
                    "WindowFocusChanged" => {
                        if let Some(id) = data.get("id").and_then(|id| id.as_u64()) {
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
