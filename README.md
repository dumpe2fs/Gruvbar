# Gruvbar

> A clean, responsive, and resilient Waybar-style status bar for the [Niri](https://github.com/YaLTeR/niri) Wayland compositor, built with [Quickshell](https://quickshell.org) and event-driven Rust helper daemons. Styled with the Gruvbox Dark Hard aesthetic.

---

## Features

- **Workspaces & App Indicators:** Dynamic workspace indicator with app-specific colors and tmux indicator (powered by `niri-workspaces-rs`).
- **Active Window:** Displays the currently focused window title or application name.
- **Spotify MPRIS:** Displays track metadata, album artwork, and interactive controls (Previous, Play/Pause, Next). Automatically hides while paused or stopped.
- **Clawd:** The Claude Code mascot wanders the bar and plays scenes using sprites cached from the local Claude Desktop installation, with a hand-drawn fallback. Clawd hibernates at home when any Claude usage window displays 0%. Left alone, he lives in a 3–6 minute circle (stroll, work, an idea followed by a reversible visual prank, a burst of energy, sleep, waking up); a lit bulb always means a prank is coming, and he cheers if it works or sulks if it is interrupted. Left-click opens Claude Code in `kitty`, and right-click plays a random scene or prank, or briefly opens Clawd's eyes during hibernation.
- **Claude Limits:** Compact centered badge with remaining Claude subscription quota and progress bars for the 5h / 7d windows, with low-quota colors and click to refresh. Polls every 5 minutes using Claude Code's OAuth token. Hidden until fresh quotas arrive, while the token is missing or expired, and after a failed request (retried after 1 minute); a rate-limited request keeps the last values, and they survive bar reloads.
- **Network Monitor:** Native D-Bus integration with `NetworkManager` (zero process polling overhead; displays Wi-Fi SSID, Ethernet interface, or disconnected state).
- **Audio Control:** Real-time volume and mute tracking via PipeWire / WirePlumber. Left-click to choose the default audio output (speakers, headphones, HDMI, etc.); scrolling adjusts volume.
- **Power Profile:** Choose energy saving, balanced, or performance from a popup menu. The performance option appears when the system supports it.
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
- **Power profiles:** A service implementing `org.freedesktop.UPower.PowerProfiles`. On systems using TLP, install `tlp-pd` instead of `power-profiles-daemon`; TLP alone does not provide this interface.
- **Claude module:** Python 3 (standard library only) and a Claude Code login with a Pro/Max subscription. Reads `$CLAUDE_CONFIG_DIR/.credentials.json` (default: `~/.claude/.credentials.json`).

The Claude module queries the undocumented `https://api.anthropic.com/api/oauth/usage` endpoint, so its format may change without notice. It only reads the token and never refreshes it, so Claude Code's own login is never rotated; after the token expires, the module reappears within 5 seconds of Claude Code renewing it. Its helper can be checked independently with `python3 scripts/claude-limits.py`. The panel runs it with `--watch`; `refresh` on stdin requests an immediate update. Tests: `python3 -B -m unittest discover -s scripts/tests -v`.

---

## Installation & Build

1. Clone the repository into your Quickshell config directory:
   ```bash
   git clone https://github.com/dumpe2fs/Gruvbar.git ~/.config/quickshell/quickshell-waybar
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

The bar uses the top layer to stay above normal windows and let fullscreen
windows cover it. It remains fixed while switching workspaces. Keep its Niri layer rule outside the
backdrop (replace any existing rule that sets this to `true`):

```kdl
layer-rule {
    match namespace="waybar-quickshell"
    place-within-backdrop false
}
```
