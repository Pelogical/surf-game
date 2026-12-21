"""Tube interior target frame (WS05): the look the barrel view should reach, in the house pixel style.

Owner reference (2026-12-08): a camera inside the barrel looking at the exit. Round opening with sky, the lip
arcing round the exit and pouring down one side as a translucent curtain, a translucent lit wall on the other,
a deep blue trough below, very little white water. This draws one 195 x 422 art-pixel frame on the barrel view's
canvas (2 pt per art pixel) with the real barrel-camera rider, and writes a colour block in the exact shape of
data/presentation.json "barrel.colors" so the renderer can adopt it without code changes.

  python3 tools/art/production/tube.py [--preview out.png]
"""
import json
import math
import os
import sys

import numpy as np
from PIL import Image

import lib
from env import dith

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '../../..'))
W, H = 195, 422
O = (112.0, 150.0)          # centre of the exit (vanishing point)
RO = 30.0                   # exit radius just inside the tube
RIDER_FEET = (86, 342)      # data/presentation.json barrel.view surferX 0.44, surferY 0.8


def hx(s):
    return lib.hexrgb(s)


# Ramps, dark -> light. Muted like the approved wave; the light comes THROUGH the water near the exit.
WALL = [hx(c) for c in ('#102A4A', '#15395E', '#1B4B72', '#235F84', '#2D7693', '#3D8D9E', '#55A4A6', '#76BAAE', '#A0CFB8')]
CEIL = [hx(c) for c in ('#162838', '#1E3B40', '#285246', '#36694E', '#4A8258', '#649B64', '#88B67A', '#B2CE96')]
CURTAIN = [hx(c) for c in ('#3E7E98', '#5A98AA', '#7BB2BA', '#9DC9C7', '#C0DDD5', '#E2EEE6')]
FLOOR = [hx(c) for c in ('#0A1C38', '#0E284B', '#13355E', '#194672', '#215B86', '#2C7096')]
SKY = [hx(c) for c in ('#A4D2E2', '#BFE1EA', '#D8EDF0', '#EEF6F2')]
FAR = [hx(c) for c in ('#2E6E95', '#3F82A6')]
FOAM, FOAM2 = lib.FOAM, lib.FOAM2


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def hash2(x, y):
    h = (x * 374761393 + y * 668265263) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFFFFFF) / 4294967296.0


