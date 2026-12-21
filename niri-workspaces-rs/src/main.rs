use niri_ipc::socket::Socket;
use niri_ipc::state::{EventStreamStatePart, WindowsState, WorkspacesState};
use niri_ipc::{Event, Request, Response, Window, Workspace};
use serde_json::json;
use std::collections::HashMap;
use std::fs;
use std::io::{self, Write};
use std::time::{Duration, Instant};

fn main() {
    let mut last_error = String::new();
    loop {
        if let Err(e) = run_daemon() {
            // Log a repeating failure once, not every retry.
            let msg = e.to_string();
            if msg != last_error {
                eprintln!("Daemon error: {}, reconnecting in 1s...", msg);
                last_error = msg;
            }
            std::thread::sleep(std::time::Duration::from_secs(1));
        }
    }
}

fn run_daemon() -> Result<(), Box<dyn std::error::Error>> {
    // The stream starts with full workspace/window snapshots, then sends deltas.
    // Querying snapshots again per event adds two synchronous IPC round trips and
    // stops us reading the stream while subsequent events accumulate.
    let mut socket = Socket::connect()?;
    let reply = socket.send(Request::EventStream)?;
    match reply {
        Ok(Response::Handled) => {}
        Ok(other) => return Err(format!("Unexpected response: {:?}", other).into()),
        Err(msg) => return Err(msg.into()),
    }
    let mut workspaces = WorkspacesState::default();
    let mut windows = WindowsState::default();
    let mut have_workspaces = false;
    let mut have_windows = false;
    let mut terminal_cache = TerminalCache::default();
    let mut last_status = String::new();
    let mut stdout = io::stdout().lock();
    let mut read_event = socket.read_events();
    loop {
        let event = match read_event() {
            Ok(event) => event,
            // A line we cannot parse (event type newer than niri-ipc) was already consumed: skip it.
            Err(e) if e.kind() == io::ErrorKind::InvalidData => continue,
            Err(e) => return Err(e.into()),
        };
        match &event {
            Event::WorkspacesChanged { .. } => have_workspaces = true,
            Event::WindowsChanged { .. } => have_windows = true,
            _ => {}
        }
        let changed = apply_event(&mut workspaces, &mut windows, event);
        if changed && have_workspaces && have_windows {
            let ws: Vec<_> = workspaces.workspaces.values().cloned().collect();
            let win: Vec<_> = windows.windows.values().cloned().collect();
            let status = render_status(&ws, &win, &mut terminal_cache);
            if status != last_status {
                writeln!(stdout, "{status}")?;
                stdout.flush()?;
                last_status = status;
            }
        }
    }
}

fn apply_event(workspaces: &mut WorkspacesState, windows: &mut WindowsState, event: Event) -> bool {
    // Apply even non-visual events to keep the cached state complete.
    let changed = matches!(
        &event,
        Event::WorkspacesChanged { .. }
            | Event::WorkspaceActivated { .. }
            | Event::WorkspaceActiveWindowChanged { .. }
            | Event::WindowsChanged { .. }
            | Event::WindowOpenedOrChanged { .. }
            | Event::WindowClosed { .. }
            | Event::WindowFocusChanged { .. }
            | Event::WindowLayoutsChanged { .. }
    );
    if let Some(event) = workspaces.apply(event) {
        windows.apply(event);
    }
    changed
}

