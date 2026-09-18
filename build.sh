#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "==> Building niri-module..."
cargo build --release --manifest-path "${SCRIPT_DIR}/niri-module/Cargo.toml"

echo "==> Building niri-workspaces-rs..."
cargo build --release --manifest-path "${SCRIPT_DIR}/niri-workspaces-rs/Cargo.toml"

echo "==> Build complete!"
echo "You can now run: quickshell -p ${SCRIPT_DIR}"
