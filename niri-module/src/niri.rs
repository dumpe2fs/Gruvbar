use crate::protocol::{normalize_layout_name, Event};
use serde::Deserialize;
use std::collections::HashMap;
use std::io::{BufRead, BufReader};
use std::process::{Command, Stdio};
use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;

#[derive(Deserialize, Debug, Clone, PartialEq, Eq)]
pub struct Window {
    pub id: u64,
    pub title: Option<String>,
    pub app_id: Option<String>,
    pub is_focused: bool,
}

impl Window {
    pub fn display_name(&self) -> &str {
        self.title.as_deref().or(self.app_id.as_deref()).unwrap_or("")
    }
}

pub struct NiriState {
    pub cached_names: Vec<String>,
    pub cached_windows: HashMap<u64, Window>,
}

impl Default for NiriState {
    fn default() -> Self {
        Self::new()
    }
}

impl NiriState {
    pub fn new() -> Self {
        Self {
            cached_names: Vec::new(),
            cached_windows: HashMap::new(),
        }
    }

    fn focused_event(&self) -> Event {
        let name = self
            .cached_windows
            .values()
            .find(|w| w.is_focused)
            .map(|w| w.display_name().to_string())
            .unwrap_or_default();
        Event::Window(name)
    }

    pub fn handle_event_line(&mut self, line: &str) -> Vec<Event> {
        let mut events = Vec::new();
        let v: serde_json::Value = match serde_json::from_str(line) {
            Ok(val) => val,
            Err(_) => return events,
        };

        let obj = match v.as_object() {
            Some(o) => o,
            None => return events,
        };

        let event_type = obj.keys().next().map(|s| s.as_str()).unwrap_or("");
        let data = match obj.values().next() {
            Some(d) => d,
            None => return events,
        };

        match event_type {
            "KeyboardLayoutsChanged" => {
                if let Some(kb) = data.get("keyboard_layouts") {
                    if let Ok(names) = serde_json::from_value::<Vec<String>>(
                        kb.get("names").cloned().unwrap_or_default(),
                    ) {
                        self.cached_names = names;
                        if let Some(idx) = kb.get("current_idx").and_then(|idx| idx.as_u64()) {
                            if let Some(name) = self.cached_names.get(idx as usize) {
                                events.push(Event::Layout(normalize_layout_name(name)));
                            }
                        }
                    }
                }
            }
            "KeyboardLayoutSwitched" => {
                if let Some(idx) = data.get("idx").and_then(|idx| idx.as_u64()) {
                    if let Some(name) = self.cached_names.get(idx as usize) {
                        events.push(Event::Layout(normalize_layout_name(name)));
                    }
                }
            }
            "WindowsChanged" => {
                if let Some(windows) = data.get("windows").and_then(|w| w.as_array()) {
                    self.cached_windows.clear();
                    for win_val in windows {
                        if let Ok(win) = serde_json::from_value::<Window>(win_val.clone()) {
                            self.cached_windows.insert(win.id, win);
                        }
                    }
                    // initial/full state: report the focused window (empty when none)
                    events.push(self.focused_event());
                }
            }
            "WindowOpenedOrChanged" => {
                if let Some(win_val) = data.get("window") {
                    if let Ok(win) = serde_json::from_value::<Window>(win_val.clone()) {
                        let was_focused = self
                            .cached_windows
                            .get(&win.id)
                            .is_some_and(|w| w.is_focused);
                        let (id, now_focused) = (win.id, win.is_focused);
                        self.cached_windows.insert(id, win);
                        if now_focused {
                            // only one window can be focused
                            for w in self.cached_windows.values_mut() {
                                w.is_focused = w.id == id;
                            }
                        }
                        if now_focused || was_focused {
                            events.push(self.focused_event());
                        }
                    }
                }
            }
            "WindowClosed" => {
                if let Some(id) = data.get("id").and_then(|id| id.as_u64()) {
                    if let Some(w) = self.cached_windows.remove(&id) {
                        if w.is_focused {
                            events.push(Event::Window(String::new()));
                        }
                    }
                }
            }
            "WindowFocusChanged" => match data.get("id") {
                // id: null -> nothing is focused any more
                Some(serde_json::Value::Null) => {
                    for w in self.cached_windows.values_mut() {
                        w.is_focused = false;
                    }
                    events.push(Event::Window(String::new()));
                }
                Some(v) => {
                    if let Some(id) = v.as_u64() {
                        for w in self.cached_windows.values_mut() {
                            w.is_focused = w.id == id;
                        }
                        if let Some(focused) = self.cached_windows.get(&id) {
                            events.push(Event::Window(focused.display_name().to_string()));
                        }
                    }
                }
                None => {}
            },
            _ => {}
        }

        events
    }
}