#[derive(Default)]
struct TerminalCache {
    entries: HashMap<i32, (Instant, (&'static str, bool))>,
}

impl TerminalCache {
    fn detect(&mut self, pid: i32) -> (&'static str, bool) {
        // A focus burst should not repeatedly walk the same process trees.
        // Recheck on the next event after 500ms so app detection stays fresh.
        let entry = self
            .entries
            .entry(pid)
            .or_insert_with(|| (Instant::now(), detect_terminal_app(pid as u32)));
        if entry.0.elapsed() >= Duration::from_millis(500) {
            *entry = (Instant::now(), detect_terminal_app(pid as u32));
        }
        entry.1
    }
}

fn render_status(
    workspaces: &[Workspace],
    windows: &[Window],
    terminal_cache: &mut TerminalCache,
) -> String {
    terminal_cache
        .entries
        .retain(|pid, _| windows.iter().any(|w| w.pid == Some(*pid)));
    let mut pid_counts: HashMap<i32, usize> = HashMap::new();
    for w in windows {
        if let Some(pid) = w.pid {
            *pid_counts.entry(pid).or_insert(0) += 1;
        }
    }
    let terminal_apps: HashMap<i32, (&str, bool)> = windows
        .iter()
        .filter(|w| is_terminal(w.app_id.as_deref().unwrap_or("")))
        .filter_map(|w| {
            let pid = w.pid?;
            let app_id = w.app_id.as_deref().unwrap_or("");
            if (app_id == "foot" || app_id == "footclient" || app_id == "kitty")
                && pid_counts.get(&pid).copied().unwrap_or(0) > 1
            {
                return None;
            }
            let (app, has_tmux) = terminal_cache.detect(pid);
            Some((pid, (app, has_tmux)))
        })
        .collect();
    let mut sorted_workspaces: Vec<&Workspace> = workspaces.iter().collect();
    sorted_workspaces.sort_by_key(|w| (w.idx, w.id));
    let mut before_focused: Vec<String> = Vec::new();
    let mut after_focused: Vec<String> = Vec::new();
    let mut focused_output = String::new();
    let mut current_section = "before";
    let mut tooltip = String::new();
    for ws in &sorted_workspaces {
        let mut ws_windows: Vec<&Window> = windows
            .iter()
            .filter(|w| w.workspace_id == Some(ws.id))
            .collect();
        ws_windows.sort_by_key(|win| window_sort_key(win));
        let win_count = ws_windows.len();
        let ws_name = ws.name.as_deref().unwrap_or("");
        let has_custom_name = !ws_name.is_empty();
        if win_count > 0 {
            if has_custom_name {
                tooltip.push_str(&format!("{}: {} windows\n", ws_name, win_count));
            } else {
                tooltip.push_str(&format!("ws{}: {} windows\n", ws.idx, win_count));
            }
        }

        // Skip empty unfocused workspaces entirely
        if win_count == 0 && !ws.is_focused {
            continue;
        }

        let ws_output = if win_count == 0 {
            if ws.idx > 4 {
                format!("<span color='#888888'>{}</span>", ws.idx)
            } else {
                "<span color='#888888'>·</span>".to_string()
            }
        } else {
            let mut output = String::new();
            if has_custom_name && ws.is_focused {
                output.push_str(&format!("<span color='#cccccc'>{}</span> ", ws_name));
            }
            for win in &ws_windows {
                let app_id = win.app_id.as_deref().unwrap_or("");
                let title = win.title.as_deref().unwrap_or("");
                let (mut color, is_tmux) = get_color(app_id, title, win.pid, &terminal_apps);
                if !ws.is_focused {
                    color = dim_color(&color);
                }
                let mut bar = if win.is_focused {
                    "█"
                } else if !ws.is_focused && ws.active_window_id == Some(win.id) {
                    "▌"
                } else {
                    "|"
                };
                if is_tmux && bar == "|" {
                    bar = "¦";
                }
                output.push_str(&format!("<span color='{}'>{}</span>", color, bar));
            }
            output
        };
        if ws.is_focused {
            focused_output = ws_output;
            current_section = "after";
        } else if current_section == "before" {
            before_focused.push(ws_output);
        } else {
            after_focused.push(ws_output);
        }
    }
    let mut output = String::new();
    for ws in &before_focused {
        output.push_str(ws);
        output.push_str("  ");
    }
    output.push_str(&focused_output);
    for ws in &after_focused {
        output.push_str("  ");
        output.push_str(ws);
    }
    if tooltip.ends_with('\n') {
        tooltip.pop();
    }
    let json_output = json!({
        "text": output,
        "tooltip": tooltip
    });
    json_output.to_string()
}

fn is_terminal(app_id: &str) -> bool {
    app_id == "Alacritty"
        || app_id == "kitty"
        || app_id == "com.mitchellh.ghostty"
        || app_id == "foot"
        || app_id == "footclient"
}


fn is_claude_title(title: &str) -> bool {
    let lower = title.to_lowercase();
    lower.contains("claude") || title.contains("✳")
}

fn detect_terminal_app(pid: u32) -> (&'static str, bool) {
    let mut found_claude = false;
    let mut found_codex = false;
    let mut found_jcode = false;
    let mut found_gemini = false;
    let mut found_nvim = false;
    let mut found_tmux = false;
    if let Ok(children) = get_all_descendants(pid) {
        for child_pid in children {
            if let Ok(cmdline) = fs::read_to_string(format!("/proc/{}/cmdline", child_pid)) {
                let cmdline = cmdline.to_lowercase();
                if cmdline.contains("jcode") {
                    found_jcode = true;
                }
                if cmdline.contains("claude") {
                    found_claude = true;
                }
                if cmdline.contains("codex") {
                    found_codex = true;
                }
                if cmdline.contains("gemini") {
                    found_gemini = true;
                }
                if cmdline.contains("nvim") || cmdline.contains("vim") {
                    found_nvim = true;
                }
                if cmdline.contains("tmux") {
                    found_tmux = true;
                }
            }
        }
    }
    let app = if found_jcode { "jcode" } else if found_claude { "claude" } else if found_codex { "codex" } else if found_gemini { "gemini" } else if found_nvim { "nvim" } else { "" };
    (app, found_tmux)
}

fn get_all_descendants(pid: u32) -> std::io::Result<Vec<u32>> {
    let mut descendants = Vec::new();
    let mut to_check = vec![pid];
    while let Some(current) = to_check.pop() {
        let children_path = format!("/proc/{}/task/{}/children", current, current);
        if let Ok(children_str) = fs::read_to_string(&children_path) {
            for child in children_str.split_whitespace() {
                if let Ok(child_pid) = child.parse::<u32>() {
                    descendants.push(child_pid);
                    to_check.push(child_pid);
                }
            }
        }
    }
    Ok(descendants)
}

fn get_color(app_id: &str, title: &str, pid: Option<i32>, terminal_apps: &HashMap<i32, (&str, bool)>) -> (String, bool) {
    if is_terminal(app_id) {
        let title_lower = title.to_lowercase();
        let has_tmux = pid.and_then(|p| terminal_apps.get(&p)).is_some_and(|&(_, tmux)| tmux);
        if title_lower.contains("jcode") {
            return ("#999999".to_string(), has_tmux);
        } else if is_claude_title(title) {
            return ("#f5a623".to_string(), has_tmux);
        } else if title_lower.contains("codex") {
            return ("#56b6c2".to_string(), has_tmux);
        } else if title_lower.contains("gemini") {
            return ("#4992EA".to_string(), has_tmux);
        } else if title_lower.contains("nvim") || title_lower.contains("vim") {
            return ("#98c379".to_string(), has_tmux);
        }
        if let Some(pid) = pid {
            if let Some(&(app, _)) = terminal_apps.get(&pid) {
                let color = match app {
                    "jcode" => "#999999",
                    "claude" => "#f5a623",
                    "codex" => "#56b6c2",
                    "nvim" => "#98c379",
                    "gemini" => "#4992EA",
                    _ => "#888888",
                };
                return (color.to_string(), has_tmux);
            }
        }
        return ("#888888".to_string(), has_tmux);
    }
    if app_id.contains("nvim") { return ("#98c379".to_string(), false); }
    { let aid = app_id.to_lowercase(); if aid.contains("antigravity") { return ("#98c379".to_string(), false); } }
    if app_id == "google-chrome" || app_id.contains("chrome") { return ("#ea4335".to_string(), false); }
    { let aid = app_id.to_lowercase(); if aid.contains("telegram") { return ("#0088cc".to_string(), false); } }
    if app_id == "firefox" { return ("#ff7139".to_string(), false); }
    if app_id == "vesktop" || app_id == "discord" { return ("#c678dd".to_string(), false); }
    if app_id == "spotify" || app_id.contains("spotify") { return ("#1DB954".to_string(), false); }
    if app_id.contains("todoist") { return ("#e06c75".to_string(), false); }
    if app_id.contains("mail.google") { return ("#e5c07b".to_string(), false); }
    ("#666666".to_string(), false)
}

fn dim_color(hex: &str) -> String {
    let hex = hex.trim_start_matches('#');
    if hex.len() != 6 { return format!("#{}", hex); }
    let r = u8::from_str_radix(&hex[0..2], 16).unwrap_or(0);
    let g = u8::from_str_radix(&hex[2..4], 16).unwrap_or(0);
    let b = u8::from_str_radix(&hex[4..6], 16).unwrap_or(0);
    let r = ((r as u32 * 6 / 10) + 30).min(255) as u8;
    let g = ((g as u32 * 6 / 10) + 30).min(255) as u8;
    let b = ((b as u32 * 6 / 10) + 30).min(255) as u8;
    format!("#{:02x}{:02x}{:02x}", r, g, b)
}

fn window_sort_key(win: &Window) -> (u8, u64, u64, u64) {
    if let Some((col, row)) = win.layout.pos_in_scrolling_layout {
        (0, col as u64, row as u64, win.id)
    } else { (1, 0, 0, win.id) }
}
