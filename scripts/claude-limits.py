#!/usr/bin/env python3
"""Read Claude subscription quotas with Claude Code's OAuth token.

The token is only read, never refreshed: refreshing would rotate Claude Code's
refresh token behind its back. An expired token hides the module until Claude
Code renews it. The usage endpoint is undocumented, so any unexpected response
is reported as unavailable.
"""

import argparse
import http.client
import json
import math
import os
import select
import sys
import time
import urllib.error
import urllib.request
from datetime import datetime
from pathlib import Path

USAGE_URL = "https://api.anthropic.com/api/oauth/usage"
REFRESH_INTERVAL = 5 * 60
TOKEN_INTERVAL = 5
ERROR_INTERVAL = 60
REQUEST_TIMEOUT = 15
CACHE_MAX_AGE = 60 * 60
UNAVAILABLE = {"ok": False, "error": "Claude limits unavailable."}
WINDOWS = (("five_hour", "5h"), ("seven_day", "7d"))


class RateLimited(Exception):
    pass


def credentials_path():
    home = Path(os.environ.get("CLAUDE_CONFIG_DIR", str(Path.home() / ".claude")))
    return home / ".credentials.json"


def access_token():
    """Return a still-valid OAuth token, or None."""
    try:
        oauth = json.loads(credentials_path().read_text())["claudeAiOauth"]
        token = oauth["accessToken"]
        expires_at = oauth.get("expiresAt")
    except (OSError, ValueError, KeyError, TypeError):
        return None
    if not isinstance(token, str) or not token:
        return None
    if isinstance(expires_at, (int, float)) and expires_at / 1000 <= time.time() + 60:
        return None
    return token


def timestamp(value):
    if not isinstance(value, str):
        return None
    try:
        return int(datetime.fromisoformat(value.replace("Z", "+00:00")).timestamp())
    except ValueError:
        return None


def normalize(result):
    windows = []
    for key, label in WINDOWS:
        window = result.get(key)
        if not isinstance(window, dict):
            continue
        used = window.get("utilization")
        if isinstance(used, bool) or not isinstance(used, (int, float)) or not math.isfinite(used):
            continue
        windows.append({
            "label": label,
            "remaining": round(max(0, min(100, 100 - used)), 1),
            "resetsAt": timestamp(window.get("resets_at")),
        })
    if not windows:
        raise ValueError("No subscription limits available.")
    return {"ok": True, "windows": windows, "updatedAt": int(time.time())}


def fetch(token):
    request = urllib.request.Request(USAGE_URL, headers={
        "Authorization": f"Bearer {token}",
        "anthropic-beta": "oauth-2025-04-20",
        "User-Agent": "gruvbar/1.0",
    })
    try:
        with urllib.request.urlopen(request, timeout=REQUEST_TIMEOUT) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        error.close()
        if error.code == 429:
            raise RateLimited() from error
        raise


def read_limits():
    """Return quota output, or None when rate limited (keep showing the last value)."""
    token = access_token()
    if token is None:
        return UNAVAILABLE
    try:
        return normalize(fetch(token))
    except RateLimited:
        return None
    except (OSError, http.client.HTTPException, ValueError, AttributeError, TypeError, OverflowError):
        # Never expose backend errors or account details in the UI.
        return UNAVAILABLE


def cache_path():
    return Path(os.environ.get("XDG_RUNTIME_DIR") or Path.home() / ".cache") / "gruvbar-claude-limits.json"


def read_cache():
    """Return (output, age) of the last good result, or None. It survives bar reloads."""
    try:
        output = json.loads(cache_path().read_text())
        age = time.time() - output["updatedAt"]
    except (OSError, ValueError, KeyError, TypeError):
        return None
    return (output, age) if 0 <= age < CACHE_MAX_AGE else None


def write_cache(output):
    try:
        cache_path().write_text(json.dumps(output))
    except OSError:
        pass  # only costs an extra request after the next reload


def emit(output):
    print(json.dumps(output), flush=True)


class Stdin:
    """Line reader for "refresh" commands; keeps working as a sleep after EOF."""

    def __init__(self):
        self.pending = b""
        self.closed = False

    def wait_for_refresh(self, timeout):
        deadline = time.monotonic() + timeout
        while (remaining := deadline - time.monotonic()) > 0:
            if b"\n" in self.pending:
                line, self.pending = self.pending.split(b"\n", 1)
                if line == b"refresh":
                    return
                continue
            if self.closed:
                time.sleep(remaining)
                return
            readable, _, _ = select.select([sys.stdin], [], [], remaining)
            if not readable:
                return
            chunk = os.read(sys.stdin.fileno(), 4096)
            if chunk:
                self.pending += chunk
            else:
                self.closed = True


def watch():
    last_ok = None
    stdin = Stdin()
    # Every bar reload restarts this script: show the last value and do not repeat a fresh
    # request, or a series of reloads gets rate limited and leaves the bar empty.
    cached = read_cache() if access_token() is not None else None
    if cached:
        output, age = cached
        emit(output)
        last_ok = True
        if age < REFRESH_INTERVAL:
            stdin.wait_for_refresh(REFRESH_INTERVAL - age)
    while True:
        has_token = access_token() is not None
        output = read_limits()
        if output is not None and (output["ok"] or last_ok is not False):
            emit(output)
            last_ok = output["ok"]
            if last_ok:
                write_cache(output)
        if not has_token:
            interval = TOKEN_INTERVAL  # no request is made, so look for a renewed token often
        elif not last_ok:  # nothing on screen, including a rate limit on the very first request
            interval = ERROR_INTERVAL
        else:
            interval = REFRESH_INTERVAL
        stdin.wait_for_refresh(interval)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--watch", action="store_true", help="Poll periodically; accept refresh commands on stdin")
    if parser.parse_args().watch:
        watch()
    else:
        emit(read_limits() or UNAVAILABLE)
