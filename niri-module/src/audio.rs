use crate::protocol::Event;
use std::io::{BufRead, BufReader};
use std::process::{Command, Stdio};
use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;

pub fn parse_volume_output(output: &str) -> Option<(i32, bool)> {
    let muted = output.contains("[MUTED]");
    let vol_str = output
        .replace("Volume:", "")
        .replace("[MUTED]", "")
        .trim()
        .to_string();
    let vol_f = vol_str.parse::<f32>().ok()?;
    let vol = (vol_f * 100.0).round() as i32;
    Some((vol, muted))
}

pub fn query_volume() -> Option<(i32, bool)> {
    let out = Command::new("wpctl")
        .args(["get-volume", "@DEFAULT_AUDIO_SINK@"])
        .output()
        .ok()?;
    let s = String::from_utf8_lossy(&out.stdout);
    parse_volume_output(&s)
}

pub fn spawn_audio_monitor(tx: Sender<Event>) -> thread::JoinHandle<()> {
    thread::spawn(move || {
        let mut backoff = Duration::from_secs(1);
        let max_backoff = Duration::from_secs(10);

        loop {
            // Initial read
            if let Some((volume, muted)) = query_volume() {
                if tx.send(Event::Audio { volume, muted }).is_err() {
                    break;
                }
            }

            let child_res = crate::child::die_with_parent(
                Command::new("pactl")
                    .args(["subscribe"])
                    .stdout(Stdio::piped()),
            )
            .spawn();

            match child_res {
                Ok(mut child) => {
                    if let Some(stdout) = child.stdout.take() {
                        backoff = Duration::from_secs(1); // Reset backoff on successful connection
                        let reader = BufReader::new(stdout);
                        for line in reader.lines().map_while(Result::ok) {
                            if line.contains("sink") {
                                if let Some((volume, muted)) = query_volume() {
                                    if tx.send(Event::Audio { volume, muted }).is_err() {
                                        let _ = child.kill();
                                        return;
                                    }
                                }
                            }
                        }
                    }
                    let _ = child.wait();
                }
                Err(_) => {
                    // pactl could not be spawned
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
    fn test_parse_volume_output_normal() {
        let sample = "Volume: 0.65\n";
        assert_eq!(parse_volume_output(sample), Some((65, false)));
    }

    #[test]
    fn test_parse_volume_output_muted() {
        let sample = "Volume: 0.00 [MUTED]\n";
        assert_eq!(parse_volume_output(sample), Some((0, true)));
    }

    #[test]
    fn test_parse_volume_output_high() {
        let sample = "Volume: 1.20 [MUTED]\n";
        assert_eq!(parse_volume_output(sample), Some((120, true)));
    }

    #[test]
    fn test_parse_volume_output_invalid() {
        assert_eq!(parse_volume_output("Not audio output"), None);
    }
}
