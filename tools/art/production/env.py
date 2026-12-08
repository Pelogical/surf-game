"""Newport environment variations, the animated title scene and the SURF.EXE wordmark.

* Time-of-day backdrops: the approved riding backdrop (art/backdrop/01_backdrop.png, style test 01) regraded with
  per-region gradient maps (sky / sea / land), so every variant keeps the approved drawing pixel for pixel.
* Title scene: a portrait 130x282 art-px loop (the gameplay pixel grid) of right-handers peeling toward the beach,
  seen from the sand: swell lines come in from the horizon, each breaks at the right-hand peak and peels left.
* Wordmark: SURF.EXE in chunky shaded pixel letters (original), plus the tagline-free compact variant.
"""
import math
import os

import numpy as np
from PIL import Image

import lib
from lib import INK, RAMP, hexrgb

BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0

TOD = {   # region -> gradient stops (dark -> light)
    'dawn': {'sky': ['#2B1A4E', '#5A2D6E', '#B8507A', '#F08A7A', '#FFD2A6', '#FFF2DC'],
             'sea': ['#1E1B48', '#3A2E6A', '#6A4A8A', '#C07898', '#F6B8B0', '#FFF2E6'],
             'land': ['#3A2A4A', '#7A5A6A', '#C9967E', '#F2D2B0']},
    'golden': {'sky': ['#2B1055', '#7B2B7F', '#E8615F', '#F79A4B', '#FCD265', '#FFF6C2'],
               'sea': ['#0F1C30', '#1E3D54', '#3E6874', '#86A08C', '#F2C27A', '#FFF2C2'],
               'land': ['#4A2A2E', '#8A4E3A', '#D9955A', '#FFD9A0']},
    'dusk': {'sky': ['#070B1E', '#0E1638', '#1B2656', '#34407A', '#6A6AA8', '#C9C6F0'],
             'sea': ['#050914', '#0A1428', '#12223E', '#22385E', '#5A70A0', '#DDE6FF'],
             'land': ['#0A0E1E', '#1A2036', '#33395A', '#5A5F84']},
    'overcast': {'sky': ['#4E5A68', '#6E7A88', '#8E99A6', '#AEB7C0', '#CDD3D8', '#EEF1F3'],
                 'sea': ['#1E2E3A', '#2E4250', '#466070', '#6A8290', '#9EB0B8', '#E6EEF0'],
                 'land': ['#4A4A48', '#6E6A62', '#948C7E', '#BEB6A6']},
}


def lum(c):
    return 0.299 * c[0] + 0.587 * c[1] + 0.114 * c[2]


def grad(stops, t):
    cs = [hexrgb(s) for s in stops]
    t = min(1, max(0, t)) * (len(cs) - 1)
    i = min(len(cs) - 2, int(t))
    k = t - i
    return tuple(round(cs[i][j] + (cs[i + 1][j] - cs[i][j]) * k) for j in range(3))


def regrade(src, preset, horizon):
    a = np.array(src.convert('RGBA'))
    out = a.copy()
    h, w = a.shape[:2]
    cols = {}
    for y in range(h):
        for x in range(w):
            c = tuple(a[y, x, :3])
            r, g, b = (int(v) for v in c)
            warm = r > b + 10 and r > 120
            region = 'land' if warm else ('sky' if y < horizon else 'sea')
            cols.setdefault((region, c), []).append((y, x))
    for region in ('sky', 'sea', 'land'):
        keys = [c for (rg, c) in cols if rg == region]
        if not keys:
            continue
        ls = sorted(set(lum(c) for c in keys))
        lo, hi = ls[0], ls[-1]
        for c in keys:
            t = (lum(c) - lo) / max(1, hi - lo)
            nc = grad(TOD[preset][region], t)
            for (y, x) in cols[(region, c)]:
                out[y, x, :3] = nc
    return Image.fromarray(out, 'RGBA')


# ----------------------------------------------------------------------------- title scene

TW, TH = 130, 282
def _mute(c, k=0.12):
    g = sum(c) / 3
    return tuple(int(round(v + (g - v) * k)) for v in c)


OCEAN = [_mute(c) for c in lib.OCEAN_DAY]
SAND = [hexrgb(c) for c in ('#8A6E4E', '#C4A57A', '#E6CFA6', '#F6EAD2')]
TITLE_SKY = [hexrgb(c) for c in ('#33284F', '#4B3462', '#723C72', '#A44D6E', '#D26A5E', '#E8955A', '#F0C27A', '#F7E4B8')]


def dith(t, ramp, X, Y, soft=1.0):
    """Ordered-dither a 0..1 field onto a ramp. soft < 1 keeps the dither to a narrow seam between two colours
    (controlled transitions: solid bands, short 4x4 Bayer seams) instead of a dithered field everywhere."""
    n = len(ramp)
    v = np.clip(t, 0, 1) * (n - 1)
    i = np.floor(v).astype(int)
    f = v - i
    f = np.clip((f - 0.5) / soft + 0.5, 0, 1)
    i = np.where(f > BAYER[Y.astype(int) % 4, X.astype(int) % 4], np.minimum(n - 1, i + 1), i)
    pal = np.array(ramp, np.uint8)
    return pal[i]


