"""Menu hero avatar for SURF.EXE: a detailed, standing, front-facing pixel surfer built from separable layers.

Target (owner reference, 2026-12-08): a detailed standing pixel character in a tank top, camo cargos and a
beanie with a necklace. Gameplay keeps the approved 3-tone rider rig (rig.mjs); the hero is the menu-only,
higher-detail version drawn from the same palette ramps (rig2 RAMP, 4 tones).

Every layer is an 8-bit INDEXED PNG strip (same format the app's IndexedPNG decoder already reads for the rider),
so the app recolours any layer by swapping ramps, exactly like a catalog item's colour fields:

    index 0 transparent | 1 ink | 2-5 skin | 6-9 hair | 10-13 main | 14-17 acc | 18-21 acc2 | 22-25 panel
    26 eye white | 27 mouth | 28 ground shadow (alpha)

The PNG's own palette holds the item's default colours, so a layer also displays correctly with no recolouring.
Draw order, cells, frames, fps and anchors are in art/production/production_manifest.json ("hero" section).
"""
import json
import os

import numpy as np
from PIL import Image

import lib
from lib import INK, RAMP, capsule, ellipse, polygon, shade, edge_ring, shift

W, H = 64, 112
GROUND = 105
BASE = {'ink': 1, 'skin': 2, 'hair': 6, 'main': 10, 'acc': 14, 'acc2': 18, 'panel': 22}
EYE, MOUTH, SHADOW = 26, 27, 28
ORDER = ['shadow', 'hair_back', 'body', 'feet', 'suit', 'bottoms', 'top', 'wrist', 'neck', 'hair', 'head', 'face', 'eyewear']

# ------------------------------------------------------------------ poses

def base_joints():
    return {
        'head': (32.0, 17.0), 'neck': (32.0, 29.5),
        'shL': (20.6, 33.5), 'elL': (17.8, 46.5), 'haL': (17.4, 58.5),
        'shR': (43.4, 33.5), 'elR': (46.2, 46.5), 'haR': (46.6, 58.5),
        'hipL': (27.2, 62.0), 'knL': (26.2, 81.5), 'anL': (25.4, 99.5),
        'hipR': (36.8, 62.0), 'knR': (37.8, 81.5), 'anR': (38.6, 99.5),
        'waist': 54.0, 'mouth': 'flat', 'eyes': 'open', 'lift': 0, 'handL': 'rest', 'handR': 'rest',
    }


UPPER = ('head', 'neck', 'shL', 'elL', 'haL', 'shR', 'elR', 'haR')


def moved(J, keys, dx, dy):
    for k in keys:
        x, y = J[k]
        J[k] = (x + dx, y + dy)
    return J


def pose_frames():
    """name -> list of joint dicts. Frame rates are in POSES_FPS."""
    out = {}
    # idle: slow breath (upper body 1px), hands drift
    idle = []
    for dy in (0, 0, 0, 1, 1, 1):
        J = base_joints()
        moved(J, UPPER, 0, dy)
        if dy:
            J['waist'] += 0
        idle.append(J)
    out['idle'] = idle
    # blink: idle frame 0 with closed eyes (the app swaps it in every few seconds)
    J = base_joints(); J['eyes'] = 'closed'; out['blink'] = [J]
    # rest_board: weight on the left leg, screen-right hand on the board's rail (anchor in manifest)
    rest = []
    for dy in (0, 0, 0, 1, 1, 1):
        J = base_joints()
        moved(J, ('hipL', 'hipR'), -0.6, 0)
        J['knR'] = (38.8, 80.5); J['anR'] = (40.2, 99.5)
        J['elR'] = (50.0, 41.0); J['haR'] = (53.5, 49.5 + dy); J['handR'] = 'grip'
        moved(J, ('head', 'neck', 'shL', 'elL', 'haL', 'shR', 'elR'), 0, dy)
        J['head'] = (31.4, J['head'][1])
        rest.append(J)
    out['rest_board'] = rest
    # cheer: crouch, jump with both arms up, land
    cheer = []
    seq = [(2, 'mid'), (-2, 'up'), (-5, 'up'), (-5, 'up'), (-2, 'up'), (1, 'mid')]
    for dy, arms in seq:
        J = base_joints()
        J['mouth'] = 'open'
        J['lift'] = -dy if dy < 0 else 0
        if dy > 0:      # crouch: knees out, upper body down
            moved(J, UPPER + ('hipL', 'hipR'), 0, dy)
            J['knL'] = (24.8, 81.5); J['knR'] = (39.2, 81.5)
        else:
            for k in list(J):
                if isinstance(J[k], tuple):
                    J[k] = (J[k][0], J[k][1] + dy)
        sx, sy = J['shL']; tx, ty = J['shR']
        if arms == 'up':
            J['elL'] = (sx - 5.5, sy - 11); J['haL'] = (sx - 7.5, sy - 23)
            J['elR'] = (tx + 5.5, ty - 11); J['haR'] = (tx + 7.5, ty - 23)
            J['handL'] = J['handR'] = 'fist'
        else:
            J['elL'] = (sx - 6, sy + 8); J['haL'] = (sx - 4, sy + 2)
            J['elR'] = (tx + 6, ty + 8); J['haR'] = (tx + 4, ty + 2)
            J['handL'] = J['handR'] = 'fist'
        cheer.append(J)
    out['cheer'] = cheer
    # shaka: screen-right hand up beside the face, rocking
    shaka = []
    for k in range(4):
        J = base_joints()
        J['mouth'] = 'smile'
        rock = (-0.8, 0.0, 0.8, 0.0)[k]
        J['elR'] = (51.0, 39.0); J['haR'] = (49.0 + rock, 27.0); J['handR'] = 'shaka'
        J['shaka_rock'] = rock
        shaka.append(J)
    out['shaka'] = shaka
    return out


POSES_FPS = {'idle': 3, 'blink': 1, 'rest_board': 3, 'cheer': 10, 'shaka': 6}
POSE_ORDER = ['idle', 'blink', 'rest_board', 'cheer', 'shaka']

# ------------------------------------------------------------------ primitives

def M():
    return np.zeros((H, W), bool)


def limb(J, a, b, c, r=(3.0, 2.6, 2.4), t_end=2.0, grow=0.0):
    """Mask of a 2-segment limb a->b->c; t_end in [0,2] says how far along it reaches (1 = joint b)."""
    m = M()
    pa, pb, pc = J[a], J[b], J[c]
    if t_end <= 1:
        q = (pa[0] + (pb[0] - pa[0]) * t_end, pa[1] + (pb[1] - pa[1]) * t_end)
        rq = r[0] + (r[1] - r[0]) * t_end
        return capsule(W, H, pa, q, r[0] + grow, rq + grow)
    m |= capsule(W, H, pa, pb, r[0] + grow, r[1] + grow)
    t = t_end - 1
    q = (pb[0] + (pc[0] - pb[0]) * t, pb[1] + (pc[1] - pb[1]) * t)
    rq = r[1] + (r[2] - r[1]) * t
    m |= capsule(W, H, pb, q, r[1] + grow, rq + grow)
    return m


ARM_R = (3.4, 2.9, 2.6)
LEG_R = (5.2, 4.2, 3.3)
HEAD_S = 1.13   # head drawn 13% larger than the body grid (stylised, collectible proportions)


def torso(J, grow=0.0, top=None, bottom=None):
    lx, ly = J['shL']; rx, ry = J['shR']
    w = J['waist'] + (J['shL'][1] - 31.0)
    hy = J['hipL'][1]
    hl, hr = J['hipL'][0], J['hipR'][0]
    g = grow
    pts = [(lx + 0.5 - g, ly - 2 - g), (rx - 0.5 + g, ry - 2 - g), (rx + 0.8 + g, ry + 5), (rx - 1.0 + g, ry + 17),
           (hr + 4.3 + g * .5, w + 1), (hr + 5.0 + g, hy + 1 + g), (hl - 5.0 - g, hy + 1 + g), (hl - 4.3 - g * .5, w + 1),
           (lx + 1.0 - g, ly + 17), (lx - 0.8 - g, ly + 5)]
    m = polygon(W, H, pts)
    X, Y = lib.grid(W, H)
    if top is not None:
        m &= Y >= top
    if bottom is not None:
        m &= Y < bottom
    return m


def head_mask(J):
    hx, hy = J['head']
    m = ellipse(W, H, (hx, hy - 0.5), 7.6, 8.0)
    m |= polygon(W, H, [(hx - 7.4, hy), (hx + 7.4, hy), (hx + 6.0, hy + 6.5), (hx + 2.5, hy + 9.6),
                        (hx - 2.5, hy + 9.6), (hx - 6.0, hy + 6.5)])
    return m


def hand_mask(J, side):
    p = J['ha' + side]
    kind = J['hand' + side]
    m = ellipse(W, H, p, 3.0, 3.1)
    if kind == 'shaka':
        rock = J.get('shaka_rock', 0)
        m |= capsule(W, H, p, (p[0] - 3.2, p[1] - 2.2 + rock), 1.0)    # thumb
        m |= capsule(W, H, p, (p[0] + 2.8, p[1] + 2.6 - rock), 1.0)    # pinky
    elif kind == 'grip':
        m |= ellipse(W, H, (p[0] + 0.8, p[1] + 0.6), 2.3, 2.4)
    return m


def foot_mask(J, side):
    ax, ay = J['an' + side]
    d = -1 if side == 'L' else 1
    lift = J['lift']
    return ellipse(W, H, (ax + d * 1.2, ay + 2.6), 4.9, 2.5) | capsule(W, H, (ax, ay - 1), (ax + d * .3, ay + 1.5), 2.9)


