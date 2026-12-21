#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Event {
    Memory(u64),
    Battery {
        capacity: u8,
        status: String,
    },
    Network {
        status: String,
        device: String,
        name: String,
    },
    Audio {
        volume: i32,
        muted: bool,
    },
    Spotify {
        status: String,
        meta: String,
        art: String,
    },
    Layout(String),
    Window(String),
}

pub fn normalize_layout_name(name: &str) -> String {
    let lower = name.to_lowercase();
    if lower.contains("english") {
        "EN".to_string()
    } else if lower.contains("russian") {
        "RU".to_string()
    } else {
        let prefix: String = name.chars().take(2).collect();
        if prefix.chars().count() >= 2 {
            prefix.to_uppercase()
        } else {
            name.to_string()
        }
    }
}

/// Make a free-text field safe for the line protocol: `\` -> `\\`, `|` -> `\p`, LF -> `\n`, CR -> `\r`.
/// NiriService.qml reverses this; values without these characters are unchanged.
pub fn escape_field(s: &str) -> String {
    let mut out = String::with_capacity(s.len());
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '|' => out.push_str("\\p"),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            _ => out.push(c),
        }
    }
    out
}

pub fn format_event(event: &Event) -> String {
    match event {
        Event::Memory(usage) => format!("M:{}", usage),
        Event::Battery { capacity, status } => {
            format!("B:{}|{}", capacity, escape_field(status))
        }
        Event::Network {
            status,
            device,
            name,
        } => format!(
            "N:{}|{}|{}",
            escape_field(status),
            escape_field(device),
            escape_field(name)
        ),
        Event::Audio { volume, muted } => {
            format!("A:{}|{}", volume, if *muted { "1" } else { "0" })
        }
        Event::Spotify { status, meta, art } => format!(
            "S:{}|{}|{}",
            escape_field(status),
            escape_field(meta),
            escape_field(art)
        ),
        Event::Layout(layout) => format!("L:{}", escape_field(layout)),
        Event::Window(title) => format!("W:{}", escape_field(title)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_format_memory() {
        assert_eq!(format_event(&Event::Memory(42)), "M:42");
        assert_eq!(format_event(&Event::Memory(0)), "M:0");
    }

    #[test]
    fn test_format_battery() {
        assert_eq!(
            format_event(&Event::Battery {
                capacity: 85,
                status: "Discharging".into()
            }),
            "B:85|Discharging"
        );
        assert_eq!(
            format_event(&Event::Battery {
                capacity: 100,
                status: "Full".into()
            }),
            "B:100|Full"
        );
    }

    #[test]
    fn test_format_network() {
        assert_eq!(
            format_event(&Event::Network {
                status: "wifi".into(),
                device: "wlan0".into(),
                name: "HomeNet".into()
            }),
            "N:wifi|wlan0|HomeNet"
        );
        assert_eq!(
            format_event(&Event::Network {
                status: "disconnected".into(),
                device: "".into(),
                name: "".into()
            }),
            "N:disconnected||"
        );
    }

    #[test]
    fn test_format_audio() {
        assert_eq!(
            format_event(&Event::Audio {
                volume: 65,
                muted: false
            }),
            "A:65|0"
        );
        assert_eq!(
            format_event(&Event::Audio {
                volume: 0,
                muted: true
            }),
            "A:0|1"
        );
    }

    #[test]
    fn test_format_spotify() {
        assert_eq!(
            format_event(&Event::Spotify {
                status: "Playing".into(),
                meta: "Daft Punk - Veridis Quo".into(),
                art: "https://example.com/art.jpg".into()
            }),
            "S:Playing|Daft Punk - Veridis Quo|https://example.com/art.jpg"
        );
        assert_eq!(
            format_event(&Event::Spotify {
                status: "Stopped".into(),
                meta: "Not running".into(),
                art: "".into()
            }),
            "S:Stopped|Not running|"
        );
    }

    #[test]
    fn test_format_layout() {
        assert_eq!(format_event(&Event::Layout("EN".into())), "L:EN");
        assert_eq!(format_event(&Event::Layout("RU".into())), "L:RU");
    }

    #[test]
    fn test_format_window() {
        assert_eq!(
            format_event(&Event::Window("Alacritty - Terminal".into())),
            "W:Alacritty - Terminal"
        );
        assert_eq!(format_event(&Event::Window("".into())), "W:");
    }

    #[test]
    fn test_escape_special_characters() {
        assert_eq!(
            format_event(&Event::Network {
                status: "wifi".into(),
                device: "wlan0".into(),
                name: "Home|5G".into()
            }),
            "N:wifi|wlan0|Home\\p5G"
        );
        assert_eq!(
            format_event(&Event::Window("a\nM:99\r\\b".into())),
            "W:a\\nM:99\\r\\\\b"
        );
        let line = format_event(&Event::Spotify {
            status: "Playing".into(),
            meta: "A | B".into(),
            art: "".into(),
        });
        assert_eq!(line.matches('|').count(), 2);
        assert!(!line.contains('\n'));
    }

    #[test]
    fn test_normalize_layout_name() {
        assert_eq!(normalize_layout_name("English (US)"), "EN");
        assert_eq!(normalize_layout_name("Russian"), "RU");
        assert_eq!(normalize_layout_name("german"), "GE");
        assert_eq!(normalize_layout_name("Українська"), "УК");
        assert_eq!(normalize_layout_name("f"), "f");
    }
}
