"""Exercise the real daemon through a local niri IPC server.

Run: python3 tests/ipc_delivery.py [path/to/binary]
Compare: python3 tests/ipc_delivery.py path/to/new --baseline path/to/old
Latency is event send -> JSON read from the daemon's stdout (the QML boundary).
"""
import argparse
import copy
import json
import os
from pathlib import Path
import queue
import socket
import statistics
import subprocess
import tempfile
import threading
import time


def workspace(id, focused=False):
    return dict(id=id, idx=id, name=f"ws{id}", output="test-output",
                is_urgent=False, is_active=focused, is_focused=focused,
                active_window_id=id)


def window(id, app):
    return dict(id=id, title=app, app_id=app, pid=None, workspace_id=id,
                is_focused=id == 1, is_floating=False, is_urgent=False,
                focus_timestamp=None, layout=dict(pos_in_scrolling_layout=[1, 1],
                tile_size=[100., 100.], window_size=[100, 100],
                tile_pos_in_workspace_view=None, window_offset_in_tile=[0., 0.]))


class Server:
    def __init__(self, path, delay):
        self.workspaces = [workspace(1, True), workspace(2)]
        self.windows = [window(1, "firefox"), window(2, "spotify")]
        self.requests = []
        self.connections = []
        self.delay = delay
        self.lock = threading.Lock()
        self.ready = threading.Event()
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
            request = json.loads(conn.makefile("rb").readline())
            with self.lock:
                self.requests.append(request)
            if request == "EventStream":
                self.stream = conn
                self.send({"Ok": "Handled"})
                self.send({"WorkspacesChanged": {"workspaces": self.workspaces}})
                self.send({"WindowsChanged": {"windows": self.windows}})
                self.ready.set()
                return
            time.sleep(self.delay)
            with self.lock:
                values = copy.deepcopy(self.workspaces if request == "Workspaces" else self.windows)
            conn.sendall((json.dumps({"Ok": {request: values}}) + "\n").encode())
            conn.close()
        except (OSError, ValueError):
            return

    def focus(self, id):
        with self.lock:
            for ws in self.workspaces:
                ws["is_focused"] = ws["is_active"] = ws["id"] == id
        self.send({"WorkspaceActivated": {"id": id, "focused": True}})

    def close(self):
        self.listener.close()
        for conn in self.connections:
            conn.close()


def check(binary, delay, baseline=False):
    with tempfile.TemporaryDirectory(prefix="niri-delivery-") as tmp:
        path = str(Path(tmp) / "ipc.sock")
        server = Server(path, delay)
        proc = subprocess.Popen([str(Path(binary).resolve())],
                                env={**os.environ, "NIRI_SOCKET": path},
                                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        outputs = queue.Queue()
        def read():
            for line in proc.stdout:
                outputs.put((time.perf_counter(), json.loads(line)))
        threading.Thread(target=read, daemon=True).start()
        def await_text(fragment, since=0):
            deadline = time.monotonic() + 3
            while time.monotonic() < deadline:
                stamp, output = outputs.get(timeout=max(.001, deadline - time.monotonic()))
                if stamp >= since and fragment in output["text"]:
                    return stamp, output
            raise AssertionError(f"No output containing {fragment!r}")
        try:
            assert server.ready.wait(3), "Event stream was not subscribed"
            await_text("ws1")
            # The old daemon emits startup snapshots multiple times.
            time.sleep(max(.03, delay * 8))
            while not outputs.empty():
                outputs.get_nowait()
            initial_requests = len(server.requests)
            latencies = []
            for i in range(20):
                id = 2 if i % 2 == 0 else 1
                started = time.perf_counter()
                server.focus(id)
                stamp, _ = await_text(f"ws{id}", started)
                latencies.append((stamp - started) * 1000)
            focus_requests = len(server.requests) - initial_requests
            if not baseline:
                assert server.requests == ["EventStream"], server.requests
                # A burst must deliver every activation in order without polling.
                while not outputs.empty():
                    outputs.get_nowait()
                started = time.perf_counter()
                for i in range(80):
                    server.focus(2 if i % 2 == 0 else 1)
                for i in range(80):
                    _, out = outputs.get(timeout=3)
                    assert f"ws{2 if i % 2 == 0 else 1}" in out["text"], out
                burst_ms = (time.perf_counter() - started) * 1000
                # Active-window deltas were ignored by the old implementation.
                server.send({"WorkspaceActiveWindowChanged": {"workspace_id": 2, "active_window_id": None}})
                _, out = await_text("ws1")
                assert "▌" not in out["text"], out
                # Layout deltas must reorder bars even without a window snapshot.
                extra = window(3, "google-chrome")
                extra["workspace_id"] = 1
                extra["layout"]["pos_in_scrolling_layout"] = [2, 1]
                server.send({"WindowOpenedOrChanged": {"window": extra}})
                _, out = await_text("ws1")
                assert out["text"].index("#ff7139") < out["text"].index("#ea4335"), out
                layout = dict(extra["layout"], pos_in_scrolling_layout=[0, 1])
                server.send({"WindowLayoutsChanged": {"changes": [[3, layout]]}})
                _, out = await_text("ws1")
                assert out["text"].index("#ea4335") < out["text"].index("#ff7139"), out
                # A move updates both workspaces, focus None clears every window.
                extra["workspace_id"] = 2
                server.send({"WindowOpenedOrChanged": {"window": extra}})
                _, out = await_text("ws1")
                assert out["tooltip"] == "ws1: 1 windows\nws2: 2 windows", out
                server.send({"WindowFocusChanged": {"id": None}})
                _, out = await_text("ws1")
                assert "█" not in out["text"], out
                server.send({"WindowClosed": {"id": 3}})
                _, out = await_text("ws1")
                assert "#ea4335" not in out["text"], out
                # An event type this niri-ipc does not know must be skipped, not drop the stream.
                server.send({"SomeFutureEvent": {"x": 1}})
                server.focus(2)
                _, out = await_text("ws2")
                server.focus(1)
                _, out = await_text("ws1")
                assert server.requests == ["EventStream"], server.requests
                # Reconnect must discard prior state and emit fresh snapshots.
                server.stream.shutdown(socket.SHUT_RDWR)
                server.stream.close()
                _, out = await_text("ws1")
                assert "█" in out["text"], out
                assert server.requests == ["EventStream", "EventStream"], server.requests
                print(f"80-event burst: {burst_ms:.2f} ms; delta/reconnect checks passed")
            print(f"{'before' if baseline else 'after'}: RPC delay={delay * 1000:.0f} ms, "
                  f"median={statistics.median(latencies):.3f} ms, max={max(latencies):.3f} ms, "
                  f"extra requests for 20 activations={focus_requests}")
        except BaseException:
            proc.terminate(); print("STDERR:", proc.stderr.read()); raise
        finally:
            proc.terminate()
            proc.wait(timeout=3)
            server.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("binary", nargs="?", default=str(Path(__file__).resolve().parents[1] / "target/release/niri-workspaces"))
    parser.add_argument("--baseline")
    args = parser.parse_args()
    for delay in [0., .01]:
        if args.baseline:
            check(args.baseline, delay, baseline=True)
        check(args.binary, delay)