def inseam(J, width=1.0):
    """Pixels between the legs below the crotch (kept empty so the legs read as two)."""
    X, Y = lib.grid(W, H)
    cy = J['hipL'][1] + 6
    mid = (J['an' + 'L'][0] + J['anR'][0]) / 2
    k = np.clip((Y - cy) / max(1.0, J['anL'][1] - cy), 0, 1)
    half = width * 0.5 + k * ((J['anR'][0] - J['anL'][0]) / 2 - 4.2)
    return (Y > cy) & (np.abs(X - (32 + (mid - 32) * k)) < np.maximum(0.5, half))


import contextlib

_GRID = lib.grid


@contextlib.contextmanager
def head_space(J, s=HEAD_S):
    """Evaluate every shape inside as if the head were s times larger, pivoting on the neck joint. Shapes are still
    rasterised at native pixels (no resampling), so the bigger head keeps crisp clusters."""
    px, py = J['neck']

    def g(w, h):
        X, Y = _GRID(w, h)
        return px + (X - px) / s, py + (Y - py) / s
    lib.grid = g
    try:
        yield
    finally:
        lib.grid = _GRID


def to_px(J, x, y, s=HEAD_S):
    px, py = J['neck']
    return int(round(px + (x - px) * s - 0.5)), int(round(py + (y - py) * s - 0.5))


