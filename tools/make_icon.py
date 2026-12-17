#!/usr/bin/env python3
"""Draws Parlor's app icon into the asset catalog: one white dot, slightly
above centre on black (DESIGN.md, section 10). Standard library only.

To change it, edit DIAMETER or CENTRE_Y and run:  python3 tools/make_icon.py
"""
import json, math, struct, zlib
from pathlib import Path

SIZE = 1024
DIAMETER = 0.28   # of the icon's width
CENTRE_Y = 0.43   # from the top; 0.5 would be dead centre


def png(diameter=DIAMETER, centre_y=CENTRE_Y, transparent=False):
    r, cx, cy = diameter * SIZE / 2, SIZE / 2, centre_y * SIZE
    channels = 4 if transparent else 3
    blank = bytes(channels) * SIZE
    rows = bytearray()
    for y in range(SIZE):
        row = bytearray(blank)
        dy = y + 0.5 - cy
        if abs(dy) < r + 1:
            for x in range(int(cx - r - 1), int(cx + r + 2)):
                cover = min(1.0, max(0.0, r + 0.5 - math.hypot(x + 0.5 - cx, dy)))
                if cover:
                    v = round(cover * 255)
                    px = (255, 255, 255, v) if transparent else (v, v, v)
                    row[x * channels:(x + 1) * channels] = bytes(px)
        rows += b"\0" + row

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    header = struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6 if transparent else 2, 0, 0, 0)
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


def main():
    catalog = Path(__file__).resolve().parent.parent / "App/Parlor/Assets.xcassets"
    icon = catalog / "AppIcon.appiconset"
    icon.mkdir(parents=True, exist_ok=True)
    info = {"author": "xcode", "version": 1}
    images = []
    for name, appearance, transparent in [("icon", None, False),
                                          ("icon-dark", "dark", True),
                                          ("icon-tinted", "tinted", False)]:
        (icon / f"{name}.png").write_bytes(png(transparent=transparent))
        entry = {"filename": f"{name}.png", "idiom": "universal",
                 "platform": "ios", "size": "1024x1024"}
        if appearance:
            entry["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        images.append(entry)
    (icon / "Contents.json").write_text(json.dumps({"images": images, "info": info}, indent=2) + "\n")
    (catalog / "Contents.json").write_text(json.dumps({"info": info}, indent=2) + "\n")
    print(f"icon -> {icon}")


if __name__ == "__main__":
    main()
