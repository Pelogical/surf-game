"""Makes the provisional App Store icon from an in-game frame of the approved riding look.

Source: art/wave/review/03-at-the-lip.png (a simulator screenshot of the riding view, style test 01 look,
approved by the owner 2026-12-05). A 256 x 256 point square around the rider and the lip is cropped and scaled 4x
with nearest-neighbour, so the pixels stay crisp, into the single 1024 x 1024 icon Xcode needs. No alpha (Apple
rejects icons with transparency). Provisional: the owner has not chosen an icon.

    python3 tools/art/icon/make-icon.py
"""
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / "art/wave/review/03-at-the-lip.png"
OUT = ROOT / "game/App/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
CROP = (8, 168, 264, 424)  # left, top, right, bottom in screenshot points

img = Image.open(SRC).convert("RGB").crop(CROP).resize((1024, 1024), Image.NEAREST)
img.save(OUT, optimize=True)
print(f"wrote {OUT.relative_to(ROOT)} {img.size}")
