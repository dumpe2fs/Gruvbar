use crate::protocol::Event;
use std::collections::HashMap;
use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;
use zbus::blocking::Connection;
use zbus::names::InterfaceName;
use zbus::zvariant::OwnedValue;

pub const SPOTIFY_BUS: &str = "org.mpris.MediaPlayer2.spotify_player";
pub const MPRIS_PATH: &str = "/org/mpris/MediaPlayer2";
pub const PLAYER_IFACE: &str = "org.mpris.MediaPlayer2.Player";

pub fn extract_spotify_state(props: &HashMap<String, OwnedValue>) -> (String, String, String) {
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

pub fn spotify_command(conn: &Connection, method: &str) {
    let _ = conn.call_method(
        Some(SPOTIFY_BUS),
        MPRIS_PATH,
        Some(PLAYER_IFACE),
        method,
        &(),
    );
}

pub fn spawn_spotify_monitor(tx: Sender<Event>) -> thread::JoinHandle<()> {
    thread::spawn(move || loop {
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
                let _ = tx.send(Event::Spotify {
                    status: "Stopped".into(),
                    meta: "Not running".into(),
                    art: "".into(),
                });
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        };

        let iface: InterfaceName = match PLAYER_IFACE.try_into() {
            Ok(i) => i,
            Err(_) => {
                thread::sleep(Duration::from_secs(3));
                continue;
            }
        };

        // Read initial state
        if let Ok(props) = proxy.get_all(iface.clone()) {
            let (status, meta, art) = extract_spotify_state(&props);
            let _ = tx.send(Event::Spotify { status, meta, art });
        } else {
            let _ = tx.send(Event::Spotify {
                status: "Stopped".into(),
                meta: "Not running".into(),
                art: "".into(),
            });
            thread::sleep(Duration::from_secs(3));
            continue;
        }

        // Listen for property changes
        if let Ok(iter) = proxy.receive_properties_changed() {
            for signal in iter {
                if let Ok(args) = signal.args() {
                    if args.interface_name() == PLAYER_IFACE {
                        if let Ok(props) = proxy.get_all(iface.clone()) {
                            let (status, meta, art) = extract_spotify_state(&props);
                            if tx.send(Event::Spotify { status, meta, art }).is_err() {
                                return;
                            }
                        }
                    }
                }
            }
        }

        // Signal iterator ended — spotify likely exited
        let _ = tx.send(Event::Spotify {
            status: "Stopped".into(),
            meta: "Not running".into(),
            art: "".into(),
        });
        thread::sleep(Duration::from_secs(3));
    })
}

pub fn spawn_spotify_exit_detector(tx: Sender<Event>) -> thread::JoinHandle<()> {
    thread::spawn(move || {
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
                        .is_none_or(|o| o.as_str().is_empty());
                    if gone {
                        let _ = tx.send(Event::Spotify {
                            status: "Stopped".into(),
                            meta: "Not running".into(),
                            art: "".into(),
                        });
                    }
                }
            }
        }
    })
}
