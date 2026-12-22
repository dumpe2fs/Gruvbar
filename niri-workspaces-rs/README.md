# niri-workspaces-rs

Event-driven workspace data for the Quickshell bar on [niri](https://github.com/YaLTeR/niri).

The daemon subscribes to one niri event stream, waits for both initial snapshots
and applies subsequent deltas in order. It flushes one JSON object per line on
stdout when the displayed data changes. If the stream closes, it reconnects and
waits for fresh snapshots.

## Output

```json
{"workspaces":[{"id":"9007199254740993","idx":2,"name":"code","focused":true,"active_window_id":"18446744073709551615","windows":[{"id":"18446744073709551615","color":"#56b6c2","tmux":true}]}]}
```

- Workspace IDs, window IDs and non-null `active_window_id` values are decimal
  strings so JavaScript can preserve every bit of the niri `u64` IDs.
- Workspaces are sorted by index and ID. Windows are sorted by scrolling layout
  column and row, then ID. Windows without a layout position come last.
- Empty unfocused workspaces are omitted. Unnamed workspaces have an empty
  `name`. `active_window_id` is `null` when niri has no active window for that
  workspace. During a sequence of deltas it can also reference a window that
  has yet to appear in the list.
- `color` is the original app color. Quickshell applies dimming and animates
  the focus indicator. Terminal app and tmux detection reuse `/proc` results
  for 500 ms. Shared Foot and Kitty PIDs skip descendant-based detection.

## Build and check

Run from this directory.

```sh
cargo build --release --offline
python3 tests/ipc_delivery.py
```

The bar launches `target/release/niri-workspaces`. The IPC test uses a local
fake niri socket and checks initial state, ordering, a burst of 80 activations,
window and workspace deltas, duplicate suppression and reconnects.
Latency is measured from event send to JSON read on stdout.
