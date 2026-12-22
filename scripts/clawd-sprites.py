#!/usr/bin/env python3
"""Pack Clawd Quest frames from the locally installed Claude Desktop.

Format reference: Guilhermerisu/island (MIT), scripts clawd.py and appasar.py.
"""

import argparse
import json
import os
from pathlib import Path
import re
import struct
import sys
import tempfile
import zlib


ANIMATIONS = (
    "BreakDancing", "Confetti", "CrabWalking", "DancingHappy", "Desktop",
    "Disappointed", "Dizzy", "Excited", "Facepalm", "Hula", "Jumping",
    "JumpingHappy", "Laptop", "Lightbulb", "LookingAround",
    "LookingAroundEyesOnly", "Meditating", "Pointing", "Running", "Spark",
    "Swaying", "Thinking", "Turning", "Walking", "Waving",
)
APP_DIRS = (
    "/usr/lib/claude-desktop", "~/.local/opt/claude-desktop/usr/lib/claude-desktop",
    "/opt/Claude", "/opt/claude-desktop", "/usr/lib/claude", "/opt/claude",
)
ENGINE = re.compile(r"clawdQuestEngine-[A-Za-z0-9_-]{1,80}\.js")
PNG = b"\x89PNG\r\n\x1a\n"
METADATA = b"clawd\0"
COLS = 64


def engine_entry(archive):
    size = os.fstat(archive.fileno()).st_size
    marker, header_size, _, json_size = struct.unpack("<IIII", archive.read(16))
    base = 8 + header_size
    if not (marker == 4 and 0 < json_size <= 32 * 1024**2 and 16 + json_size <= base <= size):
        raise ValueError("invalid ASAR header")
    root = json.loads(archive.read(json_size))
    renderers = root["files"][".vite"]["files"]["renderer"]["files"]
    for renderer in renderers.values():
        assets = renderer.get("files", {}).get("assets", {}).get("files", {})
        for name, entry in assets.items():
            if not ENGINE.fullmatch(name) or "offset" not in entry:
                continue
            offset, length = int(entry["offset"]), entry["size"]
            if not (type(length) is int and 0 < length <= 4 * 1024**2
                    and 0 <= offset <= size - base - length):
                raise ValueError("invalid Clawd engine location")
            return Path(name).stem, base + offset, length
    raise ValueError("Clawd Quest engine not found")


def parse_sprites(source):
    sprites = {}
    for name in ANIMATIONS:
        match = re.search(r"(?:\{|,)" + name + r":(\{[^{}]*\})", source)
        if not match:
            raise ValueError(f"animation missing: {name}")
        literal = re.sub(r'"([^"\\]*)"\.split\("([^"\\])"\)',
                         lambda m: json.dumps(m[1].split(m[2])), match[1])
        literal = re.sub(r"([{,])([A-Za-z][A-Za-z0-9_]*):", r'\1"\2":', literal)
        sprite = json.loads(re.sub(r"!([01])\b",
                                   lambda m: "true" if m[1] == "0" else "false", literal))
        width, height, palette = (sprite[key] for key in ("w", "h", "palette"))
        box, base, deltas = (sprite[key] for key in ("a0", "base", "deltas"))
        if not (type(width) is int and type(height) is int
                and 24 <= width <= 48 and 16 <= height <= 48 and sprite["fps"] == 12
                and isinstance(box, list) and len(box) == 4 and all(type(v) is int for v in box)
                and 0 <= box[0] <= width - box[2] and 0 <= box[1] <= height - box[3]
                and 1 <= box[2] <= 24 and box[3] == 16
                and isinstance(palette, list) and 1 <= len(palette) <= 36
                and all(re.fullmatch(r"#[0-9a-fA-F]{6}", color) for color in palette)
                and isinstance(base, str) and len(base) == width * height
                and isinstance(deltas, list) and 1 <= len(deltas) < 192):
            raise ValueError(f"invalid sprite dimensions or metadata: {name}")
        sprites[name] = sprite
    return sprites


def decode(sprite):
    palette = [bytes.fromhex(color[1:]) + b"\xff" for color in sprite["palette"]]
    colors = {digit: color for digit, color in zip("0123456789abcdefghijklmnopqrstuvwxyz", palette)}
    colors["."] = b"\0" * 4
    frame = [colors[digit] for digit in sprite["base"]]
    yield frame
    for delta in sprite["deltas"]:
        if not isinstance(delta, str) or len(delta) > 5 * len(frame):
            raise ValueError("invalid sprite delta")
        frame = frame.copy()
        if delta:
            for change in delta.split(","):
                if not re.fullmatch(r"[0-9a-z]{1,3}[0-9a-z.]", change):
                    raise ValueError("invalid sprite pixel")
                index = int(change[:-1], 36)
                if index >= len(frame):
                    raise ValueError("sprite pixel is outside its frame")
                frame[index] = colors[change[-1]]
        yield frame


