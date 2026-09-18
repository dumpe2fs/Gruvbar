# gruvbox-niri-bar

> A clean, responsive, and resilient Waybar-style status bar for the [Niri](https://github.com/YaLTeR/niri) Wayland compositor, built with [Quickshell](https://quickshell.org) and event-driven Rust helper daemons. Styled with the Gruvbox Dark Hard aesthetic.

---

## Features

- **Workspaces & App Indicators:** Dynamic workspace indicator with app-specific colors and tmux indicator (powered by `niri-workspaces-rs`).
- **Active Window:** Displays the currently focused window title or application name.
- **Spotify MPRIS:** Displays playback status, track metadata, album artwork, and includes interactive controls (Previous, Play/Pause, Next).
- **Network Monitor:** Native D-Bus integration with `NetworkManager` (zero process polling overhead; displays Wi-Fi SSID, Ethernet interface, or disconnected state).
- **Audio Control:** Real-time volume and mute tracking via PipeWire / WirePlumber.
- **Keyboard Layout:** Live layout indicator (e.g. `EN`, `RU`) with click-to-switch support via Niri IPC.
- **Memory & Battery:** Lightweight `/proc` and `/sys` readers for RAM consumption and battery levels.
- **Power Menu:** Subtle power icon opening an inline menu for Sleep, Reboot, and Poweroff.

---

## Architecture

- **`core/`**: Root UI layout (`Main.qml`) and `NiriService.qml` singleton managing IPC with backend daemons.
- **`modules/`**: Modular QML components (`Workspaces`, `Clock`, `Battery`, `Power`, `Network`, `Spotify`, `PulseAudio`, `Layout`, `Memory`, `Window`).
- **`niri-module/`**: Event-driven Rust service handling Niri event streams, Spotify MPRIS signals, NetworkManager D-Bus, audio monitoring, and system metrics with thread-safe synchronized stdout communication.
- **`niri-workspaces-rs/`**: Fast Rust helper tracking workspace state, window hierarchies, and terminal processes.
- **`styles/`**: Gruvbox Dark Hard color tokens and typography settings (`Theme.qml`).

---

## Requirements

- **Compositor:** [Niri](https://github.com/YaLTeR/niri)
- **Shell:** [Quickshell](https://quickshell.org)
- **Rust Toolchain:** `cargo` and `rustc` (2021 edition)
- **Font:** JetBrainsMono Nerd Font
- **Audio / Network:** PipeWire (`wpctl`, `pactl`), NetworkManager

---

## Installation & Build

1. Clone the repository into your Quickshell config directory:
   ```bash
   git clone https://github.com/weaknessssss/gruvbox-niri-bar.git ~/.config/quickshell/quickshell-waybar
   cd ~/.config/quickshell/quickshell-waybar
   ```

2. Compile the Rust helper daemons:
   ```bash
   ./build.sh
   ```
   *(Or build each daemon manually with `cargo build --release` inside `niri-module/` and `niri-workspaces-rs/`)*

3. Test run the bar:
   ```bash
   quickshell -p ~/.config/quickshell/quickshell-waybar
   ```

---

## Autostart with Niri

To launch the bar automatically when Niri starts, add the following to your `~/.config/niri/config.kdl`:

```kdl
spawn-at-startup "quickshell" "-p" "/home/YOUR_USERNAME/.config/quickshell/quickshell-waybar"
```

*(Replace `/home/YOUR_USERNAME/...` with your actual path)*
