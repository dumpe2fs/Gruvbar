# PRD: Refactoring & Hardening `niri-module`

## Metadata
- **Date:** 2026-09-18
- **Slug:** `niri-module-refactor`
- **Source Specification:** [`.omagy/specs/deep-interview-niri-module-refactor.md`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/.omagy/specs/deep-interview-niri-module-refactor.md)
- **Status:** Approved for Implementation

---

## Requirements Summary
The `niri-module` daemon acts as the core event and metrics aggregator for `quickshell-waybar`. It currently suffers from:
1. Frequent process spawning overhead (`nmcli` fork/exec every 30s, `wpctl` on audio signals).
2. Fragile lifecycle management (unhandled exit of `niri msg -j event-stream` or `pactl subscribe` kills or freezes the daemon).
3. Concurrent, uncoordinated stdout writes across threads resulting in potential line interleaving and protocol corruption.

This refactor transforms `niri-module` into a robust, modular, event-driven Rust service with synchronized stdout emission, native NetworkManager D-Bus integration, automatic reconnect loops, unit testing, and full backward compatibility with [`core/NiriService.qml`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/core/NiriService.qml).

---

## Scope & Boundaries

### Selected Implementation Choice
- **Architecture:** Modular Rust service organized under [`niri-module/src/`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/niri-module/src/):
  - `protocol.rs`: Data types (`Event`), message formatting, and unit tests.
  - `output.rs`: Centralized stdout worker thread consuming from `std::sync::mpsc::Receiver<Event>`.
  - `network.rs`: Native D-Bus monitoring via `zbus` for NetworkManager with graceful fallback.
  - `audio.rs`: Fault-tolerant `pactl subscribe` listener with reconnection backoff.
  - `system.rs`: Low-overhead `/proc/meminfo` and `/sys/class/power_supply` monitors.
  - `spotify.rs`: MPRIS property watcher routing events through the channel.
  - `niri.rs`: Resilient `niri msg -j event-stream` consumer with automatic reconnection loops.
  - `main.rs`: Top-level thread supervisor and stdin command dispatcher.

### Scope Boundaries & Non-Goals
- **Non-Goal (Visuals):** Zero changes to QML UI styling, colors, fonts, or layouts in [`modules/`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/modules/) or [`styles/`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/styles/).
- **Non-Goal (Protocol):** The stdout line prefix protocol must remain strictly identical:
  - `M:<percentage>`
  - `B:<capacity>|<status>`
  - `N:<status>|<device>|<connection_name>`
  - `A:<volume>|<muted>`
  - `S:<status>|<metadata>|<art_url>`
  - `L:<layout_name>`
  - `W:<window_title_or_app_id>`
- **Non-Goal (Heavy Runtimes):** No Tokio, async-std, or heavy async ecosystems. Standard library threading, `std::sync::mpsc`, and blocking `zbus` fulfill all concurrency and IPC needs.

---

## Acceptance Criteria
- [ ] **AC-1 (Compilation):** `cargo build --release` in `niri-module/` completes with 0 errors and 0 warnings.
- [ ] **AC-2 (Clippy Cleanliness):** `cargo clippy -- -D warnings` passes cleanly.
- [ ] **AC-3 (Unit Tests):** `cargo test` runs and passes all unit tests for protocol serialization, memory calculation, and layout name formatting.
- [ ] **AC-4 (Stdout Synchronization):** All background monitors emit events solely through an `mpsc::Sender<Event>`. Lines are written atomically to stdout with `\n` and flushed, eliminating race conditions.
- [ ] **AC-5 (Native Network Monitoring):** Replaces recurring `nmcli` fork/exec with D-Bus calls via `zbus` on `org.freedesktop.NetworkManager`. If D-Bus is temporarily unreachable, reports `disconnected` and retries without crashing.
- [ ] **AC-6 (Stream Reconnection):** When `niri msg -j event-stream` or `pactl subscribe` subprocesses terminate or exit, reconnect loops re-establish the streams after exponential backoff.
- [ ] **AC-7 (Backward Compatibility):** [`core/NiriService.qml`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/core/NiriService.qml) continues to parse all data lines without any code changes.

---

## Implementation Steps

### Phase 1: Foundation & Protocol Module
- **Step 1.1:** Create `niri-module/src/protocol.rs` declaring `enum Event` for all 7 metrics/events, implementing strict format strings matching existing QML expectations.
- **Step 1.2:** Add unit tests in `protocol.rs` verifying exact output formatting for edge cases (empty strings, layout name normalizations, mute boolean as `1`/`0`).
- **Step 1.3:** Create `niri-module/src/output.rs` implementing the central writer thread consuming `Receiver<Event>` and atomically flushing stdout.

### Phase 2: System & Network Subsystems
- **Step 2.1:** Create `niri-module/src/system.rs` extracting memory and battery parsing into pure, testable functions with unit tests for `/proc/meminfo` calculation.
- **Step 2.2:** Create `niri-module/src/network.rs` using `zbus::blocking` to query active connections from `org.freedesktop.NetworkManager`, eliminating the 30s `nmcli` fork/exec loop.

### Phase 3: Audio & Niri Event Resilience
- **Step 3.1:** Create `niri-module/src/audio.rs` wrapping `pactl subscribe` in an automatic restart loop with backoff.
- **Step 3.2:** Create `niri-module/src/niri.rs` wrapping `niri msg -j event-stream` in a supervisor loop with backoff and window/layout cache management.
- **Step 3.3:** Move Spotify MPRIS handling to `niri-module/src/spotify.rs`, routing state changes through the `mpsc::Sender<Event>`.

### Phase 4: Integration & Verification
- **Step 4.1:** Update `niri-module/src/main.rs` to wire together all modules, thread spawns, and stdin listener.
- **Step 4.2:** Run `cargo check`, `cargo test`, and `cargo clippy -- -D warnings`.
- **Step 4.3:** Build release binary with `cargo build --release` and verify live stdout output format against `NiriService.qml`.

---

## Risks and Mitigations
| Risk | Impact | Mitigation |
| :--- | :--- | :--- |
| **NetworkManager D-Bus property changes differences** | Network status might not update instantly if signal is missed | Initial state query on thread launch + signal listener or bounded poll fallback (e.g. 30s D-Bus query) |
| **Subprocess death causing high-CPU retry loop** | Daemon eats 100% CPU restarting failing subprocess | Enforce exponential backoff sleep (min 1s, max 30s) on every failed connection attempt |
| **Stdout buffer deadlocks** | Output thread hangs if stdout pipe is closed by Quickshell | Writer checks for broken pipe (`io::ErrorKind::BrokenPipe`) and exits gracefully |

---

## Execution Handoff
- /omagy:team 3:implementer "Refactor and harden niri-module according to .omagy/plans/prd-20260918T180619Z-niri-module-refactor.md"
- /omagy:ralph "Refactor and harden niri-module according to .omagy/plans/prd-20260918T180619Z-niri-module-refactor.md"