def fitted(name, frame, width, foot):
    pixels = [(i % width, i // width, color) for i, color in enumerate(frame) if color[3]]
    if not pixels:
        return pixels
    top, bottom = min(y for x, y, c in pixels), max(y for x, y, c in pixels)
    down = foot - 30 - top
    if down <= 0:
        return pixels
    if bottom + down < foot:
        return [(x, y + down, c) for x, y, c in pixels]
    if name == "Lightbulb":
        # Close the gap below the bulb by one or two pixels on its highest frames.
        body = {bytes.fromhex(color) for color in ("141413ff", "be684dff", "d97757ff")}
        return [(x, y if c in body else y + down, c) for x, y, c in pixels]
    if name == "Spark":
        cut = foot - 30
        kept = [(x, y, c) for x, y, c in pixels if y >= cut]
        occupied = {(x, y) for x, y, c in kept}
        for x, y, color in pixels:
            if y < cut:
                y = cut
                while (x, y) in occupied:
                    y += 1
                if y < foot:
                    kept.append((x, y, color))
                    occupied.add((x, y))
        return kept
    return pixels


def chunk(kind, data):
    payload = kind + data
    return struct.pack(">I", len(data)) + payload + struct.pack(">I", zlib.crc32(payload))


def make_sheet(sprites):
    left = max(s["a0"][0] for s in sprites.values())
    top = max(s["a0"][1] + 16 for s in sprites.values())
    cell_w = left + max(s["w"] - s["a0"][0] for s in sprites.values())
    cell_h = top + max(s["h"] - s["a0"][1] - 16 for s in sprites.values())
    cols = min(COLS, max(1 + len(s["deltas"]) for s in sprites.values()))
    rows, packs = [], 0
    for name, sprite in sprites.items():
        count = 1 + len(sprite["deltas"])
        rows.append(dict(name=name, frames=count, row=packs,
                         left=-sprite["a0"][0], right=sprite["w"] - sprite["a0"][0]))
        packs += (count + cols - 1) // cols
    width, height = cols * cell_w, packs * cell_h
    if width > 4096 or height > 4096:
        raise ValueError("Clawd sheet exceeds the texture size limit")
    stride = 1 + width * 4
    raster = bytearray(stride * height)
    for row in rows:
        name = row["name"]
        sprite = sprites[name]
        ax, ay = sprite["a0"][:2]
        for col, frame in enumerate(decode(sprite)):
            x0 = (col % cols) * cell_w + left - ax
            y0 = (row["row"] + col // cols) * cell_h + top - ay - 16
            for x, y, color in fitted(name, frame, sprite["w"], ay + 16):
                start = (y0 + y) * stride + 1 + (x0 + x) * 4
                raster[start:start + 4] = color
    meta = dict(cellW=cell_w, cellH=cell_h, cols=cols, rows=rows, anchor=[left, top])
    header = struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0)
    image = (PNG + chunk(b"IHDR", header) + chunk(b"tEXt", METADATA + json.dumps(meta).encode())
             + chunk(b"IDAT", zlib.compress(raster)) + chunk(b"IEND", b""))
    return meta, image


def cache_metadata(target):
    try:
        with target.open("rb") as image:
            if image.read(8) != PNG:
                return None
            image.seek(33)  # Signature and IHDR.
            length, kind = struct.unpack(">I4s", image.read(8))
            if kind != b"tEXt" or length > 8192:
                return None
            data = image.read(length)
            crc, = struct.unpack(">I", image.read(4))
            if data.startswith(METADATA) and crc == zlib.crc32(kind + data):
                return json.loads(data[len(METADATA):])
    except (OSError, ValueError, struct.error):
        pass
    return None


def extract(path):
    with path.open("rb") as archive:
        engine, start, length = engine_entry(archive)
        cache = Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache")
        target = cache / "quickshell-waybar" / "clawd" / f"{engine}-2.png"
        meta = cache_metadata(target)
        if meta is None:
            archive.seek(start)
            meta, image = make_sheet(parse_sprites(archive.read(length).decode("utf-8")))
            target.parent.mkdir(parents=True, mode=0o700, exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=target.parent, delete=False) as partial:
                temp = Path(partial.name)
                try:
                    partial.write(image)
                    partial.close()
                    temp.replace(target)
                finally:
                    temp.unlink(missing_ok=True)
    return dict(source=target.resolve().as_uri(), **meta)


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--archive", type=Path, help="read this app.asar")
    args = cli.parse_args()
    paths = [args.archive] if args.archive else [
        Path(root).expanduser() / "resources" / "app.asar" for root in APP_DIRS
    ]
    errors = []
    for path in paths:
        if not path.is_file():
            continue
        try:
            print(json.dumps(extract(path), separators=(",", ":")))
            return
        except (OSError, ValueError, KeyError, TypeError, AttributeError,
                RecursionError, struct.error) as error:
            errors.append(f"{path}: {error}")
    print("clawd-sprites: " + ("; ".join(errors) or "Claude Desktop app.asar not found"),
          file=sys.stderr)


if __name__ == "__main__":
    main()