def title_frames(n=32):
    X, Y = np.meshgrid(np.arange(TW), np.arange(TH))
    horizon = 70
    shore = 228
    frames = []
    period = n
    for k in range(n):
        img = np.zeros((TH, TW, 3), np.uint8)
        # sky: golden-hour gradient (matches the marketing reels' warm light)
        ts = Y / horizon
        sky = dith(0.15 + 0.85 * ts, TITLE_SKY, X, Y, soft=0.3)
        img[Y < horizon] = sky[Y < horizon]
        # sun on the horizon
        sun = (X - 92) ** 2 + ((Y - horizon + 6) * 1.1) ** 2 < 11 ** 2
        img[sun & (Y < horizon)] = hexrgb('#FBEFC8')
        img[(np.abs(np.hypot(X - 92, (Y - horizon + 6) * 1.1) - 12.5) < .8) & (Y < horizon)] = hexrgb('#F2C47A')
        # distant headland (left) silhouette
        hl = (Y < horizon) & (Y > horizon - 6 - 5 * np.exp(-((X - 8) / 14.0) ** 2)) & (X < 34)
        img[hl] = hexrgb('#46305A')
        # ocean: perspective depth z (0 far .. 1 near)
        sea = (Y >= horizon) & (Y < shore)
        z = (Y - horizon) / (shore - horizon)
        base = 0.25 + 0.45 * z
        # swell lines travel toward the beach; spacing grows with perspective
        phase = (k / period)
        wavef = np.zeros_like(z, dtype=float)
        foam = np.zeros_like(z, dtype=bool)
        lipm = np.zeros_like(z, dtype=bool)
        trough = np.zeros_like(z, dtype=bool)
        foam2 = np.zeros_like(z, dtype=bool)
        for j in range(3):
            p = (j + phase) / 3.0               # 0 at horizon .. 1 at shore
            yy = horizon + (shore - horizon) * (p ** 1.6)
            hgt = 1.5 + 13 * p ** 1.5           # face height in px
            dy = Y - yy
            br = np.clip((p - 0.33) / 0.67, 0, 1)
            peel_x = 112 - br * 72             # the peak breaks first and the break peels left (a right-hander)
            rag = 0.6 * np.sin(X * 1.1 + j * 3) + 0.8 * np.sin(X * 0.45 + k * 0.7)
            broken = (X > peel_x + rag) & (br > 0)
            # shoulder tapers away from the peak: lower face to the left
            taper = np.clip(0.45 + 0.55 * (X - (peel_x - 60)) / 80, 0.35, 1.0)
            h = hgt * taper
            face = (dy > -h) & (dy <= 0) & ~broken
            wavef = np.where(face, np.maximum(wavef, 0.50 + 0.48 * (1 + dy / np.maximum(h, 1e-3))), wavef)
            lipm |= (np.abs(dy + h) < 0.8) & ~broken & sea
            trough |= (dy > 0) & (dy < 1.5 + h * 0.35) & sea & ~broken
            fw = broken & (dy > -h * 0.95 + rag * 0.5) & (dy < 1.5 + 6 * br + rag)
            foam |= fw & sea
            trail = broken & (dy >= 1.5 + 6 * br + rag) & (dy < 3 + 9 * br) & (np.sin(X * 0.9 + Y * 1.7 + j + k * 0.3) > 0.5)
            foam2 |= trail & sea
            if 0 < br < 1:
                cy = yy - h * 0.7
                curl = (np.abs(np.hypot((X - peel_x) * 0.9, (Y - cy) * 1.1) - hgt * 0.45) < 0.9) & (X > peel_x - hgt * 0.5) & (Y < yy)
                foam |= curl & sea
        t = np.where(wavef > 0, wavef, base + 0.035 * np.sin(X * 0.12 + Y * 1.3 + k * 0.4) * (1 - z))
        t = np.where(trough & (wavef == 0), t - 0.2, t)
        water = dith(t, OCEAN, X, Y, soft=0.35)
        img[sea] = water[sea]
        img[lipm] = OCEAN[-1]
        img[foam2] = lib.FOAM2
        img[foam] = lib.FOAM
        img[foam & ~np.roll(foam, -1, 0) & ~np.roll(foam, -2, 0)] = lib.FOAM2   # one shadow row under the whitewater
        # sun glitter: short horizontal flecks in the sun's column
        gl = sea & (np.abs(X - 92) < 2 + z * 10) & (((X // 3) * 7 + Y * 13 + k) % 17 == 0) & (wavef == 0) & ~foam
        img[gl] = hexrgb('#FFF2C2')
        # shore: swash line moving up and down the sand
        swash = shore + 4 + 3 * math.sin(2 * math.pi * k / n)
        wet = (Y >= shore) & (Y < swash + 8)
        img[wet] = dith(np.full_like(z, 0.55), SAND[:2] + [hexrgb('#6A8C84')], X, Y, soft=0.4)[wet]
        sw = (Y >= shore) & (Y < swash + 1.5 * np.sin(X * 0.3 + k * 0.5))
        img[sw] = lib.FOAM2
        img[(np.abs(Y - (swash + 1.5 * np.sin(X * 0.3 + k * 0.5))) < 0.8) & (Y >= shore)] = lib.FOAM
        sand = Y >= swash + 8
        ts2 = (Y - swash) / (TH - swash)
        img[sand] = dith(0.95 - 0.5 * ts2, SAND, X, Y, soft=0.25)[sand]
        # foreground: board stuck in the sand on the left, a few dune grass tufts on the right
        frames.append(img)
    # board + grass overlay (static), drawn once with the board tool
    over = np.zeros((TH, TW, 4), np.uint8)
    for gx in (102, 108, 115, 121):
        for b in range(5):
            x0 = gx + b - 2
            for yy in range(TH - 16 + abs(b - 2) * 2, TH - 4):
                if 0 <= x0 < TW:
                    over[yy, x0] = (*hexrgb('#55573A' if b % 2 else '#7C7C4C'), 255)
    out = []
    for f in frames:
        im = Image.fromarray(f, 'RGB').convert('RGBA')
        im.alpha_composite(Image.fromarray(over, 'RGBA'))
        out.append(im)
    return out


# ----------------------------------------------------------------------------- wordmark

def wordmark(text='SURF.EXE', scale=3):
    import ui
    cw = 6
    w = len(text) * cw * scale + 8
    h = 7 * scale + 10
    m = np.zeros((h, w), bool)
    for i, ch in enumerate(text):
        rows = ui.FONT[ch].split()
        for y, row in enumerate(rows):
            for x, v in enumerate(row):
                if v == '1':
                    x0 = 3 + (i * cw + x) * scale
                    y0 = 3 + y * scale
                    m[y0:y0 + scale, x0:x0 + scale] = True
    a = np.zeros((h, w, 4), np.uint8)
    # extrusion (down-right) in deep violet
    ext = np.zeros_like(m)
    for d in range(1, 4):
        ext |= lib.shift(m, d, d)
    ext &= ~m
    a[ext] = (*hexrgb('#4A1A6B'), 255)
    Y = np.arange(h)[:, None].repeat(w, 1)
    X = np.arange(w)[None, :].repeat(h, 0)
    t = (Y - 3) / (7 * scale)
    face = dith(1 - t, [hexrgb(c) for c in ('#E8615F', '#F79A4B', '#FCD265', '#FFF6C2')], X, Y)
    a[m, :3] = face[m]
    a[m, 3] = 255
    # top highlight row per glyph cell
    hi = m & ~lib.shift(m, 0, 1)
    a[hi] = (255, 255, 255, 255)
    allm = a[:, :, 3] > 0
    a[lib.edge_ring(allm)] = (*INK, 255)
    return Image.fromarray(a, 'RGBA')


def build():
    lib.group_contents('Environment')
    src = Image.open(os.path.join(lib.ROOT, 'art', 'backdrop', '01_backdrop.png'))
    lib.imageset(src, 'Environment', 'newport_backdrop_midday', 'Riding backdrop, midday (the approved 01_backdrop)',
                 extra={'timeOfDay': 'midday', 'break': 'newport'})
    variants = [src]
    for preset in TOD:
        im = regrade(src, preset, horizon=100)
        variants.append(im)
        lib.imageset(im, 'Environment', f'newport_backdrop_{preset}', f'Riding backdrop, {preset}',
                     extra={'timeOfDay': preset, 'break': 'newport', 'derivedFrom': 'art/backdrop/01_backdrop.png'})
    lib.register(id='env/newport_variants', kind='data', path='SurfExeArt.xcassets/Environment/',
                 use='Pick one per session; same drawing, regraded. Ocean ramp tint for the wave renderer per time: see oceanTint',
                 oceanTint={'dawn': '#F6B8B0', 'midday': None, 'golden': '#F2C27A', 'dusk': '#5A70A0', 'overcast': '#9EB0B8'},
                 status='art ready; wave renderer tint not implemented (WS01)')
    frames = title_frames()
    lib.sheet(frames, 'env/title_scene_loop.png', 'Title screen: right-handers peeling toward the beach, golden hour '
              '(portrait, 130x282 art px = gameplay grid; scale 3pt/px to fill)', fps=8, extra={'loop': True})
    lib.imageset(frames[0], 'Environment', 'title_scene_still', 'Title scene first frame (launch/fallback)')
    wm = wordmark()
    lib.group_contents('Brand')
    lib.imageset(wm, 'Brand', 'surfexe_wordmark', 'SURF.EXE wordmark for the title and loading screens')
    lib.imageset(wordmark(scale=2), 'Brand', 'surfexe_wordmark_small', 'SURF.EXE wordmark, compact (menus header)')
    return variants, frames, wm
