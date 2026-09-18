use crate::protocol::{format_event, Event};
use std::io::{self, Write};
use std::sync::mpsc::Receiver;
use std::thread::{self, JoinHandle};

pub fn spawn_output_thread(rx: Receiver<Event>) -> JoinHandle<()> {
    thread::spawn(move || {
        let stdout = io::stdout();
        let mut handle = stdout.lock();

        for event in rx {
            let line = format_event(&event);
            if writeln!(handle, "{}", line).is_err() || handle.flush().is_err() {
                // If stdout is closed (e.g. parent process terminated the pipe), exit cleanly
                break;
            }
        }
    })
}
