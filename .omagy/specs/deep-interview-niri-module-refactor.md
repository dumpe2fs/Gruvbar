# Execution Specification: niri-module Refactor & Hardening

## Metadata
- **Slug:** `niri-module-refactor`
- **Profile:** Standard
- **Total Rounds:** 4
- **Final Ambiguity:** 3.25% (0.0325)
- **Threshold:** 20% (0.20)
- **Context Type:** Brownfield
- **Context Snapshot:** [`.omagy/context/feature-intake-20260918T115451Z.md`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/.omagy/context/feature-intake-20260918T115451Z.md)
- **Prompt-Safe Initial Summary Status:** not_needed

---

## Clarity Breakdown

| Dimension | Initial Score | Final Score | Weight | Weighted Score |
| :--- | :--- | :--- | :--- | :--- |
| **Intent Clarity** | 0.00 | 1.00 | 0.25 | 0.2500 |
| **Outcome Clarity** | 0.00 | 0.95 | 0.20 | 0.1900 |
| **Scope Clarity** | 0.00 | 0.95 | 0.20 | 0.1900 |
| **Constraint Clarity** | 0.00 | 0.95 | 0.15 | 0.1425 |
| **Success Criteria Clarity** | 0.00 | 1.00 | 0.10 | 0.1000 |
| **Context Clarity** | 0.00 | 0.95 | 0.10 | 0.0950 |
| **Total Weighted** | | | | **0.9675** |

**Final Ambiguity:** 1.00 - 0.9675 = **0.0325 (3.25%)** (Target ≤ 20.0%)

---

## Intent
Eliminate daemon crashes, high CPU/process fork overhead, and concurrent stdout line-writing race conditions in [`niri-module`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/niri-module/src/main.rs), turning it into a stable, fault-tolerant, event-driven background service for Quickshell.

---

## Desired Outcome
1. **Thread Synchronization:** All monitoring subsystems (Niri events, Spotify MPRIS, Audio, Network, Battery, Memory) send events into a single `std::sync::mpsc` channel. A dedicated output thread receives messages and writes atomically to `stdout`, preventing interleaved or garbled lines.
2. **Subprocess Elimination:**
   - Replace periodic `Command::new("nmcli")` execution (fork/exec every 30s) with native D-Bus queries / signals to `org.freedesktop.NetworkManager` via `zbus`.
   - Ensure network state degrades gracefully to `N:disconnected||` if NetworkManager is temporarily unreachable.
3. **Fault Tolerance & Reconnect Loops:**
   - If the `niri msg -j event-stream` process or pipe terminates, reconnect automatically with exponential backoff (e.g., 1s, 2s, 5s) without terminating `niri-module`.
   - If `pactl subscribe` terminates, restart it cleanly without crashing.
4. **Code Quality, Lints & Tests:**
   - Modular structure for readability and testability.
   - Comprehensive unit tests covering line formatting, state parsers, and event encoders.
   - Zero warnings on `cargo clippy -- -D warnings`.

---

## Scope Boundaries

### In-Scope
- [`niri-module/src/main.rs`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/niri-module/src/main.rs) and any new internal submodules under `niri-module/src/`.
- [`niri-module/Cargo.toml`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/niri-module/Cargo.toml) (for necessary features or dev-dependencies).
- Unit and integration tests under `niri-module/tests/` or inline `#[cfg(test)]`.

### Out-of-Scope / Non-Goals
- **Visual styling and UI:** No changes to QML styling, colors, fonts, or layouts in [`modules/`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/modules/) or [`styles/`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/styles/).
- **Protocol changes:** The stdout line protocol must remain 100% backward compatible:
  - `M:<percentage>`
  - `B:<capacity>|<status>`
  - `N:<status>|<device>|<connection_name>`
  - `A:<volume>|<muted>` (muted: `1` or `0`)
  - `S:<status>|<metadata>|<art_url>`
  - `L:<layout_name>` (e.g., `EN`, `RU`)
  - `W:<window_title_or_app_id>`
- **No heavy async runtimes:** Do not introduce Tokio or async-std; use standard library threads, channels (`std::sync::mpsc`), and blocking `zbus`.

---

## Decision Boundaries (Omagy Autonomy)
- **Internal Architecture:** Omagy may structure `niri-module` into appropriate files/modules (e.g. `niri.rs`, `network.rs`, `audio.rs`, `mpris.rs`, `system.rs`, `protocol.rs`).
- **Channel Design:** Omagy determines the message enum and buffering strategy for `std::sync::mpsc`.
- **D-Bus Schema:** Omagy decides the exact D-Bus proxy interfaces to call for NetworkManager via `zbus`.
- **Backoff Tuning:** Omagy configures reconnect intervals, max retry attempts, and sleep intervals.

---

## Constraints
- **Language & Toolchain:** Rust 2021 edition, `cargo clippy`, `cargo test`.
- **Environment:** Arch Linux, Wayland, Niri compositor, PipeWire/WirePlumber, NetworkManager.
- **Interface:** Standard I/O communication with Quickshell `Process` component via `core/NiriService.qml`.

---

## Testable Acceptance Criteria
1. **Compilation:** `cargo build --release` in `niri-module/` succeeds with zero errors and zero warnings.
2. **Lint Cleanliness:** `cargo clippy -- -D warnings` passes without warnings.
3. **Automated Tests:** `cargo test` executes and passes all unit tests.
4. **Resilience:** Terminating external dependencies (such as restarting audio or compositor streams) does not panic or exit `niri-module`.
5. **Output Integrity:** All messages printed to stdout adhere strictly to existing prefixes and never interleave or corrupt data parsed by `parseLine()` in `core/NiriService.qml`.

---

## Assumptions Exposed & Verified
- **NetworkManager Availability:** Confirmed active on host via `systemctl is-active NetworkManager`.
- **D-Bus Integration:** `zbus` is already a declared dependency in `Cargo.toml` (`version = "5", features = ["blocking-api"]`).
- **QML Consumption:** Verified against [`core/NiriService.qml`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/core/NiriService.qml).