def frame():
    Y, X = np.mgrid[0:H, 0:W].astype(float)
    dx, dy = X - O[0], (Y - O[1]) * 1.06
    r = np.hypot(dx, dy)
    th = (np.degrees(np.arctan2(dx, -dy)) + 360) % 360          # 0 up, 90 right (wall), 180 down, 270 left (lip)
    u = np.clip(RO / np.maximum(r, 1), 0, 1)                    # 1 at the exit rim -> 0 near the camera
    lr = np.log(np.maximum(r, 1) / RO)
    out = np.zeros((H, W, 3), np.uint8)
    hsh = np.vectorize(hash2)

    # Region boundaries wobble a little with distance so they read as water, not wedges.
    # A 4x4 Bayer offset turns every boundary into a short dithered seam (the house's controlled transitions).
    from env import BAYER
    wob0 = 6 * np.sin(lr * 5.0)
    wob = wob0 + (BAYER[Y.astype(int) % 4, X.astype(int) % 4] - 0.5) * np.degrees(6.0 / np.maximum(r, 1))  # ~6 px seam
    floor = (th > 152 + wob) & (th < 204 + wob)
    curtain = (th >= 204 + wob) & (th < 318 + wob)
    wall = (th >= 36 + wob) & (th <= 152 + wob)
    ceil = ~(floor | curtain | wall)

    # Flow lines spiral out of the exit (water climbs the wall and goes over); ribs are one tone lighter.
    spiral = (lr * 3.2 - th / 360 * 2.0) % 1.0
    rib = spiral < 0.07
    light = u ** 0.75                                            # translucency: brightest at the rim
    vign = 1 - 0.35 * smooth(0.45, 1.0, np.hypot((X - W / 2) / (W / 2), (Y - H / 2) / (H / 2)))

    t_wall = np.clip(light * 1.05 * vign + rib * 0.12, 0, 1)
    out[wall] = dith(t_wall, WALL, X, Y, soft=0.35)[wall]
    t_ceil = np.clip(light * 1.0 * vign + rib * 0.14, 0, 1)
    out[ceil] = dith(t_ceil, CEIL, X, Y, soft=0.35)[ceil]

    # The curtain: the lip pouring down on the far side, pale and translucent with falling streaks.
    col = np.floor(th * 1.4)
    streak = (hsh(col.astype(int), 3) > 0.72) & ((lr * 2 + hsh(col.astype(int), 9)) % 1 < 0.6)
    t_cur = np.clip(0.25 + 0.75 * light ** 0.6 + streak * 0.15 - 0.25 * smooth(0.6, 1.0, (th - 212) / 106), 0, 1)
    out[curtain] = dith(t_cur, CURTAIN, X, Y, soft=0.35)[curtain]

    # The trough: deep blue, ripple arcs converging on the exit, a few glints.
    ripple = (lr * 7.0 + 0.15 * np.sin(th / 8)) % 1.0 < 0.08
    t_fl = np.clip(light * 0.85 * vign + ripple * 0.14, 0, 1)
    out[floor] = dith(t_fl, FLOOR, X, Y, soft=0.35)[floor]
    glint = floor & (hsh(X.astype(int) // 2, Y.astype(int)) > 0.994) & (u < 0.8) & (u > 0.22)
    out[glint] = SKY[1]

    # The exit: sky above, the far face and shoulder below a low horizon, a white lip edge across the top.
    ex = r < RO
    hz = O[1] + RO * 0.32 + 3 * np.sin((X - O[0]) / 9)
    skyM = ex & (Y < hz)
    out[skyM] = dith(np.clip((Y - (O[1] - RO)) / (RO * 1.4), 0, 1), SKY[::-1], X, Y, soft=0.4)[skyM]
    farM = ex & (Y >= hz)
    out[farM] = dith(np.clip((Y - hz) / 12, 0, 1), FAR[::-1], X, Y, soft=0.4)[farM]
    rim = (r >= RO) & (r < RO + 2.2) & ((th > 225) | (th < 70))
    out[rim] = FOAM
    rim2 = (r >= RO + 2.2) & (r < RO + 4) & ((th > 240) | (th < 40)) & (hsh(X.astype(int), Y.astype(int)) > 0.5)
    out[rim2] = FOAM2

    # The lip's front edge near the camera: a clean white band where the curtain meets the open air (top-left).
    lipEdge = (np.abs(th - 318 - wob0) < np.degrees(1.6 / np.maximum(r, 1))) & (r > RO + 4)
    out[lipEdge] = FOAM
    # A small foam ball in the bottom-left corner: little white water, as the owner asked.
    fb = np.hypot((X - 0) / 46, (Y - H) / 52) + 0.18 * (hsh(X.astype(int) // 3, Y.astype(int) // 3) - 0.5)
    out[fb < 1.0] = FOAM2
    out[fb < 0.82] = FOAM
    return out


def paste_rider(img):
    sheet = Image.open(os.path.join(ROOT, 'art/sprites/rider_mop_suit-full.png'))
    col, side_row, cw, ch = 95, 0, 175, 160       # tubecam_hold, FS
    cell = sheet.crop((col * cw, side_row * ch, (col + 1) * cw, (side_row + 1) * ch)).convert('RGBA')
    a = np.array(cell)
    idx = np.array(sheet.crop((col * cw, side_row * ch, (col + 1) * cw, (side_row + 1) * ch)))
    a[idx == 0, 3] = 0
    ys, xs = np.nonzero(a[:, :, 3])
    cx, by = int((xs.min() + xs.max()) / 2), int(ys.max())
    ox, oy = RIDER_FEET[0] - cx, RIDER_FEET[1] - by
    for y, x in zip(ys, xs):
        X, Y = x + ox, y + oy
        if 0 <= X < W and 0 <= Y < H:
            img[Y, X] = a[y, x, :3]
    return img


def colours_block():
    h = lambda c: '#%02X%02X%02X' % tuple(c)
    pick = lambda ramp, n: [h(ramp[round(i * (len(ramp) - 1) / (n - 1))]) for i in range(n)]
    return {
        'note': 'WS05 proposal (2026-12-08) for data/presentation.json barrel.colors, matched to the owner\'s tube '
                'reference and the muted house palette. Same keys and ramp lengths as the current block.',
        'wall': pick(WALL, 9), 'rib': h(WALL[7]), 'ribDark': h(WALL[1]),
        'ceiling': pick(CEIL[:5], 4), 'exit': [h(c) for c in (CURTAIN[3], SKY[0], CURTAIN[4], SKY[2], CURTAIN[5])], 'sky': pick(SKY, 4),
        'flats': pick(FLOOR[2:], 4), 'flatsGlint': h(SKY[1]), 'foot': h(FLOOR[4]), 'lane': h(SKY[2]),
        'tell': h(CURTAIN[4]), 'white': h(FOAM),
    }


def main():
    img = paste_rider(frame())
    outdir = os.path.join(ROOT, 'art/production/env')
    Image.fromarray(img, 'RGB').save(os.path.join(outdir, 'tube_interior_target.png'))
    with open(os.path.join(outdir, 'tube_colors.json'), 'w') as f:
        json.dump(colours_block(), f, indent=1)
        f.write('\n')
    print('wrote art/production/env/tube_interior_target.png and tube_colors.json')
    if '--preview' in sys.argv:
        p = sys.argv[sys.argv.index('--preview') + 1]
        Image.fromarray(img, 'RGB').resize((W * 3, H * 3), Image.NEAREST).save(p)
        print('wrote', p)


if __name__ == '__main__':
    main()