class IdxLayer:
    def __init__(self):
        self.i = np.zeros((H, W), np.uint8)

    def part(self, m, slot, light=(-1, -1), sep=None, tone_bias=0, deep=False, hi=0, lo=2):
        """Shade mask m with slot's ramp; sep = index used for the 1px rim where m meets this layer's pixels.
        Style rule: flat base + one shadow band on the far side; highlights only where a part asks for them."""
        t = shade(m, None, light=light, hi=hi, lo=lo, deep=deep)
        t = np.where(t >= 0, np.minimum(3, t + tone_bias), t)
        if sep is not None:
            ring = edge_ring(m) & (self.i > 0)
            self.i[ring] = sep
        base = BASE[slot]
        self.i[m] = (base + t[m]).astype(np.uint8)

    def tone(self, m, slot, t):
        self.i[m] = BASE[slot] + t

    def set(self, m, v):
        self.i[m] = v

    def outline(self):
        """Selective outline: ink on the shadow side (below/right of a shape), the part's own darkest tone on the lit
        side (above/left). One rule for every layer, so every outfit reads as the same hand-drawn character."""
        i = self.i
        ring = edge_ring(i > 0)
        shadow_side = ring & ((shift(i, 0, 1) > 0) | (shift(i, 1, 0) > 0))
        nb = np.maximum(shift(i, 0, -1), shift(i, -1, 0))            # value of the pixel below / to the right
        slot_dark = np.where((nb >= 2) & (nb <= 25), 2 + ((nb.astype(int) - 2) // 4) * 4 + 3, 1).astype(np.uint8)
        i[ring] = slot_dark[ring]
        i[shadow_side] = 1
        return self


# ------------------------------------------------------------------ patterns (catalog pat / suitPat / topPat)

def pattern(name, m, J):
    """Returns an (H,W) map: 0 none, 1 acc, 2 acc2, 3 main-dark, 4 panel, 5-8 gradient steps (acc ramp 0..3)."""
    out = np.zeros((H, W), np.uint8)
    if not name or not m.any():
        return out
    X, Y = lib.grid(W, H)
    ys, xs = np.nonzero(m)
    x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min(), ys.max() + 1
    u = (X - x0) / max(1, x1 - x0)
    v = (Y - y0) / max(1, y1 - y0)
    cx = (x0 + x1) / 2
    xi, yi = np.floor(X).astype(int), np.floor(Y).astype(int)
    rng = np.random.default_rng(abs(hash(name)) % 2**32)

    def blobs(n, rmin, rmax, seed):
        r = np.random.default_rng(seed)
        b = np.zeros((H, W), bool)
        for _ in range(n):
            c = (r.uniform(x0, x1), r.uniform(y0, y1))
            b |= ellipse(W, H, c, r.uniform(rmin, rmax), r.uniform(rmin, rmax) * .8)
        return b

    name = {'wave': 'waves', 'pinline': 'piping', 'bay': 'waves', 'cobble': 'polka', 'reef': 'leopard',
            'tiger': 'tigerstripe', 'prism': 'aurora', 'fog': 'sunset', 'cape': 'split', 'tow': 'chevron'}.get(name, name)
    if name == 'piping':
        out[(np.abs(X - x0 - 1.5) < .6) | (np.abs(X - x1 + 1.5) < .6)] = 1
    elif name == 'stripe':
        out[np.abs(X - (x0 + 2.5)) < 1.0] = 1; out[np.abs(X - (x1 - 2.5)) < 1.0] = 1
    elif name == 'sidepanel':
        out[(X < x0 + 3) | (X > x1 - 3)] = 4
    elif name == 'hem':
        out[Y > y1 - 2.5] = 1
    elif name == 'twin':
        out[(np.abs(X - x0 - 2) < .6) | (np.abs(X - x0 - 3.6) < .6) | (np.abs(X - x1 + 2) < .6) | (np.abs(X - x1 + 3.6) < .6)] = 1
    elif name == 'waist':
        out[Y < y0 + 3] = 1
    elif name == 'patch':
        out[(np.abs(X - (x0 + 4)) < 2) & (np.abs(Y - (y0 + 8)) < 2)] = 1
    elif name == 'chevron':
        out[np.abs((Y - y0 - 6) - np.abs(X - cx) * 0.6) < 1.1] = 1
    elif name in ('hibiscus', 'koi', 'palms'):
        r = np.random.default_rng({'hibiscus': 3, 'koi': 5, 'palms': 7}[name])
        for _ in range(7):
            c = (r.uniform(x0, x1), r.uniform(y0, y1))
            if name == 'hibiscus':
                for a in range(5):
                    ang = a * 2 * np.pi / 5
                    out[ellipse(W, H, (c[0] + 1.6 * np.cos(ang), c[1] + 1.6 * np.sin(ang)), 1.3, 1.3)] = 1
                out[ellipse(W, H, c, .8, .8)] = 2
            elif name == 'koi':
                out[ellipse(W, H, c, 2.6, 1.3)] = 1; out[ellipse(W, H, (c[0] - 0.8, c[1]), .9, .9)] = 2
            else:
                out[capsule(W, H, (c[0], c[1] + 3), (c[0] + .6, c[1] - 1), .5)] = 2
                for a in (-1, 1):
                    out[capsule(W, H, (c[0] + .6, c[1] - 1), (c[0] + .6 + 2.6 * a, c[1] + .4), .6)] = 1
    elif name == 'check':
        out[((xi // 2 + yi // 2) % 2) == 0] = 1
    elif name == 'plaid':
        out[(xi % 5 == 0) | (yi % 5 == 0)] = 1; out[(xi % 5 == 0) & (yi % 5 == 0)] = 2
    elif name == 'waves':
        out[np.abs(((Y + 1.4 * np.sin(X * 0.9)) % 5) - 2.5) < .6] = 1
    elif name == 'polka':
        out[((xi % 4) == 1) & ((yi % 4) == 1)] = 1
        out[((xi % 4) == 3) & ((yi % 4) == 3)] = 1
    elif name == 'pinstripe':
        out[(xi % 3) == 0] = 1
    elif name == 'tiedye':
        d = np.hypot(X - cx, (Y - (y0 + y1) / 2) * 0.8)
        k = (np.floor(d / 2.2) % 3).astype(int)
        out[k == 1] = 1; out[k == 2] = 2
    elif name == 'leopard':
        b = blobs(16, .9, 1.6, 11)
        out[b] = 2; out[edge_ring(b) & m] = 1
    elif name == 'camo':
        out[blobs(9, 2.6, 4.4, 21)] = 1; out[blobs(8, 2.2, 3.6, 22)] = 2; out[blobs(6, 1.6, 2.8, 23)] = 3
        out = out[np.clip((yi // 2) * 2, 0, H - 1), np.clip((xi // 2) * 2, 0, W - 1)]   # chunky 2px clusters
    elif name in ('sunset', 'lava', 'aurora', 'holo'):
        k = np.clip((v * 4).astype(int), 0, 3) if name != 'holo' else ((xi + yi) // 3) % 4
        if name == 'aurora':
            k = np.clip(((v + 0.25 * np.sin(X * .5)) * 4).astype(int), 0, 3)
        out[m] = (5 + k[m]).astype(np.uint8)
    elif name == 'split':
        out[X > cx] = 1
    elif name == 'bands3':
        out[(np.floor(v * 6) % 2) == 1] = 1
    elif name == 'bolt':
        pts = [(cx - 3, y0 + 1), (cx + 1, y0 + 1), (cx - 1, y0 + 6), (cx + 3, y0 + 6), (cx - 3, y1 - 1), (cx - 1, y0 + 9), (cx - 4, y0 + 9)]
        out[polygon(W, H, pts)] = 1
    elif name == 'teeth':
        out[(Y - y0) < (2.5 - np.abs(((X - x0) % 4) - 2) * 1.2) + 1] = 2
    elif name == 'flames':
        f = (y1 - Y) < (4 + 2.5 * np.abs(np.sin(X * 0.8)) + 1.5 * np.sin(X * 2.1))
        out[f] = 1; out[f & ((y1 - Y) < 2.5 + np.abs(np.sin(X * 0.8)))] = 2
    elif name == 'circuit':
        out[((xi % 6) == 0) & ((yi % 2) == 0)] = 1; out[((yi % 6) == 3) & ((xi % 3) != 0)] = 1
        out[((xi % 6) == 0) & ((yi % 6) == 3)] = 2
    elif name == 'stars':
        r = np.random.default_rng(9)
        for _ in range(9):
            c = (int(r.uniform(x0, x1)), int(r.uniform(y0, y1)))
            for dx, dy in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
                if 0 <= c[1] + dy < H and 0 <= c[0] + dx < W:
                    out[c[1] + dy, c[0] + dx] = 1 if (dx, dy) != (0, 0) else 2
    elif name == 'pocket':
        out[edge_ring(polygon(W, H, [(cx + 2, y0 + 5), (cx + 7, y0 + 5), (cx + 7, y0 + 10), (cx + 2, y0 + 10)])) & m] = 1
    elif name == 'tide-chart':
        out[np.abs(Y - (y0 + (y1 - y0) * 0.45 + 3.0 * np.sin(X * 0.5))) < .6] = 1
        out[(np.abs(Y - (y0 + (y1 - y0) * 0.7 + 2.0 * np.sin(X * 0.5 + 1.5))) < .5)] = 2
    elif name == 'tigerstripe':
        out[np.abs(((X * 0.9 + 3 * np.sin(Y * 0.35)) % 6) - 3) < 0.9] = 1
    elif name == 'pixel':
        r = np.random.default_rng(31)
        cells = r.random(((H + 2) // 2, (W + 2) // 2))
        c2 = cells[yi // 2, xi // 2]
        out[c2 > 0.72] = 1; out[c2 < 0.12] = 2
    elif name == 'pier':
        py = y0 + (y1 - y0) * 0.45
        out[(np.abs(Y - py) < 0.8) & (np.abs(X - cx) < 7)] = 1
        for px in range(-6, 7, 3):
            out[(np.abs(X - (cx + px)) < 0.5) & (Y > py) & (Y < py + 4)] = 1
        out[np.abs(Y - (py + 5 + 0.8 * np.sin(X))) < .5] = 2
    elif name == 'crown':
        out[polygon(W, H, [(cx - 5, y0 + 11), (cx - 5, y0 + 5), (cx - 2.5, y0 + 8), (cx, y0 + 4), (cx + 2.5, y0 + 8), (cx + 5, y0 + 5), (cx + 5, y0 + 11)])] = 1
    elif name == 'cord':
        out[(xi % 2) == 0] = 3
    elif name == 'patchwork':
        r = np.random.default_rng(41)
        for _ in range(6):
            c = (r.uniform(x0, x1), r.uniform(y0, y1)); w2 = r.uniform(2, 3.5)
            pm = (np.abs(X - c[0]) < w2) & (np.abs(Y - c[1]) < w2)
            out[pm] = 1 + (_ % 2); out[edge_ring(pm) & m] = 3
    elif name == 'sandbar':
        out[np.abs(((Y + 0.5 * X) % 7) - 3.5) < 1.2] = 1
    elif name == 'cliff':
        out[Y > y0 + (y1 - y0) * (0.55 + 0.15 * np.sin(X * 0.7) + 0.1 * np.sin(X * 1.9))] = 1
    out[~m] = 0
    return out


def apply_pattern(L, m, name):
    p = pattern(name, m, None)
    if not p.any():
        return
    t = L.i.copy()
    tone = np.where(t >= BASE['main'], (t - BASE['main']) % 4, 1).astype(np.uint8)
    for val, slot in ((1, 'acc'), (2, 'acc2'), (4, 'panel')):
        k = (p == val) & m
        L.i[k] = BASE[slot] + np.minimum(3, tone[k])
    k = (p == 3) & m
    L.i[k] = BASE['main'] + 3
    for s in range(4):
        k = (p == 5 + s) & m
        L.i[k] = BASE['acc'] + s if s < 3 else BASE['acc2'] + 1


# ------------------------------------------------------------------ layers

def draw_shadow(J):
    L = IdxLayer()
    k = 1 - min(1, J['lift'] / 8)
    L.set(ellipse(W, H, (32, GROUND + 1.2), 14 * k + 3, 2.4), SHADOW)
    return L


def draw_body(J):
    L = IdxLayer()
    # legs, torso, arms, neck, head: each shaded on its own; rims where parts overlap use skin tone 3
    sep = BASE['skin'] + 3
    for s in 'LR':
        L.part(limb(J, 'hip' + s, 'kn' + s, 'an' + s, LEG_R), 'skin', sep=sep)
    for s in 'LR':
        L.part(foot_mask(J, s), 'skin', sep=sep)
    t = torso(J)
    L.part(t, 'skin', sep=sep)
    # one soft chest shadow line on a bare torso (no anatomy noise)
    sx, sy = J['shL']
    L.tone(capsule(W, H, (32 + 1, sy + 10), (32 + 6, sy + 10), .45), 'skin', 2)
    L.part(capsule(W, H, J['neck'], (J['head'][0], J['head'][1] + 7), 3.3), 'skin', tone_bias=1)
    for s in 'LR':
        L.part(limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=1.85), 'skin', sep=sep)
        L.part(hand_mask(J, s), 'skin', sep=sep)
    hx, hy = J['head']
    with head_space(J):
        hm = head_mask(J)
        for d in (-1, 1):
            L.part(ellipse(W, H, (hx + d * 7.9, hy + 1.5), 1.5, 2.3), 'skin', tone_bias=1)
        L.part(hm, 'skin', lo=1)
        X, Y = lib.grid(W, H)
        # cast shadow under the chin onto the neck
    chin = to_px(J, hx, hy + 9.6)[1]
    neck_sh = (L.i > 0) & ~hm & (np.arange(H)[:, None] >= chin) & (np.arange(H)[:, None] < chin + 2) & (np.abs(np.arange(W)[None, :] + .5 - hx) < 4)
    L.i[neck_sh] = BASE['skin'] + 2
    return L.outline()


def draw_face(J):
    """Eyes, brows, nose, mouth: its own layer so blinks and expressions swap without redrawing the body.
    Style: dark 1x2 eyes (no whites), short brows, one nose pixel on the shadow side, a 2px mouth in deep skin."""
    L = IdxLayer()
    hx, hy = J['head']
    for d in (-1, 1):
        x, y = to_px(J, hx + d * 3.0, hy + 1.2)
        if J['eyes'] == 'open':
            L.i[y:y + 2, x] = 1
        else:
            L.i[y + 1, x - (1 if d < 0 else 0):x + (1 if d < 0 else 2)] = 1
        bx = x - 1 if d < 0 else x
        L.i[y - 2, bx:bx + 2] = BASE['hair'] + 3
    nx, ny = to_px(J, hx + 0.6, hy + 4.2)
    L.i[ny, nx] = BASE['skin'] + 2
    mx, my = to_px(J, hx, hy + 6.6)
    if J['mouth'] == 'flat':
        L.i[my, mx - 1:mx + 1] = BASE['skin'] + 3
    elif J['mouth'] == 'smile':
        L.i[my, mx - 1:mx + 1] = BASE['skin'] + 3
        L.i[my - 1, mx - 2] = BASE['skin'] + 3; L.i[my - 1, mx + 1] = BASE['skin'] + 3
    else:
        L.i[my - 1:my + 1, mx - 1:mx + 1] = MOUTH
    return L


HAIR_STYLES = ['buzz', 'crop', 'mop', 'long', 'curly', 'bun', 'mullet', 'dreads', 'afro', 'ponytail', 'shaved', 'braids']


def draw_hair(J, style, back=False):
    L = IdxLayer()
    hx, hy = J['head']
    X, Y = lib.grid(W, H)
    cap = ellipse(W, H, (hx, hy - 1.5), 8.4, 8.2) & (Y < hy - 1.2)
    if back:
        if style == 'ponytail':
            m = capsule(W, H, (hx + 5.5, hy - 4), (hx + 9.5, hy + 12), 2.2, 1.4)
            L.part(m, 'hair', tone_bias=1)
            return L.outline()
        if style in ('long', 'mullet', 'dreads', 'braids'):
            depth = {'long': 20, 'mullet': 15, 'dreads': 22, 'braids': 21}[style]
            m = polygon(W, H, [(hx - 9, hy - 2), (hx + 9, hy - 2), (hx + 9.5, hy + depth), (hx - 9.5, hy + depth)])
            if style == 'dreads':
                m &= ((np.floor(X) % 3) != 0) | (Y < hy + 4)
            if style == 'braids':
                m = capsule(W, H, (hx - 7.5, hy), (hx - 8.5, hy + 20), 1.6) | capsule(W, H, (hx + 7.5, hy), (hx + 8.5, hy + 20), 1.6)
            L.part(m, 'hair', tone_bias=1)
        elif style == 'bun':
            pass
        return L.outline() if L.i.any() else L
    if style == 'buzz':
        m = ellipse(W, H, (hx, hy - 1.2), 7.9, 7.9) & (Y < hy - 2.5)
        L.part(m, 'hair', tone_bias=1)
        L.i[m & ((np.floor(X) * 2 + np.floor(Y) * 3) % 7 == 0)] = BASE['hair'] + 2
    elif style == 'crop':
        m = cap.copy()
        m |= polygon(W, H, [(hx - 8, hy - 3), (hx + 4, hy - 4), (hx + 1, hy - 1.5), (hx - 5, hy - 1)])
        L.part(m, 'hair')
    elif style == 'mop':
        m = ellipse(W, H, (hx, hy - 2.5), 9.4, 8.4) & (Y < hy - 0.5)
        fringe = (Y > hy - 3.5) & (np.abs(X - hx) < 7.0)
        m &= ~(fringe & (Y > hy - 2.2 + np.abs(X - hx) * 0.12))
        for d in (-1, 1):   # side tufts: two chunky locks over the ears
            m |= ellipse(W, H, (hx + d * 8.4, hy + 0.2), 2.0, 3.6)
            m |= ellipse(W, H, (hx + d * 9.4, hy + 3.2), 1.2, 1.6)
        L.part(m, 'hair', hi=1)
    elif style == 'long':
        m = ellipse(W, H, (hx, hy - 2), 9.0, 8.2) & (Y < hy - 0.5)
        m |= capsule(W, H, (hx - 8.3, hy - 1), (hx - 8.8, hy + 13), 1.8) | capsule(W, H, (hx + 8.3, hy - 1), (hx + 8.8, hy + 13), 1.8)
        m &= ~((Y > hy - 3) & (np.abs(X - hx) < 6.3))
        L.part(m, 'hair')
    elif style == 'curly':
        m = M()
        for k in range(11):
            a = np.pi * (1.05 + k * 0.09)
            m |= ellipse(W, H, (hx + 8.3 * np.cos(a), hy - 2 + 8.0 * np.sin(a)), 2.6, 2.6)
        m |= ellipse(W, H, (hx, hy - 4.5), 8.0, 6.5)
        m &= Y < hy + 1
        m &= ~((Y > hy - 3) & (np.abs(X - hx) < 6))
        L.part(m, 'hair')
        L.i[m & ((np.floor(X) * 3 + np.floor(Y) * 5) % 7 == 0)] = BASE['hair'] + 2
    elif style == 'bun':
        m = cap | ellipse(W, H, (hx + 0.5, hy - 10.5), 3.6, 3.0)
        L.part(m, 'hair')
    elif style == 'mullet':
        m = cap | ellipse(W, H, (hx - 8.2, hy + 0.5), 1.5, 3.0) | ellipse(W, H, (hx + 8.2, hy + 0.5), 1.5, 3.0)
        L.part(m, 'hair')
    elif style == 'afro':
        m = ellipse(W, H, (hx, hy - 4.5), 12.0, 10.5) & (Y < hy + 2.5)
        m &= ~((Y > hy - 3) & (np.abs(X - hx) < 6.2))
        L.part(m, 'hair')
        L.i[m & ((np.floor(X) * 5 + np.floor(Y) * 3) % 7 == 0)] = BASE['hair'] + 2
    elif style == 'ponytail':
        m = cap | ellipse(W, H, (hx + 6.0, hy - 6.0), 2.0, 2.0)
        L.part(m, 'hair')
        L.i[m & (np.abs(X - (hx + 4.6)) < .6) & (np.abs(Y - (hy - 5)) < 1.5)] = BASE['acc'] + 1 if False else BASE['hair'] + 3
    elif style == 'shaved':
        m = ellipse(W, H, (hx, hy - 1.0), 7.8, 7.8) & (Y < hy - 3.0)
        L.set(m & ((np.floor(X) + np.floor(Y)) % 2 == 0), BASE['hair'] + 2)
        return L
    elif style == 'braids':
        m = cap.copy()
        L.part(m, 'hair')
        L.i[m & (np.abs(X - hx) < .5)] = BASE['hair'] + 3
        for d in (-1, 1):
            bm = capsule(W, H, (hx + d * 7.8, hy - 1), (hx + d * 8.6, hy + 19), 1.5)
            L.part(bm, 'hair', tone_bias=0)
            for k in range(0, 20, 3):
                L.i[bm & (np.abs(Y - (hy + k)) < .5)] = BASE['hair'] + 3
    elif style == 'dreads':
        m = cap.copy()
        for d in (-1, 1):
            for k in range(3):
                m |= capsule(W, H, (hx + d * (5 + k * 1.4), hy - 3), (hx + d * (6.5 + k * 1.5), hy + 6 + k), 0.9)
        L.part(m, 'hair')
    return L.outline()


HEADWEAR = ['beanie', 'cap', 'band', 'hood', 'bucket', 'visor', 'trucker', 'straw', 'shark']


def draw_head(J, kind, pat=None):
    L = IdxLayer()
    hx, hy = J['head']
    X, Y = lib.grid(W, H)
    if kind == 'beanie':
        # fitted cuffed beanie sitting low on the brow, slight slouch to the back (no pom: cleaner silhouette)
        m = (ellipse(W, H, (hx + 0.4, hy - 3.2), 8.9, 8.2) | ellipse(W, H, (hx + 2.2, hy - 6.2), 7.2, 6.2)) & (Y < hy - 1.6)
        L.part(m, 'main', hi=1)
        cuff = m & (Y > hy - 5.4)
        L.tone(cuff, 'main', 1)
        L.i[edge_ring(cuff) & m & (Y < hy - 5)] = BASE['main'] + 2
        L.i[m & ~cuff & ((np.floor(X) - np.floor(hx)) % 4 == 1) & (Y > hy - 9)] = BASE['main'] + 2   # 3 knit ribs only
        if pat:
            apply_pattern(L, m & ~cuff, pat)
    elif kind == 'cap':
        crown = ellipse(W, H, (hx, hy - 3), 8.6, 7.6) & (Y < hy - 2.2)
        L.part(crown, 'main')
        brim = ellipse(W, H, (hx, hy - 2.4), 9.6, 2.3) & (Y > hy - 3.2)
        L.part(brim, 'main', tone_bias=1)
        L.i[np.abs(X - hx) < .5] = np.where(crown[np.abs(X - hx) < .5], BASE['main'] + 2, L.i[np.abs(X - hx) < .5])
        L.part(ellipse(W, H, (hx, hy - 6.5), 2.2, 1.6), 'acc')
    elif kind == 'band':
        m = ellipse(W, H, (hx, hy - 1), 8.3, 8.3) & (Y > hy - 6.2) & (Y < hy - 3.6)
        L.part(m, 'main', deep=False)
        if pat:
            apply_pattern(L, m, pat)
    elif kind == 'hood':
        outer = ellipse(W, H, (hx, hy), 9.6, 10.5) | capsule(W, H, J['neck'], (hx, hy + 8), 5.0)
        face = ellipse(W, H, (hx, hy + 2.4), 6.4, 7.4)
        L.part(outer & ~face, 'main')
        L.i[edge_ring(face) & outer] = BASE['main'] + 3
    elif kind == 'trucker':
        crown = ellipse(W, H, (hx, hy - 3.4), 8.8, 8.0) & (Y < hy - 2.2)
        L.part(crown, 'acc')
        L.part(crown & (Y > hy - 9.5) & (np.abs(X - hx) < 6.5), 'main', deep=False)
        brim = ellipse(W, H, (hx, hy - 2.4), 9.8, 2.4) & (Y > hy - 3.2)
        L.part(brim, 'acc', tone_bias=1)
        L.i[crown & ((np.floor(X) + np.floor(Y)) % 2 == 0) & ~((Y > hy - 9.5) & (np.abs(X - hx) < 6.5))] = BASE['acc'] + 2
    elif kind == 'straw':
        crown = ellipse(W, H, (hx, hy - 5), 7.2, 5.6) & (Y < hy - 3.6)
        brim = ellipse(W, H, (hx, hy - 3.2), 14.5, 2.8)
        L.part(brim, 'main', tone_bias=0)
        L.part(crown, 'main')
        L.i[(brim | crown) & ((np.floor(X) + np.floor(Y) * 2) % 4 == 0)] = BASE['main'] + 2
        L.i[crown & (Y > hy - 5.6) & (Y < hy - 4.2)] = BASE['acc'] + 1
    elif kind == 'shark':
        m = ellipse(W, H, (hx, hy - 2.5), 9.0, 8.8) & (Y < hy - 1.0)
        fin = polygon(W, H, [(hx - 2.5, hy - 10), (hx + 2.5, hy - 10.5), (hx + 1.0, hy - 17.5)])
        L.part(m | fin, 'main')
        L.i[m & (Y > hy - 4.5)] = BASE['acc'] + 1
        for d in (-4.5, 4.5):
            L.set(ellipse(W, H, (hx + d, hy - 6.5), 1.0, 1.0), 1)
        L.i[m & (Y > hy - 3.5) & (Y < hy - 2.2) & ((np.floor(X) % 2) == 0)] = 1     # teeth line
    elif kind == 'bucket':
        crown = ellipse(W, H, (hx, hy - 4), 7.6, 6.4) & (Y < hy - 3)
        brim = polygon(W, H, [(hx - 8.2, hy - 4.5), (hx + 8.2, hy - 4.5), (hx + 11, hy - 1.2), (hx - 11, hy - 1.2)])
        L.part(brim, 'main', tone_bias=1)
        L.part(crown, 'main')
        L.i[crown & (Y > hy - 5.5) & (Y < hy - 4)] = BASE['acc'] + 1
    elif kind == 'visor':
        band = ellipse(W, H, (hx, hy - 1), 8.3, 8.3) & (Y > hy - 6) & (Y < hy - 4)
        brim = ellipse(W, H, (hx, hy - 3.5), 8.8, 2.2) & (Y > hy - 4.2)
        L.part(band, 'main', deep=False)
        L.part(brim, 'main', tone_bias=1)
    return L.outline()


def draw_neck(J, kind):
    """Necklaces and other neck pieces (shell necklace, gold chain, bead string)."""
    L = IdxLayer()
    nx, ny = J['neck']
    sx, sy = J['shL']
    X, Y = lib.grid(W, H)
    curve = np.abs(Y - (sy + 1.0 + 0.09 * (X - nx) ** 2)) < 0.55
    curve &= np.abs(X - nx) < 6.2
    if kind == 'shell':
        L.set(curve, BASE['acc2'] + 3)
        L.set(curve & ((np.floor(X) % 3) == 0), BASE['acc'] + 1)
        L.set((np.abs(X - nx) < 1.0) & (Y > sy + 1.6) & (Y < sy + 3.6), BASE['acc'] + 0)
        L.set((np.abs(X - nx - .5) < .5) & (Y > sy + 2.6) & (Y < sy + 3.6), BASE['acc'] + 2)
    elif kind == 'chain':
        L.set(curve, BASE['acc'] + 1)
        L.set(curve & ((np.floor(X) % 3) == 0), BASE['acc'] + 0)
        L.set(ellipse(W, H, (nx, sy + 2.2), 1.0, 1.2), BASE['acc'] + 1)
    elif kind == 'cord':
        L.set(curve, BASE['acc'] + 2)
        L.set(ellipse(W, H, (nx, sy + 2.2), 0.9, 1.0), BASE['acc2'] + 1)
    elif kind == 'tooth':
        L.set(curve, BASE['acc2'] + 3)
        L.set(polygon(W, H, [(nx - 1.2, sy + 1.4), (nx + 1.2, sy + 1.4), (nx, sy + 5)]), BASE['acc'] + 0)
    elif kind == 'pendant':
        L.set(curve, BASE['acc2'] + 2)
        pend = polygon(W, H, [(nx, sy + 1.2), (nx + 2.0, sy + 3.2), (nx, sy + 5.2), (nx - 2.0, sy + 3.2)])
        L.part(pend, 'acc', deep=False)
    elif kind == 'beads':
        for k in range(-5, 6, 2):
            L.set(ellipse(W, H, (nx + k, sy + 1.0 + 0.09 * k * k), .8, .8), BASE['acc' if k % 4 else 'acc2'] + 1)
    return L


def draw_eyewear(J, kind):
    L = IdxLayer()
    hx, hy = J['head']
    X, Y = lib.grid(W, H)
    ey = round(hy + 1)
    if kind == 'shades':
        for cx_ in (hx - 3.0, hx + 3.0):
            lens = (np.abs(X - cx_) < 2.6) & (Y >= ey - 0.5) & (Y < ey + 2.5)
            L.set(lens, BASE['main'] + 3)
            L.set(lens & (Y < ey + 0.5) & (X < cx_), BASE['main'] + 0)
        L.set((np.abs(Y - (ey - 0.2)) < .5) & (np.abs(X - hx) < 7.5), 1)
    elif kind == 'visor':
        band = (np.abs(X - hx) < 7.6) & (Y >= ey - 1) & (Y < ey + 2.6)
        L.part(band, 'main', deep=False)
        L.set(band & (Y < ey) , BASE['main'] + 0)
        L.i[edge_ring(band)] = 1
    elif kind == 'zinc':
        L.set((np.abs(X - hx) < 0.6) & (Y > ey + 0.5) & (Y < ey + 4), BASE['main'] + 0)
        for d in (-1, 1):
            L.set((np.abs(Y - (ey + 2.5)) < .5) & (np.abs(X - (hx + d * 4.5)) < 1.6), BASE['main'] + 1)
    return L


def draw_wrist(J, kind):
    L = IdxLayer()
    s = 'L'                                   # the screen-left wrist (the arm that stays down in every pose)
    a, b = J['el' + s], J['ha' + s]
    p = (a[0] + (b[0] - a[0]) * 0.78, a[1] + (b[1] - a[1]) * 0.78)
    q = (a[0] + (b[0] - a[0]) * 0.9, a[1] + (b[1] - a[1]) * 0.9)
    m = capsule(W, H, p, q, 2.9)
    if kind == 'band':
        L.part(m, 'main', deep=False)
    elif kind == 'watch':
        L.part(m, 'main', deep=False)
        L.set(ellipse(W, H, ((p[0] + q[0]) / 2 + 0.6, (p[1] + q[1]) / 2), 1.3, 1.1), BASE['acc2'] + 0)
    return L.outline()


TOPS = ['tank', 'tee', 'rash', 'vest', 'hoodie', 'longsleeve', 'shirt', 'jacket', 'poncho', 'impact', 'none']


def draw_top(J, kind, pat=None):
    L = IdxLayer()
    if kind == 'none':
        return L
    X, Y = lib.grid(W, H)
    sx, sy = J['shL']; tx, ty = J['shR']
    hem = J['hipL'][1] - 1.5
    body = torso(J, grow=0.6, top=sy - 2.5, bottom=hem)
    if kind == 'tank':
        # deep armholes and a scooped neck; straps over the shoulders
        armholeL = ellipse(W, H, (sx - 1.5, sy + 4.5), 4.0, 7.5)
        armholeR = ellipse(W, H, (tx + 1.5, ty + 4.5), 4.0, 7.5)
        neck = ellipse(W, H, (32, sy - 1), 5.6, 6.5)
        body &= ~armholeL & ~armholeR & ~neck
        L.part(body, 'main', sep=BASE['main'] + 3)
        L.i[edge_ring(neck) & body] = BASE['main'] + 3
    elif kind in ('tee', 'rash', 'hoodie', 'longsleeve', 'shirt', 'jacket'):
        reach = {'tee': 0.55, 'rash': 1.75, 'hoodie': 1.8, 'longsleeve': 1.78, 'shirt': 0.6, 'jacket': 1.8}[kind]
        grow = {'tee': 1.0, 'rash': 0.4, 'hoodie': 1.3, 'longsleeve': 0.8, 'shirt': 1.2, 'jacket': 1.5}[kind]
        if kind in ('shirt', 'jacket'):
            body = torso(J, grow=1.0 if kind == 'shirt' else 1.5, top=sy - 2.8, bottom=hem + (1 if kind == 'shirt' else 2))
        if kind == 'hoodie':
            body = torso(J, grow=1.4, top=sy - 3, bottom=hem + 2)
        neck = ellipse(W, H, (32, sy - 2.5), 4.2, 3.6)
        for s in 'LR':
            L.part(limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=reach, grow=grow) & ~neck, 'main', sep=BASE['main'] + 3, tone_bias=0)
        L.part(body & ~neck, 'main', sep=BASE['main'] + 3)
        L.i[edge_ring(neck) & body] = BASE['main'] + 3
        if kind == 'tee':
            for s in 'LR':
                cuff = limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=reach, grow=grow) & ~limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=reach - 0.1, grow=grow)
                L.i[cuff & (L.i > 0)] = BASE['main'] + 2
        if kind == 'hoodie':
            hood = ellipse(W, H, (32, sy - 1.2), 8.2, 3.6) & ~ellipse(W, H, (32, sy - 2), 4.4, 2.6)
            L.part(hood, 'main', tone_bias=1)
            pocket = polygon(W, H, [(26, hem - 8), (38, hem - 8), (40, hem - 1), (24, hem - 1)])
            L.i[edge_ring(pocket) & body] = BASE['main'] + 3
            for d in (-2, 2):
                L.set(capsule(W, H, (32 + d, sy + 0.5), (32 + d, sy + 6), .45), BASE['acc'] + 1)
            for s in 'LR':
                cuff = limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=reach, grow=grow) & ~limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=reach - 0.12, grow=grow)
                L.i[cuff & (L.i > 0)] = BASE['main'] + 2
            L.i[(Y > hem) & body] = BASE['main'] + 2
        if kind == 'rash':
            L.i[edge_ring(neck) & body] = BASE['acc'] + 1
        if kind == 'longsleeve':
            for s_ in 'LR':
                cuff = limb(J, 'sh' + s_, 'el' + s_, 'ha' + s_, ARM_R, t_end=reach, grow=grow) & ~limb(J, 'sh' + s_, 'el' + s_, 'ha' + s_, ARM_R, t_end=reach - 0.1, grow=grow)
                L.i[cuff & (L.i > 0)] = BASE['main'] + 2
        if kind in ('shirt', 'jacket'):
            collar = (polygon(W, H, [(32 - 5.5, sy - 2.5), (32 - 0.5, sy + 3.5), (32 - 3.5, sy + 4)]) |
                      polygon(W, H, [(32 + 5.5, sy - 2.5), (32 + 0.5, sy + 3.5), (32 + 3.5, sy + 4)]))
            L.part(collar, 'main', tone_bias=-1, deep=False)
            L.i[edge_ring(collar) & (L.i > 0) & ~collar] = BASE['main'] + 3
            placket = body & (np.abs(X - 32) < 0.6) & (Y > sy + 3)
            if kind == 'shirt':
                L.set(placket, BASE['main'] + 2)
                for by in range(int(sy + 6), int(hem), 4):
                    L.set(ellipse(W, H, (32, by + .5), .6, .6), BASE['acc2'] + 0)
            else:
                L.set(body & (np.abs(X - 32) < 1.0) & (Y > sy + 3), BASE['main'] + 3)
                L.set(body & (np.abs(X - 32) < .5) & (Y > sy + 3) & ((np.floor(Y) % 2) == 0), BASE['acc2'] + 1)
                L.i[(Y > hem) & body] = BASE['main'] + 2
    elif kind == 'poncho':
        cloak = polygon(W, H, [(32 - 6, sy - 3.5), (32 + 6, sy - 3.5), (tx + 7.5, hem - 2), (tx + 6, hem + 1.5),
                                (sx - 6, hem + 1.5), (sx - 7.5, hem - 2)])
        neck = ellipse(W, H, (32, sy - 2.5), 4.0, 3.4)
        L.part(cloak & ~neck, 'main', sep=BASE['main'] + 3)
        hood = ellipse(W, H, (32, sy - 1.4), 8.6, 3.4) & ~ellipse(W, H, (32, sy - 2.2), 4.6, 2.4)
        L.part(hood, 'main', tone_bias=1)
        L.i[cloak & (Y > hem) & ((np.floor(X) % 2) == 0)] = BASE['acc'] + 1     # fringe
        if pat == 'stripe':
            for k in (0.35, 0.6):
                L.i[cloak & (np.abs(Y - (sy + (hem - sy) * k)) < 1.0)] = BASE['acc'] + 1
            pat = None
    elif kind == 'impact':
        armholeL = ellipse(W, H, (sx - 1.0, sy + 3.5), 3.0, 6.0)
        armholeR = ellipse(W, H, (tx + 1.0, ty + 3.5), 3.0, 6.0)
        neck = ellipse(W, H, (32, sy - 2.5), 4.2, 3.6)
        vest = torso(J, grow=1.8, top=sy - 3, bottom=hem - 1) & ~armholeL & ~armholeR & ~neck
        L.part(vest, 'main', sep=BASE['main'] + 3)
        for k in range(1, 4):
            L.i[vest & (np.abs(Y - (sy + k * (hem - sy) / 4)) < .5)] = BASE['main'] + 3
        L.set(vest & (np.abs(Y - (hem - 6)) < 1.2) & (np.abs(X - 32) < 8), BASE['acc'] + 1)
        L.set(ellipse(W, H, (32, hem - 6), 1.4, 1.2), BASE['acc2'] + 0)
    elif kind == 'vest':
        armholeL = ellipse(W, H, (sx - 1.0, sy + 3.5), 3.2, 6.5)
        armholeR = ellipse(W, H, (tx + 1.0, ty + 3.5), 3.2, 6.5)
        neck = ellipse(W, H, (32, sy - 2.5), 4.2, 3.6)
        body &= ~armholeL & ~armholeR & ~neck
        L.part(body, 'main', sep=BASE['main'] + 3)
        L.set(body & (np.abs(X - 32) < .5) & (Y > sy), BASE['acc'] + 1)
    if pat:
        apply_pattern(L, L.i > 0, pat)
    return L.outline()


BOTTOMS = ['long', 'mid', 'short', 'pro', 'cargo', 'jeans', 'walkshorts', 'sweats', 'none']


def draw_bottoms(J, kind, pat=None):
    L = IdxLayer()
    if kind == 'none':
        return L
    X, Y = lib.grid(W, H)
    waist = J['hipL'][1] - 6.0
    kind = {'cargos': 'cargo', 'pants': 'jeans'}.get(kind, kind)
    reach = {'long': 1.18, 'mid': 0.95, 'short': 0.6, 'pro': 1.05, 'cargo': 1.97, 'jeans': 1.88, 'walkshorts': 0.92, 'sweats': 1.86}[kind]
    grow = {'long': 1.5, 'mid': 1.5, 'short': 1.4, 'pro': 1.1, 'cargo': 2.3, 'jeans': 1.2, 'walkshorts': 1.3, 'sweats': 1.9}[kind]
    hips = torso(J, grow=0.9, top=waist, bottom=J['hipL'][1] + 4)
    legs = []
    for s in 'LR':
        lm = limb(J, 'hip' + s, 'kn' + s, 'an' + s, LEG_R, t_end=reach, grow=grow)
        if kind in ('cargo', 'sweats'):    # baggy: the leg widens and pools over the shoe
            ax, ay = J['an' + s]
            d = -1 if s == 'L' else 1
            lm |= polygon(W, H, [(ax - 5.0, ay - 14), (ax + 5.0, ay - 14), (ax + 5.6 + d * .6, ay + 3.2), (ax - 5.6 + d * .6, ay + 3.2)])
            lm |= limb(J, 'hip' + s, 'kn' + s, 'an' + s, LEG_R, t_end=1.2, grow=grow + .3)
        legs.append(lm & ~inseam(J, 1.0))
    L.part(hips, 'main')
    for lm in legs:
        L.part(lm, 'main', sep=BASE['main'] + 3)
    # crotch seam and fly
    hx = (J['hipL'][0] + J['hipR'][0]) / 2
    L.set(capsule(W, H, (hx, waist + 2), (hx, J['hipL'][1] + 3), .4) & (L.i > 0), BASE['main'] + 3)
    allm = L.i > 0
    if pat:
        apply_pattern(L, allm, pat)
    # waistband
    band = allm & (Y < waist + 2)
    L.i[band] = BASE['main'] + 2
    if kind in ('long', 'mid', 'short', 'pro'):
        # lace-up fly
        L.set(capsule(W, H, (hx, waist + 0.5), (hx - 1.2, waist + 3.5), .4), BASE['acc2'] + 0)
        L.set(capsule(W, H, (hx, waist + 0.5), (hx + 1.2, waist + 3.5), .4), BASE['acc2'] + 0)
    if kind == 'pro':
        for s, lm in zip('LR', legs):
            d = -1 if s == 'L' else 1
            notch = ellipse(W, H, (J['kn' + s][0] + d * 4.5, J['kn' + s][1] - 1), 2.6, 3.4)
            L.i[notch & lm] = 0
    if kind == 'cargo':
        for s in 'LR':
            kx, ky = J['kn' + s]
            d = -1 if s == 'L' else 1
            pocket = polygon(W, H, [(kx + d * 1.5, ky - 8), (kx + d * 6.5, ky - 8), (kx + d * 6.5, ky - 1), (kx + d * 1.5, ky - 1)])
            pocket &= allm
            L.i[edge_ring(pocket) & allm] = BASE['main'] + 3
            L.i[pocket & (Y < ky - 7.5)] = BASE['main'] + 2
        for s in 'LR':   # two stacked folds where the hem pools (no solid cuff band)
            ax, ay = J['an' + s]
            for fy, fx, ln in ((ay - 4, ax - 2, 3), (ay - 1, ax + 1, 3)):
                L.i[allm & (np.abs(Y - fy) < .5) & (X > fx - ln / 2) & (X < fx + ln / 2)] = BASE['main'] + 3
        # belt
        L.i[band] = BASE['acc'] + 2
        L.set(band & (np.abs(X - hx) < 1.6), BASE['acc2'] + 0)
    if kind == 'walkshorts':
        for s_, lm in zip('LR', legs):
            inner = limb(J, 'hip' + s_, 'kn' + s_, 'an' + s_, LEG_R, t_end=reach - 0.12, grow=grow)
            L.i[lm & ~inner & ~hips] = BASE['main'] + 2
        L.i[band] = BASE['main'] + 3
        for bx in (-6, -2, 2, 6):
            L.set(band & (np.abs(X - (hx + bx)) < .5), BASE['main'] + 1)
    if kind == 'sweats':
        for s_ in 'LR':
            cuffy = J['an' + s_][1]
            L.i[allm & (Y > cuffy - 2.5) & (np.abs(X - J['an' + s_][0]) < 6)] = BASE['main'] + 3
        L.set(capsule(W, H, (hx - 1.2, waist + 1), (hx - 1.6, waist + 5), .4) | capsule(W, H, (hx + 1.2, waist + 1), (hx + 1.6, waist + 5), .4), BASE['acc2'] + 0)
    if kind == 'jeans':
        L.i[edge_ring(ellipse(W, H, (hx - 6, waist + 3), 3, 2.2)) & allm & (Y > waist + 1.5)] = BASE['main'] + 3
        L.i[edge_ring(ellipse(W, H, (hx + 6, waist + 3), 3, 2.2)) & allm & (Y > waist + 1.5)] = BASE['main'] + 3
    if kind in ('long', 'mid', 'short'):
        # hem line
        for s, lm in zip('LR', legs):
            inner = limb(J, 'hip' + s, 'kn' + s, 'an' + s, LEG_R, t_end=reach - 0.08, grow=grow)
            L.i[lm & ~inner & ~hips] = BASE['main'] + 2
    return L.outline()


SUITS = ['full', 'spring', 'none']


def draw_suit(J, kind, pat=None):
    L = IdxLayer()
    if kind == 'none':
        return L
    arm = 1.82 if kind == 'full' else 0.42
    leg = 1.93 if kind == 'full' else 0.62
    for s in 'LR':
        L.part(limb(J, 'hip' + s, 'kn' + s, 'an' + s, LEG_R, t_end=leg, grow=0.4), 'main', sep=BASE['main'] + 3)
    sx, sy = J['shL']
    body = torso(J, grow=0.4, top=sy - 2.5)
    neck = ellipse(W, H, (32, sy - 3.2), 3.6, 3.0)
    collar = capsule(W, H, J['neck'], (32, sy - 4), 3.6) & ~ellipse(W, H, (32, sy - 6), 3, 3)
    L.part(body & ~neck, 'main')
    L.part(collar, 'main', tone_bias=1)
    for s in 'LR':
        L.part(limb(J, 'sh' + s, 'el' + s, 'ha' + s, ARM_R, t_end=arm, grow=0.35), 'main', sep=BASE['main'] + 3)
    allm = L.i > 0
    # chest panel + side seams in panel colour
    X, Y = lib.grid(W, H)
    chest = body & (Y < sy + 6) & (Y > sy - 1)
    L.i[chest] = BASE['panel'] + 1
    L.i[edge_ring(chest) & body & (Y > sy + 5)] = BASE['panel'] + 3
    if pat:
        apply_pattern(L, allm & ~chest, pat)
    return L.outline()


FEET = ['bare', 'sandals', 'sneakers', 'booties', 'boots', 'low', 'split', 'high']


def draw_feet(J, kind):
    L = IdxLayer()
    if kind == 'bare':
        return L
    for s in 'LR':
        f = foot_mask(J, s)
        ax, ay = J['an' + s]
        X, Y = lib.grid(W, H)
        if kind == 'sandals':
            sole = f & (Y > ay + 3.4)
            sole |= ellipse(W, H, (ax + (-1 if s == 'L' else 1) * 0.8, ay + 4.2), 4.4, 1.1)
            L.part(sole, 'main', deep=False)
            strap = capsule(W, H, (ax - 2.2, ay + 2.6), (ax + 2.2, ay + 2.6), .55) & f
            L.set(strap | capsule(W, H, (ax, ay + 1.2), (ax, ay + 2.6), .5), BASE['acc'] + 1)
        elif kind in ('sneakers', 'booties', 'boots', 'low', 'split', 'high'):
            up = {'sneakers': 2, 'booties': 5, 'boots': 8, 'low': 3, 'split': 4, 'high': 9}[kind]
            shoe = f | capsule(W, H, (ax, ay - up), (ax, ay + 1), 3.1 if kind != 'boots' else 3.4)
            L.part(shoe, 'main')
            if kind == 'split':
                d = -1 if s == 'L' else 1
                L.set(capsule(W, H, (ax + d * 1.6, ay + 2.2), (ax + d * 2.2, ay + 4.2), .45) & shoe, 1)
            if kind == 'boots':
                L.set(shoe & (Y > ay + 3.8), BASE['main'] + 3)
                L.set(shoe & (np.abs(Y - (ay - 5)) < .5), BASE['main'] + 2)
                for ly in (ay - 3, ay - 1):
                    L.set(capsule(W, H, (ax - 1.2, ly), (ax + 1.2, ly), .4), BASE['acc'] + 1)
            if kind == 'sneakers':
                L.set(shoe & (Y > ay + 3.6), BASE['acc2'] + 0)
                L.set(shoe & (np.abs(Y - (ay + 0.5)) < .5) & (np.abs(X - ax) < 1.5), BASE['acc'] + 1)
    return L.outline()


# ------------------------------------------------------------------ export

def palette_for(colours):
    """colours: dict slot -> ramp name. Returns a 256*3 palette list and tRNS list."""
    pal = [(0, 0, 0)] * 256
    pal[1] = INK
    for slot, base in BASE.items():
        if slot == 'ink':
            continue
        r = RAMP[colours.get(slot, 'navy')]
        for t in range(4):
            pal[base + t] = r[t]
    pal[EYE] = (255, 255, 255)
    pal[MOUTH] = lib.hexrgb('#7A1E2E')
    pal[SHADOW] = lib.hexrgb('#123A58')
    alpha = [255] * 256
    alpha[0] = 0
    alpha[SHADOW] = 90
    return pal, alpha


def to_indexed(frames, colours):
    """frames: list of (H,W) uint8 index maps -> P-mode strip image with palette + transparency."""
    strip = np.concatenate(frames, axis=1)
    im = Image.fromarray(strip, 'P')
    pal, alpha = palette_for(colours)
    im.putpalette([v for c in pal for v in c])
    im.info['transparency'] = bytes(alpha)
    return im


def to_rgba(idx, colours):
    pal, alpha = palette_for(colours)
    P = np.array(pal, np.uint8)
    A = np.array(alpha, np.uint8)
    out = np.zeros(idx.shape + (4,), np.uint8)
    out[..., :3] = P[idx]
    out[..., 3] = A[idx]
    return out


def composite(layer_maps, colours_per_layer):
    """layer_maps: list of (name, idx) in draw order; returns RGBA ndarray."""
    out = np.zeros((H, W, 4), np.uint8)
    for name, idx in layer_maps:
        rgba = to_rgba(idx, colours_per_layer.get(name, {}))
        m = idx > 0
        a = rgba[..., 3:4].astype(float) / 255
        out[m, :3] = (rgba[m, :3] * a[m] + out[m, :3] * (1 - a[m])).astype(np.uint8)
        out[m, 3] = np.maximum(out[m, 3], rgba[m, 3])
    return out


# ------------------------------------------------------------------ build

DEFAULTS = {'acc': 'gold', 'acc2': 'white', 'panel': 'navy'}
REFERENCE_LOOK = {   # the owner's reference: tank top, camo cargos, beanie, necklace (collection ids)
    'skin': 'skinLight', 'hair': 'mop', 'hairCol': 'hairBlond',
    'top': 'land-tank', 'bottoms': 'land-cargos-camo', 'head': 'land-beanie',
    'neck': 'acc-shell-necklace', 'feet': 'feet-sneakers',
    # recolours the player can choose too (Common/Uncommon items are recolourable): matches the owner's reference
    'colours': {'head': {'main': 'maroon'}, 'feet': {'main': 'black'}},
}


def load_collection():
    """data/collection.json (WS04, the full wearable list) when present, else the snapshot taken from PR #7,
    else the original 96-item catalog."""
    for rel in ('data/collection.json', 'art/cosmetics/collection_snapshot.json'):
        p = os.path.join(lib.ROOT, rel)
        if os.path.exists(p):
            return json.load(open(p))['cosmetics'], rel
    cat = json.load(open(os.path.join(lib.ROOT, 'art', 'cosmetics', 'catalog.json')))
    return cat['items'], 'art/cosmetics/catalog.json'


def look_to_layers(lk):
    """A collection `look` -> [(layer, kind, pattern, colour slots)]. One item can dress several layers."""
    acc = {'acc': lk.get('accCol', DEFAULTS['acc']), 'acc2': lk.get('acc2Col', DEFAULTS['acc2'])}
    out = []
    if lk.get('suit'):
        out.append(('suit', lk['suit'], lk.get('suitPat'), dict(main=lk['suitCol'], panel=lk.get('panelCol', 'navy'), **acc)))
    if lk.get('shorts'):
        out.append(('bottoms', lk['shorts'], lk.get('pat'), dict(main=lk['shortsCol'], panel=lk.get('panelCol', 'navy'), **acc)))
    if lk.get('top'):
        out.append(('top', lk['top'], lk.get('topPat'), dict(main=lk.get('topCol', 'navy'), panel='navy', **acc)))
    if lk.get('head'):
        out.append(('head', lk['head'], None, dict(main=lk.get('hatCol', 'navy'), panel='navy', **acc)))
    if lk.get('landTop'):
        out.append(('top', lk['landTop'], lk.get('landTopPat'), dict(main=lk['landTopCol'], panel='navy', **acc)))
    if lk.get('landBottom'):
        camo = lk.get('landBottomPat') == 'camo'
        # camo is a designed pattern: its blotch colours are fixed (woodland browns/greens); recolouring changes the base
        out.append(('bottoms', lk['landBottom'], lk.get('landBottomPat'),
                    dict(main=lk['landBottomCol'], panel='khaki', acc='camoC' if camo else lk.get('accCol', 'hairBrown'),
                         acc2='camoB' if camo else lk.get('acc2Col', 'gold'))))
    if lk.get('landHead'):
        out.append(('head', lk['landHead'], lk.get('landHeadPat'), dict(main=lk.get('hatCol', 'navy'), panel='navy',
                                                                        acc=lk.get('accCol', 'red'), acc2=lk.get('acc2Col', 'white'))))
    if lk.get('landFeet') and lk['landFeet'] != 'bare':
        out.append(('feet', lk['landFeet'], None, dict(main=lk.get('feetCol', 'black'), acc=lk.get('accCol', 'sand'), acc2='white', panel='navy')))
    if lk.get('booties'):
        out.append(('feet', lk['booties'], None, dict(main=lk.get('bootCol', 'black'), acc='slate', acc2='slate', panel='navy')))
    if lk.get('neck'):
        out.append(('neck', lk['neck'], None, dict(acc=lk.get('neckCol', 'gold'), acc2='cream' if lk.get('neckCol') != 'cream' else 'sand',
                                                   main='navy', panel='navy')))
    if lk.get('face'):
        out.append(('eyewear', lk['face'], None, dict(main=lk.get('faceCol', 'black'), acc='white', acc2='white', panel='navy')))
    if lk.get('wrist'):
        out.append(('wrist', lk['wrist'], None, dict(main=lk.get('wristCol', 'black'), acc='white', acc2='white', panel='navy')))
    return out


def _in_head(f):
    def g(J, *a, **k):
        with head_space(J):
            return f(J, *a, **k)
    g.__name__ = f.__name__
    return g


draw_hair = _in_head(draw_hair)
draw_head = _in_head(draw_head)
draw_eyewear = _in_head(draw_eyewear)

DRAW = {'top': draw_top, 'bottoms': draw_bottoms, 'suit': draw_suit, 'head': draw_head, 'neck': draw_neck, 'feet': draw_feet,
        'eyewear': draw_eyewear, 'wrist': draw_wrist}
NO_PAT = ('neck', 'feet', 'eyewear', 'wrist')


def catalog_to_layers(item):
    """A rig2 catalog item -> list of (layer, kind, pat, colours)."""
    lk = item['look']
    acc = {'acc': lk.get('accCol', DEFAULTS['acc']), 'acc2': lk.get('acc2Col', DEFAULTS['acc2'])}
    c = item['category']
    if c == 'boardshorts':
        return [('bottoms', lk['shorts'], lk.get('pat'), dict(main=lk['shortsCol'], panel=lk.get('panelCol', 'navy'), **acc))]
    if c == 'wetsuit':
        return [('suit', lk['suit'], lk.get('suitPat'), dict(main=lk['suitCol'], panel=lk.get('panelCol', 'navy'), **acc))]
    if c == 'rashguard':
        return [('top', lk['top'], lk.get('topPat'), dict(main=lk.get('topCol', 'navy'), panel='navy', **acc))]
    if c == 'head':
        return [('head', lk['head'], None, dict(main=lk.get('hatCol', 'navy'), panel='navy', **acc))]
    raise ValueError(c)


def build():
    poses = pose_frames()
    frames = [(p, J) for p in POSE_ORDER for J in poses[p]]
    ranges, k = {}, 0
    for p in POSE_ORDER:
        ranges[p] = {'start': k, 'count': len(poses[p]), 'fps': POSES_FPS[p], 'loop': p in ('idle', 'rest_board', 'shaka')}
        k += len(poses[p])
    out_dir = os.path.join(lib.OUT, 'hero')
    os.makedirs(out_dir, exist_ok=True)
    sheets = {}

    def emit(layer, kind, pat, draw, default_cols):
        name = f'{layer}/{kind}' + (f'_{pat}' if pat else '')
        if name in sheets:
            return name
        maps = [draw(J).i for _, J in frames]
        im = to_indexed(maps, default_cols)
        rel = f'hero/{name}.png'
        p = os.path.join(lib.OUT, rel)
        os.makedirs(os.path.dirname(p), exist_ok=True)
        im.save(p, optimize=True, transparency=bytes(palette_for(default_cols)[1]))
        sheets[name] = {'file': rel, 'layer': layer}
        return name

    emit('shadow', 'ground', None, draw_shadow, {})
    emit('body', 'base', None, draw_body, {'skin': 'skinTan', 'hair': 'hairBrown'})
    emit('face', 'base', None, draw_face, {'skin': 'skinTan', 'hair': 'hairBrown'})
    for st in HAIR_STYLES:
        emit('hair', st, None, lambda J, st=st: draw_hair(J, st), {'hair': 'hairBrown'})
        if st in ('long', 'mullet', 'dreads'):
            emit('hair_back', st, None, lambda J, st=st: draw_hair(J, st, back=True), {'hair': 'hairBrown'})

    items = {}
    coll, src = load_collection()
    pending_ride = []
    for it in coll:
        layers = []
        for layer, kind, pat, cols in look_to_layers(it['look']):
            f = DRAW[layer]
            draw = (lambda J, f=f, kind=kind: f(J, kind)) if layer in NO_PAT else (lambda J, f=f, kind=kind, pat=pat: f(J, kind, pat))
            n = emit(layer, kind, pat, draw, cols)
            layers.append({'layer': layer, 'sheet': n, 'colours': cols})
        board_acc = {k: it['look'][k] for k in ('leash', 'pad') if k in it['look']}
        items[it['id']] = {'category': it.get('category'), 'rarity': it.get('rarity'),
                           'hidesHair': it['look'].get('head') == 'hood', 'layers': layers}
        if board_acc:
            items[it['id']]['boardAccessory'] = board_acc
        if 'ride' in it.get('surfaces', ['ride', 'menu']) and it.get('art') == 'pending':
            pending_ride.append(it['id'])
    ramps = {k: ['#%02X%02X%02X' % c for c in v] for k, v in RAMP.items()}
    hero = {
        'note': 'Menu hero avatar. Each sheet is an 8-bit indexed strip (same decoder as the rider). Recolour by '
                'writing the named ramps into the index ranges below; draw layers in drawOrder; frames by pose. '
                'Generated by tools/art/production/avatar.py; original art.',
        'cell': [W, H], 'groundY': GROUND, 'pivot': [32, GROUND],
        'indices': {'transparent': 0, 'ink': 1, **{k: [v, v + 3] for k, v in BASE.items() if k != 'ink'},
                    'eyeWhite': EYE, 'mouth': MOUTH, 'shadow': {'index': SHADOW, 'alpha': 90}},
        'drawOrder': ORDER,
        'layerColourSlots': {'body': ['skin', 'hair'], 'face': ['skin', 'hair'], 'hair': ['hair'], 'hair_back': ['hair'],
                             'top': ['main', 'acc', 'acc2', 'panel'], 'bottoms': ['main', 'acc', 'acc2', 'panel'],
                             'suit': ['main', 'acc', 'acc2', 'panel'], 'head': ['main', 'acc', 'acc2'],
                             'neck': ['acc', 'acc2'], 'feet': ['main', 'acc', 'acc2'], 'eyewear': ['main'], 'wrist': ['main', 'acc2']},
        'rules': ['suit hides top and bottoms only where they overlap; equip either a suit or top+bottoms',
                  'hidesHair items (hood) suppress hair and hair_back', 'blink: show the blink frame for 120 ms every 3-6 s while idle',
                  'boardAnchor (rest_board pose): place the equipped board standing on groundY with its rail at x=boardAnchor.x'],
        'poses': ranges,
        'boardAnchor': {'x': 55, 'gripY': 50, 'note': 'rest_board hand grips the board rail here (art px in the cell)'},
        'freeAppearance': {'hair': HAIR_STYLES, 'hairColours': ['hairBrown', 'hairBlond', 'hairBlack', 'hairAuburn', 'hairPlatinum', 'hairPink'],
                           'skins': ['skinFair', 'skinLight', 'skinTan', 'skinOlive', 'skinBrown', 'skinDeep']},
        'referenceLook': REFERENCE_LOOK,
        'sheets': sheets, 'items': items, 'itemsSource': src, 'ramps': ramps,
        'ridePending': {'note': 'menu-avatar art done; the gameplay rider (rig.mjs sprite sheets) still needs these',
                        'ids': pending_ride},
    }
    json.dump(hero, open(os.path.join(out_dir, 'hero.json'), 'w'), indent=1)
    lib.register(id='hero/hero.json', kind='data', path='hero/hero.json',
                 use='Menu avatar: layer sheets, poses, recolour ramps, catalog + land-fit item mapping')
    for name, s in sheets.items():
        lib.register(id='hero/' + name, kind='indexed-sheet', path=s['file'], cell=[W, H], frames=len(frames),
                     use=f'menu avatar {s["layer"]} layer')
    return hero, frames


def render_look(hero, frames, look, frame_ids):
    """RGBA frames for a look: dict layer -> item id (+ skin/hair/hairCol)."""
    imgs = []
    for fi in frame_ids:
        maps = []
        hide_hair = bool(look.get('head')) and hero['items'][look['head']]['hidesHair']
        for layer in ORDER:
            entries = []
            if layer == 'shadow':
                entries = [('shadow/ground', {})]
            elif layer == 'body':
                entries = [('body/base', {'skin': look['skin'], 'hair': look['hairCol']})]
            elif layer == 'face':
                entries = [('face/base', {'skin': look['skin'], 'hair': look['hairCol']})]
            elif layer in ('hair', 'hair_back'):
                n = f'{layer}/{look["hair"]}'
                if n in hero['sheets'] and not hide_hair:
                    entries = [(n, {'hair': look['hairCol']})]
            elif look.get(layer):
                for ly in hero['items'][look[layer]]['layers']:
                    if ly['layer'] == layer:
                        entries.append((ly['sheet'], {**ly['colours'], **look.get('colours', {}).get(layer, {})}))
            elif layer in ('top', 'bottoms') and look.get('suit'):
                pass
            for sheet_name, cols in entries:
                im = Image.open(os.path.join(lib.OUT, hero['sheets'][sheet_name]['file']))
                a = np.array(im)[:, fi * W:(fi + 1) * W]
                maps.append((sheet_name + str(cols), a, cols))
        out = np.zeros((H, W, 4), np.uint8)
        for _, idx, cols in maps:
            rgba = to_rgba(idx, cols)
            m = idx > 0
            al = rgba[..., 3:4].astype(float) / 255
            out[m, :3] = (rgba[m, :3] * al[m] + out[m, :3] * (1 - al[m])).astype(np.uint8)
            out[m, 3] = np.maximum(out[m, 3], rgba[m, 3])
        imgs.append(Image.fromarray(out, 'RGBA'))
    return imgs


def look_for_item(item_id, hero):
    lk = dict(REFERENCE_LOOK)
    it = hero['items'][item_id]
    if not it['layers']:
        return lk
    layer = it['layers'][0]['layer']
    if len(it['layers']) > 1:            # multi-part item (e.g. a vest with its shorts): wear all parts
        for ly in it['layers']:
            lk[ly['layer']] = item_id
        if any(ly['layer'] == 'suit' for ly in it['layers']):
            lk.pop('top', None); lk.pop('bottoms', None); lk['feet'] = None
        return lk
    if layer == 'suit':
        lk.pop('top'); lk.pop('bottoms'); lk['suit'] = item_id
        lk['feet'] = None
    elif layer == 'top':
        lk['top'] = item_id
    elif layer == 'bottoms':
        lk['bottoms'] = item_id
        if it['category'] == 'boardshorts':
            lk['feet'] = 'feet-sandals'
    else:
        lk[layer] = item_id
    return lk


def previews(hero, frames):
    """Per-item preview (avatar wearing it, idle frame 0) for shop/inventory tiles, plus pose strips of the reference."""
    d = os.path.join(lib.OUT, 'hero', 'previews')
    os.makedirs(d, exist_ok=True)
    for iid in hero['items']:
        lk = look_for_item(iid, hero)
        im = render_look(hero, frames, lk, [0])[0]
        im.save(os.path.join(d, iid + '.png'), optimize=True)
    lib.register(id='hero/previews', kind='folder', path='hero/previews/',
                 use='One 64x112 RGBA preview per wearable (reference look wearing the item). Shop/inventory tiles.')
    ref = render_look(hero, frames, REFERENCE_LOOK, range(len(frames)))
    lib.sheet(ref, 'hero/reference_look_all_poses.png', 'Flattened reference look, every frame (fallback + review)', fps=3)
    lib.imageset(ref[0], 'Hero', 'hero_reference_idle', 'Main menu avatar fallback (flattened, idle frame 0)')
    return ref
