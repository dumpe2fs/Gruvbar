use crate::protocol::Event;
use std::sync::mpsc::Sender;
use std::thread;
use std::time::Duration;
use zbus::blocking::Connection;
use zbus::names::InterfaceName;
use zbus::zvariant::OwnedObjectPath;

const NM_BUS: &str = "org.freedesktop.NetworkManager";
const NM_PATH: &str = "/org/freedesktop/NetworkManager";
const NM_IFACE: &str = "org.freedesktop.NetworkManager";
const NM_ACTIVE_CONN_IFACE: &str = "org.freedesktop.NetworkManager.Connection.Active";
const NM_DEVICE_IFACE: &str = "org.freedesktop.NetworkManager.Device";

pub fn classify_network_type(conn_type: &str) -> &'static str {
    if conn_type.contains("wireless") {
        "wifi"
    } else {
        "ethernet"
    }
}

pub fn get_network_state(conn: &Connection) -> Result<Event, zbus::Error> {
    let proxy = zbus::blocking::fdo::PropertiesProxy::builder(conn)
        .destination(NM_BUS)?
        .path(NM_PATH)?
        .build()?;

    let nm_iface: InterfaceName = NM_IFACE.try_into()?;
    let primary_val = proxy.get(nm_iface, "PrimaryConnection")?;
    let primary_path: OwnedObjectPath = primary_val.try_into()?;
    let path_str = primary_path.as_str();

    if path_str == "/" || path_str.is_empty() {
        return Ok(Event::Network {
            status: "disconnected".into(),
            device: "".into(),
            name: "".into(),
        });
    }

    let active_proxy = zbus::blocking::fdo::PropertiesProxy::builder(conn)
        .destination(NM_BUS)?
        .path(primary_path)?
        .build()?;

    let active_iface: InterfaceName = NM_ACTIVE_CONN_IFACE.try_into()?;
    let id_val = active_proxy.get(active_iface.clone(), "Id")?;
    let name: String = id_val.try_into().unwrap_or_default();

    let type_val = active_proxy.get(active_iface.clone(), "Type")?;
    let conn_type: String = type_val.try_into().unwrap_or_default();
    let status = classify_network_type(&conn_type).to_string();

    let mut device_name = String::new();
    if let Ok(devices_val) = active_proxy.get(active_iface, "Devices") {
        if let Ok(devices) = Vec::<OwnedObjectPath>::try_from(devices_val) {
            if let Some(dev_path) = devices.into_iter().next() {
                if let Ok(dev_proxy) = zbus::blocking::fdo::PropertiesProxy::builder(conn)
                    .destination(NM_BUS)
                    .and_then(|b| b.path(dev_path))
                    .and_then(|b| b.build())
                {
                    if let Ok(dev_iface) = InterfaceName::try_from(NM_DEVICE_IFACE) {
                        if let Ok(iface_val) = dev_proxy.get(dev_iface, "Interface") {
                            device_name = iface_val.try_into().unwrap_or_default();
                        }
                    }
                }
            }
        }
    }

    Ok(Event::Network {
        status,
        device: device_name,
        name,
    })
}

pub fn spawn_network_monitor(tx: Sender<Event>, interval_secs: u64) -> thread::JoinHandle<()> {
    thread::spawn(move || {
        let mut last_event: Option<Event> = None;

        loop {
            let conn_result = Connection::system();
            match conn_result {
                Ok(conn) => {
                    let event = get_network_state(&conn).unwrap_or_else(|_| Event::Network {
                        status: "disconnected".into(),
                        device: "".into(),
                        name: "".into(),
                    });

                    if last_event.as_ref() != Some(&event) {
                        if tx.send(event.clone()).is_err() {
                            break;
                        }
                        last_event = Some(event);
                    }
                }
                Err(_) => {
                    let event = Event::Network {
                        status: "disconnected".into(),
                        device: "".into(),
                        name: "".into(),
                    };
                    if last_event.as_ref() != Some(&event) {
                        if tx.send(event.clone()).is_err() {
                            break;
                        }
                        last_event = Some(event);
                    }
                }
            }

            thread::sleep(Duration::from_secs(interval_secs));
        }
    })
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_classify_network_type() {
        assert_eq!(classify_network_type("802-11-wireless"), "wifi");
        assert_eq!(classify_network_type("wireless"), "wifi");
        assert_eq!(classify_network_type("802-3-ethernet"), "ethernet");
        assert_eq!(classify_network_type("vpn"), "ethernet");
    }
}
