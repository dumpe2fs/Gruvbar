#!/usr/bin/env python3
"""Read quotas from an existing Codex app-server; never start Codex."""

import argparse
import asyncio
import json
import math
import os
import sys
import time
from pathlib import Path

import aiohttp

REFRESH_INTERVAL = 5 * 60
RECONNECT_INTERVAL = 5
REQUEST_TIMEOUT = 15
UNAVAILABLE = {"ok": False, "error": "Codex limits unavailable."}


def socket_path():
    home = Path(os.environ.get("CODEX_HOME", str(Path.home() / ".codex")))
    return home / "app-server-control" / "app-server-control.sock"


def normalize(result):
    buckets = result.get("rateLimitsByLimitId") or {}
    limits = buckets.get("codex") or result.get("rateLimits") or {}
    windows = []
    for key in ("primary", "secondary"):
        window = limits.get(key)
        if not isinstance(window, dict):
            continue
        used = window.get("usedPercent")
        if isinstance(used, bool) or not isinstance(used, (int, float)) or not math.isfinite(used):
            continue
        minutes = window.get("windowDurationMins")
        if minutes == 300:
            label = "5h"
        elif minutes == 10080:
            label = "7d"
        elif isinstance(minutes, (int, float)) and minutes > 0:
            label = f"{minutes / 60:g}h" if minutes % 60 == 0 else f"{minutes:g}m"
        else:
            label = "Session" if key == "primary" else "Weekly"
        windows.append({
            "label": label,
            "remaining": round(max(0, min(100, 100 - used)), 1),
            "resetsAt": window.get("resetsAt"),
        })
    if not windows:
        raise RuntimeError("No subscription limits available. Sign in with ChatGPT using codex login.")
    return {"ok": True, "windows": windows, "updatedAt": int(time.time())}


def quota_output(result):
    try:
        return normalize(result)
    except (RuntimeError, AttributeError, TypeError, ValueError):
        return UNAVAILABLE


async def session(publish, refresh=None):
    """Publish fresh quotas until disconnected, or once if refresh is None."""
    connector = aiohttp.UnixConnector(path=str(socket_path()))
    timeout = aiohttp.ClientTimeout(total=REQUEST_TIMEOUT)
    async with aiohttp.ClientSession(connector=connector, timeout=timeout) as client:
        async with client.ws_connect("http://localhost/", heartbeat=30) as ws:
            async with asyncio.timeout(REQUEST_TIMEOUT):
                await ws.send_json({"id": 1, "method": "initialize", "params": {
                    "clientInfo": {"name": "gruvbar", "title": "Gruvbar", "version": "1.0.0"}
                }})
                while True:
                    reply = await ws.receive_json()
                    if not isinstance(reply, dict):
                        raise ValueError("Invalid Codex response.")
                    if reply.get("id") == 1:
                        if "error" in reply:
                            raise RuntimeError("Codex initialization failed.")
                        break
                await ws.send_json({"method": "initialized"})

            received = asyncio.Event()

            async def receive():
                async for message in ws:
                    if message.type != aiohttp.WSMsgType.TEXT:
                        raise RuntimeError("Codex socket closed.")
                    data = json.loads(message.data)
                    if not isinstance(data, dict):
                        raise ValueError("Invalid Codex response.")
                    if data.get("id") == 2:
                        # Never expose backend errors or account details in the UI.
                        publish(UNAVAILABLE if "error" in data else quota_output(data.get("result")))
                        received.set()
                    elif data.get("method") == "account/rateLimits/updated":
                        publish(quota_output(data.get("params")))
                raise ConnectionError("Codex socket closed.")

            async def update():
                while True:
                    received.clear()
                    await ws.send_json({"id": 2, "method": "account/rateLimits/read"})
                    await asyncio.wait_for(received.wait(), REQUEST_TIMEOUT)
                    if refresh is None:
                        return
                    try:
                        await asyncio.wait_for(refresh.wait(), REFRESH_INTERVAL)
                    except TimeoutError:
                        pass
                    refresh.clear()

            reader = asyncio.create_task(receive())
            updater = asyncio.create_task(update())
            try:
                done, _ = await asyncio.wait((reader, updater), return_when=asyncio.FIRST_COMPLETED)
                for task in done:
                    task.result()
            finally:
                reader.cancel()
                updater.cancel()
                await asyncio.gather(reader, updater, return_exceptions=True)


async def watch(publish, refresh):
    last_ok = None

    def report(output):
        nonlocal last_ok
        if output["ok"] or last_ok is not False:
            publish(output)
        last_ok = output["ok"]

    while True:
        try:
            if socket_path().is_socket():
                await session(report, refresh)
        except (aiohttp.ClientError, OSError, RuntimeError, ValueError, TypeError, TimeoutError):
            pass
        report(UNAVAILABLE)
        await asyncio.sleep(RECONNECT_INTERVAL)


def emit(output):
    print(json.dumps(output), flush=True)


async def main(watching):
    if not watching:
        try:
            await session(emit)
        except (aiohttp.ClientError, OSError, RuntimeError, ValueError, TypeError, TimeoutError):
            emit(UNAVAILABLE)
        return

    refresh = asyncio.Event()
    loop = asyncio.get_running_loop()
    pending = b""

    def read_stdin():
        nonlocal pending
        chunk = os.read(sys.stdin.fileno(), 4096)
        if not chunk:
            loop.remove_reader(sys.stdin.fileno())
            return
        pending += chunk
        while b"\n" in pending:
            line, pending = pending.split(b"\n", 1)
            if line == b"refresh":
                refresh.set()

    loop.add_reader(sys.stdin.fileno(), read_stdin)
    await watch(emit, refresh)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--watch", action="store_true", help="Watch the socket; accept refresh commands on stdin")
    asyncio.run(main(parser.parse_args().watch))