pub fn spawn_niri_monitor(tx: Sender<Event>) -> thread::JoinHandle<()> {
    thread::spawn(move || {
        let mut backoff = Duration::from_secs(1);
        let max_backoff = Duration::from_secs(10);
        let mut state = NiriState::new();

        loop {
            let child_res = crate::child::die_with_parent(
                Command::new("niri")
                    .args(["msg", "-j", "event-stream"])
                    .stdout(Stdio::piped()),
            )
            .spawn();

            match child_res {
                Ok(mut child) => {
                    if let Some(stdout) = child.stdout.take() {
                        backoff = Duration::from_secs(1); // Reset backoff on successful stream
                        let reader = BufReader::new(stdout);
                        for line in reader.lines().map_while(Result::ok) {
                            let events = state.handle_event_line(&line);
                            for event in events {
                                if tx.send(event).is_err() {
                                    let _ = child.kill();
                                    return;
                                }
                            }
                        }
                    }
                    let _ = child.wait();
                }
                Err(_) => {
                    // Niri not running or not in PATH
                }
            }

            thread::sleep(backoff);
            backoff = (backoff * 2).min(max_backoff);
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_handle_keyboard_layout_events() {
        let mut state = NiriState::new();

        let initial_kb = r#"{"KeyboardLayoutsChanged":{"keyboard_layouts":{"names":["English (US)","Russian"],"current_idx":0}}}"#;
        let events = state.handle_event_line(initial_kb);
        assert_eq!(events, vec![Event::Layout("EN".to_string())]);

        let switch_kb = r#"{"KeyboardLayoutSwitched":{"idx":1}}"#;
        let events = state.handle_event_line(switch_kb);
        assert_eq!(events, vec![Event::Layout("RU".to_string())]);
    }

    #[test]
    fn test_handle_window_focus_events() {
        let mut state = NiriState::new();

        let win_event = r#"{"WindowOpenedOrChanged":{"window":{"id":1,"title":"Firefox","app_id":"firefox","is_focused":true}}}"#;
        let events = state.handle_event_line(win_event);
        assert_eq!(events, vec![Event::Window("Firefox".to_string())]);

        let win2_event = r#"{"WindowOpenedOrChanged":{"window":{"id":2,"title":null,"app_id":"foot","is_focused":false}}}"#;
        let _ = state.handle_event_line(win2_event);

        let focus_change = r#"{"WindowFocusChanged":{"id":2}}"#;
        let events = state.handle_event_line(focus_change);
        assert_eq!(events, vec![Event::Window("foot".to_string())]);
    }

    #[test]
    fn test_window_initial_close_and_null_focus() {
        let mut state = NiriState::new();

        let initial = r#"{"WindowsChanged":{"windows":[{"id":1,"title":"A","app_id":"a","is_focused":true},{"id":2,"title":"B","app_id":"b","is_focused":false}]}}"#;
        assert_eq!(
            state.handle_event_line(initial),
            vec![Event::Window("A".to_string())]
        );

        // newly focused window must unfocus the old one
        let opened = r#"{"WindowOpenedOrChanged":{"window":{"id":3,"title":"C","app_id":"c","is_focused":true}}}"#;
        assert_eq!(
            state.handle_event_line(opened),
            vec![Event::Window("C".to_string())]
        );
        assert_eq!(state.cached_windows.values().filter(|w| w.is_focused).count(), 1);

        // closing the focused window clears the title; closing another does not
        assert!(state.handle_event_line(r#"{"WindowClosed":{"id":2}}"#).is_empty());
        assert_eq!(
            state.handle_event_line(r#"{"WindowClosed":{"id":3}}"#),
            vec![Event::Window(String::new())]
        );

        let focus = r#"{"WindowFocusChanged":{"id":1}}"#;
        assert_eq!(
            state.handle_event_line(focus),
            vec![Event::Window("A".to_string())]
        );
        assert_eq!(
            state.handle_event_line(r#"{"WindowFocusChanged":{"id":null}}"#),
            vec![Event::Window(String::new())]
        );
        assert!(state.cached_windows.values().all(|w| !w.is_focused));

        // WindowsChanged with no focused window clears the title
        assert_eq!(
            state.handle_event_line(r#"{"WindowsChanged":{"windows":[]}}"#),
            vec![Event::Window(String::new())]
        );
    }

    #[test]
    fn test_fuzz_malformed_and_edge_case_niri_events() {
        let mut state = NiriState::new();

        let garbage_inputs = [
            "",
            "   ",
            "\n",
            "\0",
            "null",
            "true",
            "false",
            "12345",
            "[1, 2, 3]",
            "{",
            "{{{{",
            r#"{"UnexpectedEvent": {}}"#,
            r#"{"KeyboardLayoutsChanged": null}"#,
            r#"{"KeyboardLayoutsChanged": {}}"#,
            r#"{"KeyboardLayoutsChanged": {"keyboard_layouts": null}}"#,
            r#"{"KeyboardLayoutsChanged": {"keyboard_layouts": {"names": [null, 123], "current_idx": 999999}}}"#,
            r#"{"WindowOpenedOrChanged": {"window": {"id": 999999999999999, "title": "🔥 Rust 🦀 測試", "app_id": "terminal_🔥", "is_focused": true}}}"#,
            r#"{"WindowClosed": {"id": 999999999999999}}"#,
            r#"{"WindowFocusChanged": {"id": 123456789}}"#,
            r#"{"WindowsChanged": {"windows": [null, {}, {"id": 5, "title": null, "app_id": null, "is_focused": false}]}}"#,
        ];

        for input in garbage_inputs {
            // Must never panic or crash on any garbage input
            let _ = state.handle_event_line(input);
        }
    }
}
