mod audio;
mod child;
mod network;
mod niri;
mod output;
mod protocol;
mod spotify;
mod system;

use std::io::{self, BufRead};
use std::process::Command;
use std::sync::mpsc;
use zbus::blocking::Connection;

fn main() {
    let (tx, rx) = mpsc::channel();

    // 1. Output thread: single writer to stdout
    let _output_handle = output::spawn_output_thread(rx);

    // 2. Monitoring threads
    system::spawn_memory_monitor(tx.clone(), 10);
    system::spawn_battery_monitor(tx.clone(), 30);
    network::spawn_network_monitor(tx.clone(), 15);
    audio::spawn_audio_monitor(tx.clone());
    spotify::spawn_spotify_monitor(tx.clone());
    spotify::spawn_spotify_exit_detector(tx.clone());
    niri::spawn_niri_monitor(tx);

    // 3. Stdin commands dispatcher (from Quickshell)
    let dbus_conn = Connection::session().ok();
    let stdin = io::stdin();
    for line in stdin.lock().lines().map_while(Result::ok) {
        match line.trim() {
            "switch" => {
                if let Ok(mut c) = Command::new("niri")
                    .args(["msg", "action", "switch-layout", "next"])
                    .spawn()
                {
                    // reap the child so it does not stay a zombie
                    std::thread::spawn(move || {
                        let _ = c.wait();
                    });
                }
            }
            "prev" => {
                if let Some(ref c) = dbus_conn {
                    spotify::spotify_command(c, "Previous");
                }
            }
            "play" => {
                if let Some(ref c) = dbus_conn {
                    spotify::spotify_command(c, "PlayPause");
                }
            }
            "next" => {
                if let Some(ref c) = dbus_conn {
                    spotify::spotify_command(c, "Next");
                }
            }
            _ => {}
        }
    }

    // When stdin closes (e.g. Quickshell exits), exit process cleanly
    std::process::exit(0);
}
