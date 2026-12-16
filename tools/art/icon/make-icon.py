"""Makes the SURF.EXE App Store icon: the board (owner's pick, 2026-12-15).

A white surfboard with the red stripe of the in-game board, laid diagonally on blue water with spray at the tail.
Drawn on a 32 x 32 pixel grid in colours from the wave palette (`waveArt.palette` in data/presentation.json),
then scaled 32x with nearest-neighbour so the pixels stay crisp, into the single 1024 x 1024 icon Xcode needs.
No alpha (Apple rejects icons with transparency); iOS rounds the corners itself.

    python3 tools/art/icon/make-icon.py
"""
import json
import math
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "game/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
P = json.loads((ROOT / "data/presentation.json").read_text())["waveArt"]["palette"]


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


C = {name: rgb(P[i]) for name, i in {
    "ink": 0, "blue1": 4, "blue2": 6, "blue3": 9, "blue5": 20,
    "foam1": 27, "white": 31, "red": 15, "redd": 7}.items()}
N = 32


def noise(x, y):
    return ((x * 73856093) ^ (y * 19349663)) & 0xFF


g = [[C["blue3"]] * N for _ in range(N)]
for y in range(N):
    for x in range(N):
        g[y][x] = C["blue3"] if x + y < 26 else C["blue2"] if x + y < 40 else C["blue1"]
        if noise(x, y) < 10 and x + y < 30:
            g[y][x] = C["blue5"]

# The board: a pointed nose toward the top right, a round tail toward the bottom left.
ang = math.radians(-45)
ca, sa = math.cos(ang), math.sin(ang)
cx, cy, a, b = 16, 16, 14.5, 4.6
for y in range(N):
    for x in range(N):
        u = (x + 0.5 - cx) * ca + (y + 0.5 - cy) * sa
        v = -(x + 0.5 - cx) * sa + (y + 0.5 - cy) * ca
        if abs(u) >= a:
            continue
        half = b * (1 - (u / a) ** 3) ** 0.5 if u > 0 else b * (1 - (abs(u) / a) ** 2) ** 0.5
        if abs(v) < half:
            col = C["foam1"] if abs(v) > half - 1.0 else C["white"]
            if abs(v) < 1.6 and -a + 2 < u < a - 3:
                col = C["red"]
            if abs(v) < 0.5 and -a + 2 < u < a - 3:
                col = C["redd"]
            g[y][x] = col
        elif abs(v) < half + 1.1:
            g[y][x] = C["ink"]

# Spray off the tail.
for x, y in [(3, 27), (2, 25), (4, 29), (5, 26), (1, 28), (6, 30), (2, 30), (7, 28), (3, 23), (8, 30), (0, 26)]:
    g[y][x] = C["white"]
for x, y in [(4, 25), (6, 28), (1, 30), (5, 30), (9, 29)]:
    g[y][x] = C["foam1"]

img = Image.new("RGB", (N, N))
for y in range(N):
    for x in range(N):
        img.putpixel((x, y), g[y][x])
img = img.resize((1024, 1024), Image.NEAREST)
img.save(OUT, optimize=True)
print(f"wrote {OUT.relative_to(ROOT)} {img.size}")
