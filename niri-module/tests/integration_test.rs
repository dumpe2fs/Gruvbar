use std::io::{BufRead, BufReader, Write};
use std::process::{Command, Stdio};
use std::sync::mpsc;
use std::thread;
use std::time::Duration;

#[test]
fn test_daemon_lifecycle_and_protocol() {
    let exe = env!("CARGO_BIN_EXE_niri-module");

    let mut child = Command::new(exe)
        .stdin(Stdio::piped())
        .stdout(Stdio::piped())
        .stderr(Stdio::piped())
        .spawn()
        .expect("Failed to start niri-module");

    let mut stdin = child.stdin.take().expect("Failed to open stdin");
    let stdout = child.stdout.take().expect("Failed to open stdout");

    // Channel to receive lines from background reader thread
    let (tx, rx) = mpsc::channel();
    let reader_handle = thread::spawn(move || {
        let reader = BufReader::new(stdout);
        for line in reader.lines().map_while(Result::ok) {
            if tx.send(line).is_err() {
                break;
            }
        }
    });

    // 1. Read and validate emitted protocol lines
    let mut received_prefixes = Vec::new();
    let start = std::time::Instant::now();
    while start.elapsed() < Duration::from_secs(3) {
        if let Ok(line) = rx.recv_timeout(Duration::from_millis(500)) {
            // Check protocol format: line must start with valid prefix
            let valid_prefix = ["M:", "B:", "N:", "A:", "S:", "L:", "W:"]
                .iter()
                .any(|p| line.starts_with(p));
            assert!(
                valid_prefix,
                "Received invalid line format from daemon: '{}'",
                line
            );

            let prefix = line[..2].to_string();
            if !received_prefixes.contains(&prefix) {
                received_prefixes.push(prefix);
            }
        }
    }

    assert!(
        !received_prefixes.is_empty(),
        "Daemon did not emit any protocol lines within 3 seconds"
    );

    // 2. Test sending stdin commands to the daemon
    let commands = [
        "switch\n",
        "play\n",
        "prev\n",
        "next\n",
        "random_unknown_command\n",
        "\n",
    ];
    for cmd in commands {
        assert!(
            stdin.write_all(cmd.as_bytes()).is_ok(),
            "Failed to write command to daemon stdin"
        );
        assert!(stdin.flush().is_ok(), "Failed to flush stdin");
    }

    // Allow daemon to process commands without panicking
    thread::sleep(Duration::from_millis(300));

    // Verify child is still alive after processing commands
    assert!(
        child.try_wait().unwrap().is_none(),
        "Daemon unexpectedly exited after receiving stdin commands"
    );

    // 3. Test clean shutdown on stdin EOF (closing stdin pipe)
    drop(stdin);

    // Child must exit cleanly with status code 0 within 3 seconds
    let shutdown_start = std::time::Instant::now();
    let mut exited = false;
    while shutdown_start.elapsed() < Duration::from_secs(3) {
        if let Some(status) = child.try_wait().unwrap() {
            assert!(
                status.success(),
                "Daemon exited with non-zero exit status: {:?}",
                status
            );
            exited = true;
            break;
        }
        thread::sleep(Duration::from_millis(100));
    }

    if !exited {
        let _ = child.kill();
        panic!("Daemon failed to terminate cleanly within 3 seconds after stdin EOF");
    }

    let _ = reader_handle.join();
}
