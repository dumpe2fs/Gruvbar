"""Check event delivery from a fake niri IPC server through the daemon's stdout."""

import argparse
import json
import os
from pathlib import Path
import queue
import socket
import statistics
import subprocess
import sys
import tempfile
import threading
import time


FIRST = 2**53
SECOND = FIRST + 1
EXTRA = 2**64 - 1


def workspace(id, idx, focused=False, active=None, name=None):
    return dict(id=id, idx=idx, name=name, output="test-output", is_urgent=False,
                is_active=focused, is_focused=focused, active_window_id=active)


def window(id, workspace_id, app, column=1, pid=None):
    return dict(id=id, title=app, app_id=app, pid=pid, workspace_id=workspace_id,
                is_focused=id == FIRST, is_floating=False, is_urgent=False,
                focus_timestamp=None, layout=dict(pos_in_scrolling_layout=[column, 1],
                tile_size=[100., 100.], window_size=[100, 100],
                tile_pos_in_workspace_view=None, window_offset_in_tile=[0., 0.]))


def mark(id, color, tmux=False):
    return dict(id=str(id), color=color, tmux=tmux)


def row(id, idx, windows, focused=False, active=None, name=""):
    return dict(id=str(id), idx=idx, windows=windows, focused=focused, name=name,
                active_window_id=None if active is None else str(active))


class Server:
    def __init__(self, path, delay):
        self.workspaces = [
            workspace(SECOND, 2, active=SECOND, name="music"),
            workspace(3, 12),
            workspace(FIRST, 1, True, FIRST),
        ]
        self.windows = [window(SECOND, SECOND, "spotify"), window(FIRST, FIRST, "firefox")]
        self.requests = []
        self.connections = []
        self.delay = delay
        self.stream = None
        self.listener = socket.socket(socket.AF_UNIX)
        self.listener.bind(path)
        self.listener.listen()
        threading.Thread(target=self.accept, daemon=True).start()

    def accept(self):
        while True:
            try:
                conn, _ = self.listener.accept()
            except OSError:
                return
            self.connections.append(conn)
            threading.Thread(target=self.handle, args=(conn,), daemon=True).start()

    def send(self, value):
        self.stream.sendall((json.dumps(value) + "\n").encode())

    def handle(self, conn):
        try:
            with conn.makefile("rb") as reader:
                request = json.loads(reader.readline())
            self.requests.append(request)
            if request == "EventStream":
                self.stream = conn
                self.send({"Ok": "Handled"})
                self.send({"WorkspacesChanged": {"workspaces": self.workspaces}})
                self.send({"WindowsChanged": {"windows": self.windows}})
                return
            time.sleep(self.delay)
            values = self.workspaces if request == "Workspaces" else self.windows
            conn.sendall((json.dumps({"Ok": {request: values}}) + "\n").encode())
            conn.close()
        except (OSError, ValueError):
            return

    def focus(self, id):
        self.send({"WorkspaceActivated": {"id": id, "focused": True}})

    def close(self):
        self.listener.close()
        for conn in self.connections:
            conn.close()


