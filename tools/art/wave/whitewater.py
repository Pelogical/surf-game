"""White-water tiles for the riding view (sprint B, 2026-12-05).

The white water is not yet approved by the owner (briefs/owner-direction-2026-12-05-art.md, item 9), so its texture is
a swappable piece: a small periodic tile of five tones, painted here and read by the app (WaveArt.swift,
`TiledWhiteWater`). The app lays the tile on the water in world metres (u along the line, v down the face), so it moves
with the wave and scales with distance.

Tones, darkest last (data/presentation.json waveArt.whiteWater.tones):
  0 white  #F7FEFD   1 palest #E4F6FD   2 pale #BFE4F5   3 light blue #9FCDE8   4 navy #0A1E39 (small deep pockets only)

Variants:
  rapids  rushing water seen close, like a river rapid: mostly white, with pale and light-blue strokes drawn out along a
          flow that runs down the face and bends as it goes; navy only in a few small pockets at the head of a stroke.
  swirl   the comparison variant: curving contour lines of the moving water, pale over clean white, crowding into
          light blue where the water folds; they bend and loop instead of running straight. Navy in tiny pockets only.
  (A first comparison variant, rolls of foam across the flow, read as straight vertical streaks in the game, a look
  the owner rejected, and was dropped.)

Run:  python3 tools/art/wave/whitewater.py            (writes art/wave/tiles/*.png and 4x previews in art/wave/review)
Deterministic: fixed seeds, no randomness between runs.
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', '..'))
TONES = ['#F7FEFD', '#E4F6FD', '#BFE4F5', '#9FCDE8', '#0A1E39']
PER_M = 96          # texels per metre (waveArt.whiteWater.texelsPerM)
PERIOD_M = 4        # the tile repeats every 4 m both ways (waveArt.whiteWater.periodM)
N = PER_M * PERIOD_M


def rgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


def lattice(cx, cy, seed):
    """Periodic value noise on an N x N tile with cx x cy cells, smoothstep-interpolated."""
    r = np.random.default_rng(seed).random((cy, cx))
    y = (np.arange(N) + 0.5) / N * cy
    x = (np.arange(N) + 0.5) / N * cx
    yi = np.floor(y).astype(int); xi = np.floor(x).astype(int)
    fy = y - yi; fx = x - xi
    fy = fy * fy * (3 - 2 * fy); fx = fx * fx * (3 - 2 * fx)
    y0 = yi % cy; y1 = (yi + 1) % cy; x0 = xi % cx; x1 = (xi + 1) % cx
    a = r[np.ix_(y0, x0)]; b = r[np.ix_(y0, x1)]; c = r[np.ix_(y1, x0)]; d = r[np.ix_(y1, x1)]
    FX = fx[None, :]; FY = fy[:, None]
    return (a * (1 - FX) + b * FX) * (1 - FY) + (c * (1 - FX) + d * FX) * FY


def warp(field, du, dv):
    """Samples `field` at (u + du, v + dv), in texels, wrapping (nearest)."""
    v, u = np.mgrid[0:N, 0:N]
    return field[(v + np.round(dv).astype(int)) % N, (u + np.round(du).astype(int)) % N]


def cells(metres_across, metres_down):
    """Cells across the tile for a feature this many metres across (u) and down (v)."""
    return max(1, round(PERIOD_M / metres_across)), max(1, round(PERIOD_M / metres_down))


def noise(across, down, seed):
    cx, cy = cells(across, down)
    return lattice(cx, cy, seed)


def clean(t, tone, min_n=3):
    """Removes pockets of `tone` smaller than `min_n` texels in a 3 x 3 neighbourhood (no single dark dots)."""
    m = (t == tone).astype(int)
    n = sum(np.roll(np.roll(m, dy, 0), dx, 1) for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    t[(m == 1) & (n < min_n)] = tone - 1
    return t


def rapids():
    # The flow bends strongly: streamlines drift sideways by up to about half a metre as they run down the face.
    bend = (noise(1.6, 1.3, 1) - 0.5) * 0.9 * PER_M + (noise(0.7, 0.6, 2) - 0.5) * 0.25 * PER_M
    # Strokes: narrow across the flow, long down it, in three sizes.
    big = noise(0.30, 1.0, 3)
    mid = noise(0.12, 0.50, 4)
    fine = noise(0.05, 0.22, 5)
    f = warp(0.55 * big + 0.30 * mid + 0.15 * fine, bend, 0)
    # Strokes come in runs: some stretches of the flow are nearly clean white.
    gate = warp(noise(0.8, 0.6, 6), bend, 0)
    f = f * (0.70 + 0.55 * gate)
    t = np.zeros((N, N), np.uint8)
    t[f > 0.58] = 1
    t[f > 0.64] = 2
    t[f > 0.72] = 3
    # Navy only in a few small pockets, at the deepest part of the deepest strokes.
    t[(f > 0.80) & (warp(noise(0.10, 0.16, 7), bend, 0) > 0.62)] = 4
    return clean(t, 4, 4)


def swirl():
    # Curving contour lines of a smooth, warped field drawn out along the flow: pale lines that bend and loop with the
    # water over clean white, a light-blue core where lines crowd together; navy only in a few tiny pockets.
    bend = (noise(1.2, 1.0, 21) - 0.5) * 0.8 * PER_M
    base = warp(0.75 * noise(0.8, 1.6, 22) + 0.25 * noise(0.35, 0.7, 23), bend, 0)
    k = base * 4.0
    d = np.abs(k - np.round(k))               # 0 on a contour line, 0.5 between lines
    crowd = warp(noise(0.7, 0.9, 24), bend, 0)
    t = np.zeros((N, N), np.uint8)
    t[d < 0.13] = 1
    t[d < 0.075] = 2
    t[(d < 0.045) & (crowd > 0.55)] = 3
    t[(d < 0.012) & (crowd > 0.85)] = 4
    return clean(t, 4, 4)


def save(t, name):
    pal = np.array([rgb(h) for h in TONES], np.uint8)
    im = Image.fromarray(pal[t], 'RGB')
    os.makedirs(os.path.join(ROOT, 'art/wave/tiles'), exist_ok=True)
    im.save(os.path.join(ROOT, 'art/wave/tiles', 'whitewater-%s.png' % name))
    os.makedirs(os.path.join(ROOT, 'art/wave/review'), exist_ok=True)
    # 2 x 2 tiles at 1/2 (to see the repeat), and a 4x crop.
    big = Image.new('RGB', (N * 2, N * 2))
    for i in range(2):
        for j in range(2):
            big.paste(im, (i * N, j * N))
    big.resize((N, N), Image.NEAREST).save(os.path.join(ROOT, 'art/wave/review', 'tile-%s-2x2-half.png' % name))
    im.crop((0, 0, 128, 128)).resize((512, 512), Image.NEAREST).save(os.path.join(ROOT, 'art/wave/review', 'tile-%s-x4.png' % name))
    share = np.bincount(t.ravel(), minlength=5) / t.size
    print(name, ' '.join('%s %.1f%%' % (TONES[i], 100 * share[i]) for i in range(5)))


if __name__ == '__main__':
    which = sys.argv[1:] or ['rapids', 'swirl']
    for w in which:
        save(rapids() if w == 'rapids' else swirl(), w)
