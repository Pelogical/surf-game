#!/usr/bin/env python3
"""Report pixels in a PNG that are not on an allowed palette.

Usage: python3 -I palette_check.py IMAGE.png PALETTE  (PALETTE = a .json list of "#RRGGBB" strings, or a PNG whose
distinct opaque colours are the palette). Transparent pixels are ignored. Exit code 1 if any pixel is off-palette.
"""
import json, sys
from PIL import Image

def load_palette(path):
    if path.lower().endswith(".json"):
        data = json.load(open(path))
        if isinstance(data, dict):
            data = [c for v in data.values() for c in (v if isinstance(v, list) else [v])]
        return {tuple(int(c.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)) for c in data if isinstance(c, str)}
    im = Image.open(path).convert("RGBA")
    px = im.load()
    return {px[x, y][:3] for y in range(im.size[1]) for x in range(im.size[0]) if px[x, y][3] > 0}

def main():
    img, pal = sys.argv[1], load_palette(sys.argv[2])
    im = Image.open(img).convert("RGBA")
    w, h = im.size
    off = {}
    px = im.load()
    for y in range(h):
        for x in range(w):
            p = px[x, y]
            if p[3] and p[:3] not in pal:
                off.setdefault(p[:3], []).append((x, y))
    total = sum(len(v) for v in off.values())
    print(f"{img}: {w}x{h}, palette {len(pal)} colours, {total} off-palette pixels in {len(off)} colours")
    for c, pts in sorted(off.items(), key=lambda kv: -len(kv[1]))[:12]:
        print(f"  #{c[0]:02X}{c[1]:02X}{c[2]:02X} x{len(pts)} first at {pts[0]}")
    sys.exit(1 if total else 0)

if __name__ == "__main__":
    main()
