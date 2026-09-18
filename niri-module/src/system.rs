use crate::protocol::Event;
use std::fs;
use std::path::Path;
use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;

pub fn parse_meminfo_content(content: &str) -> Option<u64> {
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

pub fn get_mem_usage() -> Option<u64> {
    let content = fs::read_to_string("/proc/meminfo").ok()?;
    parse_meminfo_content(&content)
}

pub fn read_battery_info(base: &Path) -> Option<(u8, String)> {
    let capacity: u8 = fs::read_to_string(base.join("capacity"))
        .ok()
        .and_then(|s| s.trim().parse().ok())?;
    let status = fs::read_to_string(base.join("status"))
        .ok()
        .map(|s| s.trim().to_string())
        .unwrap_or_else(|| "Unknown".into());
    Some((capacity, status))
}

pub fn get_battery() -> Option<(u8, String)> {
    let ps_path = Path::new("/sys/class/power_supply");
    let entries = fs::read_dir(ps_path).ok()?;
    for entry in entries.flatten() {
        let name = entry.file_name();
        let name_str = name.to_string_lossy();
        if !name_str.starts_with("BAT") {
            continue;
        }
        if let Some(info) = read_battery_info(&entry.path()) {
            return Some(info);
        }
    }
    None
}

pub fn spawn_memory_monitor(tx: Sender<Event>, interval_secs: u64) -> thread::JoinHandle<()> {
    thread::spawn(move || loop {
        if let Some(usage) = get_mem_usage() {
            if tx.send(Event::Memory(usage)).is_err() {
                break;
            }
        }
        thread::sleep(Duration::from_secs(interval_secs));
    })
}

pub fn spawn_battery_monitor(tx: Sender<Event>, interval_secs: u64) -> thread::JoinHandle<()> {
    thread::spawn(move || loop {
        if let Some((capacity, status)) = get_battery() {
            if tx.send(Event::Battery { capacity, status }).is_err() {
                break;
            }
        }
        thread::sleep(Duration::from_secs(interval_secs));
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_parse_meminfo_valid() {
        let sample = "MemTotal:       16384000 kB\nMemFree:         2048000 kB\nMemAvailable:    8192000 kB\nBuffers:          500000 kB\n";
        let usage = parse_meminfo_content(sample);
        assert_eq!(usage, Some(50));
    }

    #[test]
    fn test_parse_meminfo_full() {
        let sample = "MemTotal:       10000000 kB\nMemAvailable:          0 kB\n";
        let usage = parse_meminfo_content(sample);
        assert_eq!(usage, Some(100));
    }

    #[test]
    fn test_parse_meminfo_empty_or_malformed() {
        assert_eq!(parse_meminfo_content(""), None);
        assert_eq!(parse_meminfo_content("MemTotal: 0 kB\nMemAvailable: 0 kB\n"), None);
        assert_eq!(parse_meminfo_content("Random text without markers"), None);
    }
}