def check(binary, delay, target):
    with tempfile.TemporaryDirectory(prefix="ipc-", dir=target) as tmp:
        # A relative socket path stays within sockaddr_un even in a long checkout path.
        server = Server(os.path.relpath(Path(tmp) / "niri.sock"), delay)
        with subprocess.Popen([str(binary)], env={**os.environ, "NIRI_SOCKET": server.listener.getsockname()},
                              stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True) as proc:
            outputs = queue.Queue()

            def read():
                for line in proc.stdout:
                    stamp = time.perf_counter()
                    outputs.put((stamp, json.loads(line)))

            reader = threading.Thread(target=read, daemon=True)
            reader.start()

            firefox = mark(FIRST, "#ff7139")
            spotify = mark(SECOND, "#1DB954")
            chrome = mark(EXTRA, "#ea4335")
            left = row(FIRST, 1, [firefox], True, FIRST)
            right = row(SECOND, 2, [spotify], active=SECOND, name="music")

            def expect(*rows):
                stamp, output = outputs.get(timeout=3)
                assert output == {"workspaces": list(rows)}, output
                return stamp

            def focus(id):
                left["focused"] = id == FIRST
                right["focused"] = id == SECOND
                server.focus(id)

            try:
                expect(left, right)
                latencies = []
                for i in range(20):
                    started = time.perf_counter()
                    focus(SECOND if i % 2 == 0 else FIRST)
                    latencies.append((expect(left, right) - started) * 1000)
                assert server.requests == ["EventStream"], server.requests

                started = time.perf_counter()
                for i in range(80):
                    server.focus(SECOND if i % 2 == 0 else FIRST)
                for i in range(80):
                    left["focused"] = i % 2 != 0
                    right["focused"] = i % 2 == 0
                    expect(left, right)
                burst_ms = (time.perf_counter() - started) * 1000

                # Active-window state and workspace activation can arrive separately.
                server.send({"WorkspaceActiveWindowChanged": {"workspace_id": SECOND, "active_window_id": None}})
                right["active_window_id"] = None
                expect(left, right)
                focus(SECOND)
                expect(left, right)
                server.send({"WorkspaceActiveWindowChanged": {"workspace_id": SECOND, "active_window_id": SECOND}})
                right["active_window_id"] = str(SECOND)
                expect(left, right)

                extra = window(EXTRA, FIRST, "google-chrome", column=2)
                server.send({"WindowOpenedOrChanged": {"window": extra}})
                left["windows"] = [firefox, chrome]
                expect(left, right)
                extra["layout"]["pos_in_scrolling_layout"] = [0, 1]
                server.send({"WindowLayoutsChanged": {"changes": [[EXTRA, extra["layout"]]]}})
                left["windows"] = [chrome, firefox]
                expect(left, right)
                extra["workspace_id"] = SECOND
                server.send({"WindowOpenedOrChanged": {"window": extra}})
                left["windows"], right["windows"] = [firefox], [chrome, spotify]
                expect(left, right)

                with subprocess.Popen(
                    [sys.executable, "-c", "import sys; print('ready', flush=True); sys.stdin.read()", "tmux"],
                    stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True,
                ) as tmux:
                    try:
                        assert tmux.stdout.readline().strip() == "ready"
                        extra.update(app_id="Alacritty", title="codex", pid=os.getpid())
                        server.send({"WindowOpenedOrChanged": {"window": extra}})
                        right["windows"] = [mark(EXTRA, "#56b6c2", True), spotify]
                        expect(left, right)
                        server.send({"WindowOpenedOrChanged": {"window": extra}})
                        server.send({"WindowFocusChanged": {"id": None}})
                        server.send({"SomeFutureEvent": {"x": 1}})
                        # Neither an unchanged status nor raw window focus gets a line.
                        server.focus(3)
                        left["focused"] = right["focused"] = False
                        empty = row(3, 12, [], True)
                        expect(left, right, empty)
                        server.send({"WindowClosed": {"id": EXTRA}})
                        right["windows"] = [spotify]
                        expect(left, right, empty)
                    finally:
                        tmux.stdin.close()

                # A workspace snapshot changes the name, index and list together.
                server.send({"WorkspacesChanged": {"workspaces": [
                    workspace(SECOND, 1, active=SECOND, name="music & radio"),
                    workspace(FIRST, 2, True, FIRST),
                ]}})
                left.update(idx=2, focused=True)
                right.update(idx=1, name="music & radio")
                expect(right, left)

                # Reconnect with a different snapshot to expose any stale cached rows.
                server.workspaces = [workspace(EXTRA, 5, True, name="fresh")]
                server.windows = []
                server.stream.shutdown(socket.SHUT_RDWR)
                server.stream.close()
                expect(row(EXTRA, 5, [], True, name="fresh"))
                assert server.requests == ["EventStream", "EventStream"], server.requests
                print(f"RPC delay {delay * 1000:.0f} ms: median {statistics.median(latencies):.3f} ms, "
                      f"max {max(latencies):.3f} ms, 80-event burst {burst_ms:.2f} ms. "
                      "Ordering, deltas, deduplication and reconnect passed.")
            finally:
                proc.terminate()
                proc.wait(timeout=3)
                reader.join(timeout=1)
                server.close()
                if sys.exc_info()[0] is not None:
                    print(proc.stderr.read(), file=sys.stderr, end="")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    target = Path(__file__).resolve().parents[1] / "target"
    parser.add_argument("binary", nargs="?", type=Path, default=target / "release/niri-workspaces")
    args = parser.parse_args()
    for delay in (0., .01):
        check(args.binary.resolve(), delay, target)
