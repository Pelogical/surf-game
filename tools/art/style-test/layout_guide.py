#!/usr/bin/env python3
"""Draw the flat-colour 288 x 512 layout guide for the style-test-01 wave (v3).

Riding view looking down the line of a wave peeling right to left. The face beside the
76 px marker is 76-78 px tall. Writes art/style-test-01/reference/wave_layout_guide.png.
"""
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / "art/style-test-01/reference/wave_layout_guide.png"
W, H = 288, 512

SKY, HORIZON, SEA_BEYOND = "#8EC9F2", "#0E3A7A", "#1F7FC4"
FACE, CREST, WHITE_WATER, WW_SHADE = "#1757A6", "#FFFFFF", "#FFFFFF", "#BFE6F5"
FLAT_WATER, MARKER = "#3FB0D9", "#FF00FF"

HORIZON_Y = H // 5  # top fifth is sky (y 0..101)

# Crest and foot of the face, as (x, y) control points from left to right.
# At the marker (x = 100) the crest is at y 338 and the foot at y 416: 78 px of face.
CREST_PTS = [(0, 362), (100, 338), (200, 300), (288, 258)]
FOOT_PTS = [(0, 404), (100, 416), (200, 432), (288, 452)]
MARKER_BOX = (94, 336, 106, 412)  # 12 x 76 px, feet on the lower face


def lerp(pts, x):
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        if x0 <= x <= x1:
            return y0 + (y1 - y0) * (x - x0) / (x1 - x0)
    return pts[-1][1]


def main() -> None:
    im = Image.new("RGB", (W, H), FLAT_WATER)
    d = ImageDraw.Draw(im)
    d.rectangle((0, 0, W - 1, HORIZON_Y - 1), fill=SKY)
    d.rectangle((0, HORIZON_Y, W - 1, H - 1), fill=SEA_BEYOND)
    d.line((0, HORIZON_Y, W - 1, HORIZON_Y), fill=HORIZON, width=1)
    # flat water below the foot
    d.polygon([(0, H - 1)] + [(x, lerp(FOOT_PTS, x)) for x in range(0, W, 4)] + [(W - 1, lerp(FOOT_PTS, W - 1)), (W - 1, H - 1)],
              fill=FLAT_WATER)
    # the face: between crest and foot
    top = [(x, lerp(CREST_PTS, x)) for x in range(0, W, 4)] + [(W - 1, lerp(CREST_PTS, W - 1))]
    bottom = [(x, lerp(FOOT_PTS, x)) for x in range(W - 1, -1, -4)] + [(0, lerp(FOOT_PTS, 0))]
    d.polygon(top + bottom, fill=FACE)
    # crest line (where the lip and its foam sit)
    d.line(top, fill=CREST, width=3)
    # white water at the right edge
    ww = [(236, 300), (250, 262), (272, 240), (288, 236), (288, 470), (262, 466), (244, 440), (234, 400), (238, 350)]
    d.polygon(ww, fill=WHITE_WATER)
    d.polygon([(246, 440), (240, 400), (244, 360), (262, 380), (270, 430), (262, 460)], fill=WW_SHADE)
    # 76 px marker standing on the lower face
    d.rectangle((MARKER_BOX[0], MARKER_BOX[1], MARKER_BOX[2] - 1, MARKER_BOX[3] - 1), fill=MARKER)
    OUT.parent.mkdir(parents=True, exist_ok=True)
    im.save(OUT)
    print(OUT, im.size, "face at marker:", lerp(FOOT_PTS, 100) - lerp(CREST_PTS, 100), "px; marker:",
          MARKER_BOX[3] - MARKER_BOX[1], "px")


if __name__ == "__main__":
    main()
