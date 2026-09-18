# Test Specification: `niri-module` Refactor & Hardening

## Metadata
- **Date:** 2026-09-18
- **Slug:** `niri-module-refactor`
- **Matching PRD:** [`.omagy/plans/prd-20260918T180619Z-niri-module-refactor.md`](file:///home/user/.dotfiles/.config/quickshell/quickshell-waybar/.omagy/plans/prd-20260918T180619Z-niri-module-refactor.md)

---

## Verification Matrix

| Risk | Check | Type | Expected Result |
| :--- | :--- | :--- | :--- |
| **Protocol formatting mismatch with QML** | `cargo test protocol::tests` | Unit | All 7 event variants format exact strings matching QML parser regexes |
| **Memory usage parser bug** | `cargo test system::tests::test_parse_meminfo` | Unit | Returns correct percentage `(total - available) * 100 / total` |
| **Layout name normalization bug** | `cargo test protocol::tests::test_layout_formatting` | Unit | "English (US)" -> "EN", "Russian" -> "RU", 2-letter uppercase fallback |
| **Clippy / style violations & dead code** | `cargo clippy -- -D warnings` | Static | 0 warnings, clean lint pass |
| **Release build failure** | `cargo build --release` in `niri-module/` | Static | Binary `target/release/niri-module` built successfully |
| **Stdout line interleaving / data corruption** | Run release binary piped to validation check | Integration | Output lines strictly conform to regex `^[MBNAESLW]:` without partial chunks |
| **NetworkManager D-Bus failure handling** | Test with simulated missing/unreachable D-Bus service | Unit/Integration | Returns `N:disconnected\|\|` without panicking |
| **Stream crash resilience (niri/pactl)** | Kill child subprocess during execution | Integration | Supervisor catches EOF/exit and enters backoff sleep rather than crashing daemon |

---

## Concrete Verification Steps

### 1. Automated Unit Tests (`cargo test`)
Execute inside `niri-module/`:
```bash
cargo test
```
Must pass 100% of tests:
- `test_format_memory`
- `test_format_battery`
- `test_format_network`
- `test_format_audio`
- `test_format_spotify`
- `test_format_layout`
- `test_format_window`
- `test_mem_calculation`

### 2. Linting & Static Analysis
Execute inside `niri-module/`:
```bash
cargo clippy --all-targets --all-features -- -D warnings
```
Expected output: clean exit code 0 with no warnings.

### 3. Release Compilation
Execute inside `niri-module/`:
```bash
cargo build --release
```
Expected output: generates executable at `niri-module/target/release/niri-module`.

### 4. Output Validation Check
Run the compiled daemon for 5 seconds and check line prefixes:
```bash
timeout 5s ./niri-module/target/release/niri-module | grep -v -E '^[MBNAESLW]:'
```
Expected output: Empty (all emitted lines match the exact protocol specifications).
