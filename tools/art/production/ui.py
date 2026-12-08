"""UI art for SURF.EXE menus and rewards: icons, medals, trophies, achievement badges, rarity frames, packs,
reward effects and an original 5x7 pixel font. All drawn by code with the project palette; 1 art px = 1 pt at @1x.
"""
import math

import numpy as np
from PIL import Image

import lib
from lib import INK, RAMP, RARITY, capsule, ellipse, polygon, shade, edge_ring, shift, hexrgb


def L(w, h):
    return np.zeros((h, w), np.int16) - 1, np.zeros((h, w, 4), np.uint8)


class Art:
    """Tiny painter: shaded parts in named ramps, outline at the end."""

    def __init__(self, w, h):
        self.w, self.h = w, h
        self.a = np.zeros((h, w, 4), np.uint8)

    def part(self, m, rmp, light=(-1, -1), bias=0, deep=False, hi=0, lo=1):
        """Style rule (shared with the avatar and boards): flat base, one shadow band on the far side; a highlight
        only where a call asks for it."""
        r = RAMP[rmp] if isinstance(rmp, str) else rmp
        t = shade(m, None, light=light, hi=hi, lo=lo, deep=deep)
        for i in range(4):
            k = (t >= 0) & (np.minimum(3, np.maximum(0, t + bias)) == i)
            self.a[k, :3] = r[i]
            self.a[k, 3] = 255
        return self

    def flat(self, m, c, alpha=255):
        c = hexrgb(c) if isinstance(c, str) else c
        self.a[m, :3] = c
        self.a[m, 3] = alpha
        return self

    def ring(self, m, c=INK):
        return self.flat(edge_ring(m) & ~(self.a[:, :, 3] > 0), c)

    def outline(self, c=INK):
        """Selective outline: ink on the shadow side (below/right), the touching colour's dark on the lit side."""
        m = self.a[:, :, 3] > 0
        ring = edge_ring(m)
        shadow_side = ring & (shift(m, 0, 1) | shift(m, 1, 0))
        nb = np.zeros_like(self.a)
        for dx, dy in ((0, -1), (-1, 0)):              # colour of the pixel below / to the right
            src = np.roll(np.roll(self.a, dy, 0), dx, 1)
            take = (src[..., 3] > 0) & (nb[..., 3] == 0)
            nb[take] = src[take]
        lit = ring & ~shadow_side & (nb[..., 3] > 0)
        dark = (nb[..., :3].astype(float) * 0.45 + np.array(c, float) * 0.55).astype(np.uint8)
        self.a[lit, :3] = dark[lit]
        self.a[lit, 3] = 255
        self.flat(shadow_side | (ring & ~lit), c)
        return self

    def img(self):
        return Image.fromarray(lib.snap(self.a), 'RGBA')


def E(w, h, c, rx, ry=None):
    return ellipse(w, h, c, rx, ry if ry is not None else rx)


def C(w, h, p, q, r0, r1=None):
    return capsule(w, h, p, q, r0, r1)


def P(w, h, pts):
    return polygon(w, h, pts)


def star_pts(cx, cy, ro, ri, n=5, rot=-math.pi / 2):
    pts = []
    for i in range(n * 2):
        r = ro if i % 2 == 0 else ri
        a = rot + i * math.pi / n
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


# ----------------------------------------------------------------------------- icons (16x16)

def icons():
    S = 16
    out = {}

    def new():
        return Art(S, S)

    a = new(); m = E(S, S, (8, 8), 6.2, 6.6); a.part(m, 'gold2', hi=1, lo=1)
    a.flat(edge_ring(E(S, S, (8, 8), 3.8, 4.2)) & m, RAMP['gold2'][2]); a.flat(C(S, S, (8, 5.6), (8, 10.4), .5), RAMP['gold2'][3])
    out['coin'] = a.outline()
    a = new(); m = P(S, S, star_pts(8, 8.4, 7, 3.2)); a.part(m, 'sky'); a.flat(E(S, S, (7, 7), 1.0), RAMP['sky'][0]); out['xp'] = a.outline()
    a = new(); m = P(S, S, [(2, 2), (14, 2), (14, 9), (8, 14.5), (2, 9)]); a.part(m, 'navy', bias=-1)
    a.flat(P(S, S, [(4.5, 7), (8, 4.5), (11.5, 7), (11.5, 9), (8, 6.5), (4.5, 9)]), RAMP['gold2'][1]); out['level'] = a.outline()
    a = new(); box = P(S, S, [(2, 7), (14, 7), (14, 14), (2, 14)]); lid = P(S, S, [(1, 4.5), (15, 4.5), (15, 7.5), (1, 7.5)])
    a.part(box, 'coral'); a.part(lid, 'coral', bias=-1); a.flat(P(S, S, [(7, 4.5), (9, 4.5), (9, 14), (7, 14)]), RAMP['gold2'][1])
    a.flat(E(S, S, (5.5, 3), 2.2, 1.6) | E(S, S, (10.5, 3), 2.2, 1.6), RAMP['gold2'][1]); out['gift'] = a.outline()
    a = new(); g = E(S, S, (8, 8), 5.2)
    for k in range(8):
        ang = k * math.pi / 4
        g |= C(S, S, (8, 8), (8 + 6.8 * math.cos(ang), 8 + 6.8 * math.sin(ang)), 1.3)
    g &= ~E(S, S, (8, 8), 2.0); a.part(g, 'slate'); out['settings'] = a.outline()
    a = new(); bag = P(S, S, [(2.5, 5.5), (13.5, 5.5), (14.5, 14.5), (1.5, 14.5)]); a.part(bag, 'teal')
    h = (edge_ring(E(S, S, (8, 5.5), 3.2, 3.6)) | edge_ring(E(S, S, (8, 5.5), 2.2, 2.6))) & ~bag & (lib.grid(S, S)[1] < 6)
    a.flat(h, RAMP['teal'][3]); out['shop'] = a.outline()
    a = new(); cup = P(S, S, [(3.5, 2), (12.5, 2), (11.5, 7), (8.8, 9), (8.8, 11), (11, 12), (11, 14), (5, 14), (5, 12), (7.2, 11), (7.2, 9), (4.5, 7)])
    handles = (edge_ring(E(S, S, (3.6, 5), 2.2, 2.4)) | edge_ring(E(S, S, (12.4, 5), 2.2, 2.4))) & ~cup
    a.part(cup, 'gold2'); a.flat(handles, RAMP['gold2'][2]); out['career'] = a.outline()
    a = new(); X, Y = lib.grid(S, S)
    wave = (Y > 9 + 2.6 * np.sin((X - 2) / 3.2)) & (Y < 14.5) & (X > 1) & (X < 15)
    curl = E(S, S, (6.5, 7.5), 4.6, 4.8) & ~E(S, S, (7.8, 8.6), 2.4, 2.6) & (Y < 10)
    a.part(wave | curl, 'sky'); a.flat(curl & (Y < 5.2), RAMP['white'][0]); out['freesurf'] = a.outline()
    a = new(); a.part(E(S, S, (8, 5.5), 3.6, 3.8), 'skinTan'); a.part(P(S, S, [(2.5, 15), (3.5, 10.5), (8, 9.4), (12.5, 10.5), (13.5, 15)]), 'coral')
    a.flat(E(S, S, (8, 3.6), 3.8, 2.4) & (lib.grid(S, S)[1] < 4.6), RAMP['hairBrown'][1]); out['mysurfer'] = a.outline()
    a = new(); bd = C(S, S, (12.6, 1.8), (3.6, 13.8), 1.2, 2.9) | C(S, S, (12.6, 1.8), (5.2, 11.6), .6, 3.2)
    a.part(bd, 'deck', hi=1, lo=1); a.flat(C(S, S, (12, 2.8), (4.4, 12.8), .45), RAMP['coral'][1]); out['quiver'] = a.outline()
    a = new(); body = P(S, S, [(3, 7.5), (13, 7.5), (13, 14.5), (3, 14.5)]); shackle = edge_ring(E(S, S, (8, 6.5), 3.6, 4.6)) & (lib.grid(S, S)[1] < 8)
    a.flat(shackle, RAMP['slate'][2]); a.part(body, 'gold2'); a.flat(C(S, S, (8, 10), (8, 12), .6), INK); out['lock'] = a.outline()
    a = new(); a.part(C(S, S, (2.5, 8.5), (6.5, 12.5), 1.6) | C(S, S, (6.5, 12.5), (13.5, 4), 1.6), 'lime'); out['check'] = a.outline()
    a = new(); a.part(C(S, S, (3.5, 3.5), (12.5, 12.5), 1.6) | C(S, S, (12.5, 3.5), (3.5, 12.5), 1.6), 'red'); out['close'] = a.outline()
    a = new(); a.part(P(S, S, [(1.5, 8), (8, 2), (8, 5.5), (14.5, 5.5), (14.5, 10.5), (8, 10.5), (8, 14)]), 'white'); out['back'] = a.outline()
    a = new(); a.part(P(S, S, [(4, 2), (14, 8), (4, 14)]), 'lime'); out['play'] = a.outline()
    a = new(); a.part(P(S, S, [(3, 2.5), (6.5, 2.5), (6.5, 13.5), (3, 13.5)]) | P(S, S, [(9.5, 2.5), (13, 2.5), (13, 13.5), (9.5, 13.5)]), 'white'); out['pause'] = a.outline()
    a = new(); a.part(E(S, S, (5, 12), 2.6, 2.1) | E(S, S, (12, 10.5), 2.6, 2.1), 'purple')
    a.flat(C(S, S, (7.2, 12), (7.2, 3), .6) | C(S, S, (14.2, 10.5), (14.2, 2), .6) | C(S, S, (7.2, 3), (14.2, 2), .8), RAMP['purple'][2]); out['music'] = a.outline()
    a = new(); spk = P(S, S, [(1.5, 6), (5, 6), (9, 2.5), (9, 13.5), (5, 10), (1.5, 10)]); a.part(spk, 'white')
    X, Y = lib.grid(S, S); arcs = (edge_ring(E(S, S, (9, 8), 3.4)) | edge_ring(E(S, S, (9, 8), 5.6))) & (X > 10.5)
    a.flat(arcs, RAMP['sky'][1]); out['sound'] = a.outline()
    a = new(); ph = P(S, S, [(5, 1.5), (11, 1.5), (11, 14.5), (5, 14.5)]); a.part(ph, 'slate'); a.flat(P(S, S, [(6, 3), (10, 3), (10, 12), (6, 12)]), RAMP['sky'][1])
    for x in (2.5, 13.5):
        a.flat(C(S, S, (x, 4.5), (x, 6), .5) | C(S, S, (x, 9.5), (x, 11), .5), RAMP['lava'][1])
    out['haptics'] = a.outline()
    a = new(); fl = P(S, S, [(8, 0.8), (12.6, 7), (13, 11), (8, 15), (3, 11), (4, 7.5), (6, 9), (6.5, 4.5)])
    a.part(fl, 'lava', bias=0); a.flat(P(S, S, [(8, 7), (10.4, 10.5), (8, 13.4), (5.8, 10.8)]), RAMP['lava'][0]); out['streak'] = a.outline()
    a = new(); a.part(C(S, S, (3, 4), (12, 13), 1.5) | C(S, S, (12, 4), (3, 13), 1.5), 'gold2'); out['multiplier'] = a.outline()
    a = new(); a.part(E(S, S, (8, 8), 6.6), 'sky', bias=1); a.flat(E(S, S, (8, 4.6), 1.1) | C(S, S, (8, 7.4), (8, 12), .8), (255, 255, 255)); out['info'] = a.outline()
    a = new(); a.part(C(S, S, (8, 2.5), (8, 13.5), 1.7) | C(S, S, (2.5, 8), (13.5, 8), 1.7), 'lime'); out['plus'] = a.outline()
    a = new(); a.part(P(S, S, star_pts(8, 8.6, 7.2, 3.0)), 'gold2'); out['star'] = a.outline()
    a = new(); a.part(P(S, S, [(1.5, 13), (1.5, 4), (5, 8), (8, 2.5), (11, 8), (14.5, 4), (14.5, 13)]), 'gold2')
    for c in ((4, 10.5), (8, 10.5), (12, 10.5)):
        a.flat(E(S, S, c, 1.0), RAMP['red'][1])
    out['crown'] = a.outline()
    a = new(); cal = P(S, S, [(1.5, 3), (14.5, 3), (14.5, 14.5), (1.5, 14.5)]); a.part(cal, 'white')
    a.flat(P(S, S, [(1.5, 3), (14.5, 3), (14.5, 6), (1.5, 6)]), RAMP['red'][1])
    for yy in (8.5, 11.5):
        for xx in (4.5, 8, 11.5):
            a.flat(E(S, S, (xx, yy), .8), RAMP['slate'][2])
    out['weekly'] = a.outline()
    a = new(); a.part(E(S, S, (8, 8.5), 6.4), 'white'); a.flat(C(S, S, (8, 8.5), (8, 4.4), .6) | C(S, S, (8, 8.5), (11, 9.8), .6), INK)
    a.flat(C(S, S, (6, 1), (10, 1), .9), RAMP['slate'][2]); out['timer'] = a.outline()
    a = new(); pin = E(S, S, (8, 6), 5.0) | P(S, S, [(3.6, 7.8), (12.4, 7.8), (8, 15)]); a.part(pin & ~E(S, S, (8, 6), 1.8), 'coral'); out['break'] = a.outline()
    a = new(); X, Y = lib.grid(S, S)
    for k, yy in enumerate((4.5, 8.5, 12.5)):
        a.flat(C(S, S, (2, yy), (12 - k * 2, yy), .7), RAMP['white'][1])
    a.flat(edge_ring(E(S, S, (12, 6.5), 2)) & (Y < 7) | edge_ring(E(S, S, (10, 10.5), 2)) & (Y > 10), RAMP['white'][1]); out['wind'] = a.outline()
    a = new(); a.part(E(S, S, (8, 8), 6.6), 'navy', bias=-1); a.flat(P(S, S, star_pts(8, 8.5, 4.6, 2.0)), RAMP['gold2'][1]); out['medal'] = a.outline()
    a = new(); a.part(P(S, S, [(2, 13), (8, 2), (14, 13)]), 'gold2'); a.flat(C(S, S, (8, 6), (8, 9.5), .8) | E(S, S, (8, 11.4), .8), INK); out['warning'] = a.outline()
    a = new(); a.part(C(S, S, (4, 12), (12, 4), 2.2), 'white'); a.flat(P(S, S, [(9, 2), (14, 2), (14, 7)]), RAMP['white'][1]); out['share'] = a.outline()
    a = new(); a.part(E(S, S, (8, 8), 6.6), 'red'); a.flat(C(S, S, (4.5, 11.5), (11.5, 4.5), 1.1), (255, 255, 255)); out['noads'] = a.outline()
    a = new(); X, Y = lib.grid(S, S); barrel = (E(S, S, (8.5, 9), 6.8, 6.4) & ~E(S, S, (9.6, 10.2), 3.6, 3.4)) | ((Y > 12.5) & (Y < 15) & (X > 1) & (X < 15))
    a.part(barrel, 'sky'); a.flat(barrel & (Y < 4.5), RAMP['white'][0]); a.flat(E(S, S, (10, 10.8), 1.0, 1.6), RAMP['coral'][1]); out['barrel'] = a.outline()
    a = new(); a.part(P(S, S, [(3, 14), (6, 4), (8, 8), (10, 4), (13, 14), (8, 11)]), 'lime'); out['air'] = a.outline()
    return out


# ----------------------------------------------------------------------------- medals, trophies, badges

TIERS = ['bronze', 'silver', 'gold2', 'platinum']
TIER_NAME = {'bronze': 'bronze', 'silver': 'silver', 'gold2': 'gold', 'platinum': 'platinum'}


def medal(tier, S=32):
    a = Art(S, S + 8)
    ribbon = P(S, S + 8, [(9, 0), (15, 0), (19, 14), (13, 14)]) | P(S, S + 8, [(23, 0), (17, 0), (13, 14), (19, 14)])
    a.part(P(S, S + 8, [(9, 0), (15, 0), (19, 14), (13, 14)]), 'red', bias=0)
    a.part(P(S, S + 8, [(23, 0), (17, 0), (13, 14), (19, 14)]), 'navy', bias=-1)
    disc = E(S, S + 8, (16, 24), 11.2)
    a.part(disc, tier, hi=2, lo=2)
    a.flat(edge_ring(E(S, S + 8, (16, 24), 8.6)) & disc, RAMP[tier][2])
    a.part(P(S, S + 8, star_pts(16, 24.6, 6.6, 2.8)), tier, bias=-1, light=(1, 1))
    a.flat(C(S, S + 8, (10, 18), (12, 16), .5), (255, 255, 255))
    return a.outline().img()


def trophy(place, S=32):
    tier = {1: 'gold2', 2: 'silver', 3: 'bronze'}[place]
    a = Art(S, 40)
    cup = P(S, 40, [(7, 3), (25, 3), (23.5, 14), (19, 19), (17.8, 22), (17.8, 26), (21.5, 28), (21.5, 31), (10.5, 31), (10.5, 28), (14.2, 26), (14.2, 22), (13, 19), (8.5, 14)])
    hand = (edge_ring(E(S, 40, (6.2, 8.5), 3.6, 4.4)) | edge_ring(E(S, 40, (25.8, 8.5), 3.6, 4.4))) & ~cup
    a.flat(hand | shift(hand, 0, 1), RAMP[tier][2])
    a.part(cup, tier, hi=2, lo=2)
    base = P(S, 40, [(8, 31), (24, 31), (25, 38), (7, 38)])
    a.part(base, 'black', bias=-1)
    a.flat(P(S, 40, [(13, 33), (19, 33), (19, 36), (13, 36)]), RAMP['gold2'][1])
    # place number pips
    for k in range(place):
        a.flat(E(S, 40, (16 - (place - 1) * 2.2 + k * 4.4, 10), 1.3), RAMP['white'][0])
    a.flat(C(S, 40, (11, 5.5), (11.5, 12), .7), RAMP[tier][0])
    return a.outline().img()


ACH_SYMBOLS = ['wave', 'barrel', 'air', 'streak', 'perfect10', 'carve', 'session', 'collector', 'career', 'legend']


def badge(symbol, tier, S=32):
    """Achievement badge: hexagon in the tier metal, symbol inside."""
    a = Art(S, S)
    hexm = P(S, S, [(16 + 14.6 * math.cos(math.pi / 6 + k * math.pi / 3), 16 + 14.6 * math.sin(math.pi / 6 + k * math.pi / 3)) for k in range(6)])
    inner = P(S, S, [(16 + 11.2 * math.cos(math.pi / 6 + k * math.pi / 3), 16 + 11.2 * math.sin(math.pi / 6 + k * math.pi / 3)) for k in range(6)])
    a.part(hexm, tier, hi=2, lo=2)
    a.part(inner, 'navy', bias=0, light=(1, 1))
    X, Y = lib.grid(S, S)
    sym_col = RAMP[tier]
    sym = np.zeros((S, S), bool)
    if symbol == 'wave':
        sym = (Y > 17 + 3 * np.sin((X - 8) / 3.0)) & (Y < 23) & (X > 7) & (X < 25)
        sym |= E(S, S, (13, 15), 4.6, 4.6) & ~E(S, S, (14.5, 16.4), 2.4) & (Y < 18)
    elif symbol == 'barrel':
        sym = E(S, S, (16, 17), 7.4, 6.6) & ~E(S, S, (17.2, 18.2), 3.8, 3.4)
    elif symbol == 'air':
        sym = P(S, S, [(9, 23), (13, 9), (16, 15), (19, 9), (23, 23), (16, 19)])
    elif symbol == 'streak':
        sym = P(S, S, [(16, 7), (21.5, 15), (21, 20), (16, 24.5), (11, 20), (11.5, 15.5), (14, 17), (14.5, 11)])
    elif symbol == 'perfect10':
        sym = C(S, S, (10.5, 11), (10.5, 22), 1.2) | (edge_ring(E(S, S, (19.5, 16.5), 3.4, 5.4)) | edge_ring(E(S, S, (19.5, 16.5), 2.6, 4.6)))
    elif symbol == 'carve':
        sym = edge_ring(E(S, S, (16, 16), 6.4)) & ~((X > 16) & (Y < 16))
        sym |= P(S, S, [(16, 8), (21, 10), (16, 12.5)])
    elif symbol == 'session':
        sym = edge_ring(E(S, S, (16, 16), 6.6)) | C(S, S, (16, 16), (16, 11.5), .6) | C(S, S, (16, 16), (19.5, 17.5), .6)
    elif symbol == 'collector':
        sym = P(S, S, [(16, 8), (18.5, 10.5), (18.8, 21), (16, 24), (13.2, 21), (13.5, 10.5)])
    elif symbol == 'career':
        sym = P(S, S, [(10, 9), (22, 9), (21, 15), (17.2, 18), (17.2, 21), (20, 23), (12, 23), (14.8, 21), (14.8, 18), (11, 15)])
    elif symbol == 'legend':
        sym = P(S, S, [(9, 22), (9, 12), (12.5, 16), (16, 9), (19.5, 16), (23, 12), (23, 22)])
    a.part(sym & inner, tier, bias=-1)
    return a.outline().img()


def rarity_frame(rarity, S=48):
    """Item tile frame: rounded square border in the rarity ramp with corner studs; centre transparent."""
    rmp = RARITY[rarity]
    a = Art(S, S)
    X, Y = lib.grid(S, S)
    outer = (np.abs(X - S / 2) < S / 2 - 1) & (np.abs(Y - S / 2) < S / 2 - 1)
    outer &= ~(((np.abs(X - S / 2) > S / 2 - 4) & (np.abs(Y - S / 2) > S / 2 - 4)) & (np.hypot(np.abs(X - S / 2) - (S / 2 - 4), np.abs(Y - S / 2) - (S / 2 - 4)) > 3))
    inner = (np.abs(X - S / 2) < S / 2 - 4) & (np.abs(Y - S / 2) < S / 2 - 4)
    a.part(outer & ~inner, rmp, hi=1, lo=1)
    a.flat(inner, RAMP['navy'][3], alpha=230)
    a.flat(inner & (Y > S - 14), RAMP[rmp][3], alpha=200)
    if rarity in ('epic', 'legendary'):
        for cx, cy in ((4, 4), (S - 4, 4), (4, S - 4), (S - 4, S - 4)):
            a.part(P(S, S, [(cx, cy - 3), (cx + 3, cy), (cx, cy + 3), (cx - 3, cy)]), 'gold2' if rarity == 'legendary' else 'cyan')
    return a.outline().img()


def sheen_frames(S=48, n=8):
    """Legendary/epic sweep: a diagonal light band across a tile (alpha overlay)."""
    out = []
    X, Y = lib.grid(S, S)
    for k in range(n):
        pos = -S * 0.6 + (S * 2.2) * k / (n - 1)
        band = np.abs((X + Y) - pos) < 3.2
        a = np.zeros((S, S, 4), np.uint8)
        a[band] = (255, 255, 255, 110)
        a[np.abs((X + Y) - pos) < 1.2] = (255, 255, 255, 180)
        out.append(Image.fromarray(a, 'RGBA'))
    return out


# ----------------------------------------------------------------------------- packs

PACK_RAMPS = {'common': ('slate', 'white'), 'uncommon': ('lime', 'teal'), 'rare': ('sky', 'white'),
              'epic': ('purple', 'cyan'), 'legendary': ('gold2', 'red'), 'weekly': ('coral', 'gold2')}


def pack(kind, W=40, H=56, tear=0.0, glow=0.0):
    """Foil pack: crimped top and bottom, wave emblem, rarity band. tear in 0..1 opens the top strip."""
    base, accent = PACK_RAMPS[kind]
    a = Art(W, H)
    X, Y = lib.grid(W, H)
    body = P(W, H, [(4, 5), (36, 5), (37, 51), (3, 51)])
    a.part(body, base, hi=2, lo=2)
    # one foil glint cluster (top-left), not streaks
    a.flat(body & (np.abs((X - Y * 0.6) - 3.5) < .6) & (Y > 8) & (Y < 13), RAMP[base][0])
    # crimps
    for y0 in (3, 50):
        cr = P(W, H, [(3, y0), (37, y0), (37, y0 + 3), (3, y0 + 3)])
        a.part(cr, base, bias=1)
        a.flat(cr & ((np.floor(X) % 2) == 0), RAMP[base][3])
    # emblem: wave in a circle
    em = E(W, H, (20, 25), 10)
    a.part(em, 'navy', bias=-1, light=(1, 1))
    a.flat(E(W, H, (25.5, 19.5), 2.6) & em, RAMP['gold'][1])                      # low sun
    water = (Y > 26.5 + 1.2 * np.sin((X - 12) / 2.2)) & em
    a.part(water, accent if accent != 'white' else 'sky', lo=1)
    lip = E(W, H, (16.5, 24.5), 5.2) & ~E(W, H, (18.2, 26.0), 3.0) & (Y < 27.5) & (X < 21.5) & em   # one clean curl
    a.part(lip, 'white', lo=1)
    # rarity band
    band = body & (Y > 39) & (Y < 45)
    a.part(band, accent, bias=0, deep=False)
    a.flat(band & (np.abs(X - 20) < 4) & (np.abs(Y - 42) < 1), RAMP[base][3])
    img = a.outline().img()
    if tear > 0:
        # top strip lifts and rotates away
        strip = img.crop((0, 0, W, 9))
        img2 = Image.new('RGBA', (W, H + 16), (0, 0, 0, 0))
        img2.alpha_composite(img.crop((0, 9, W, H)), (0, 25))
        ang = -35 * tear
        s = strip.rotate(ang, resample=Image.NEAREST, expand=True)
        img2.alpha_composite(s, (int(-6 * tear), int(16 - 14 * tear)))
        img = img2
    else:
        img2 = Image.new('RGBA', (W, H + 16), (0, 0, 0, 0))
        img2.alpha_composite(img, (0, 16))
        img = img2
    if glow > 0:
        g = Art(W, H + 16)
        X2, Y2 = lib.grid(W, H + 16)
        rays = np.zeros((H + 16, W), bool)
        for k in range(7):
            ang = -math.pi / 2 + (k - 3) * 0.32
            rays |= C(W, H + 16, (20, 26), (20 + 40 * math.cos(ang) * glow, 26 + 40 * math.sin(ang) * glow), 0.6 + 1.4 * glow)
        g.flat(rays & (Y2 < 26), RAMP[PACK_RAMPS[kind][0]][0], alpha=int(200 * glow))
        out = g.img()
        out.alpha_composite(img)
        img = out
    return img


# ----------------------------------------------------------------------------- reward FX

def burst_frames(S=64, n=10, rmp='gold2'):
    out = []
    X, Y = lib.grid(S, S)
    ang = np.arctan2(Y - S / 2, X - S / 2)
    d = np.hypot(X - S / 2, Y - S / 2)
    for k in range(n):
        t = k / (n - 1)
        rot = t * 0.6
        rays = (np.cos((ang + rot) * 8) > 0.55) & (d < 6 + 26 * min(1, t * 1.6)) & (d > 4 + 10 * t)
        a = np.zeros((S, S, 4), np.uint8)
        al = int(255 * (1 - max(0, t - 0.5) * 2))
        a[rays] = RAMP[rmp][1] + (al,)
        a[rays & (d < 10 + 12 * t)] = RAMP[rmp][0] + (al,)
        ring = np.abs(d - (4 + 28 * t)) < 1.0
        a[ring] = (255, 255, 255, int(220 * (1 - t)))
        out.append(Image.fromarray(a, 'RGBA'))
    return out


def sparkle_frames(S=16, n=6):
    out = []
    for k in range(n):
        t = k / (n - 1)
        r = 7 * math.sin(math.pi * t) + 0.5
        a = Art(S, S)
        m = P(S, S, star_pts(8, 8, r, max(.6, r * .28), n=4))
        a.flat(m, (255, 255, 255))
        a.flat(m & E(S, S, (8, 8), max(.8, r * .35)), RAMP['gold2'][0])
        out.append(a.img())
    return out


def coin_spin(S=16, n=8):
    out = []
    for k in range(n):
        wf = abs(math.cos(math.pi * k / n))
        a = Art(S, S)
        rx = max(1.0, 6.2 * wf)
        m = E(S, S, (8, 8), rx, 6.6)
        a.part(m, 'gold2', light=(-1, -1) if math.cos(math.pi * k / n) > 0 else (1, -1))
        if rx > 3:
            a.flat(edge_ring(E(S, S, (8, 8), rx * 0.6, 4.2)) & m, RAMP['gold2'][2])
        out.append(a.outline().img())
    return out


def confetti_frames(S=64, n=16, seed=7):
    rng = np.random.default_rng(seed)
    cols = [RAMP[c][1] for c in ('red', 'gold2', 'sky', 'lime', 'magenta', 'cyan', 'white')]
    parts = [dict(x=S / 2 + rng.normal(0, 3), y=S * 0.55, vx=rng.normal(0, 1.6), vy=-rng.uniform(2.2, 4.2),
                  c=cols[i % len(cols)], ph=rng.uniform(0, 6)) for i in range(40)]
    out = []
    for k in range(n):
        a = np.zeros((S, S, 4), np.uint8)
        for p in parts:
            t = k
            x = p['x'] + p['vx'] * t * 1.4
            y = p['y'] + p['vy'] * t * 1.4 + 0.16 * t * t * 1.4
            w = 2 if math.sin(p['ph'] + t * 0.9) > 0 else 1
            xi, yi = int(x), int(y)
            al = 255 if k < n - 4 else int(255 * (n - k) / 4)
            if 0 <= xi < S - 1 and 0 <= yi < S - 1:
                a[yi:yi + 1, xi:xi + w] = p['c'] + (al,)
        out.append(Image.fromarray(a, 'RGBA'))
    return out


def levelup_ring(S=48, n=8):
    out = []
    X, Y = lib.grid(S, S)
    d = np.hypot(X - S / 2, Y - S / 2)
    for k in range(n):
        t = k / (n - 1)
        a = np.zeros((S, S, 4), np.uint8)
        for j, (rad, c) in enumerate(((4 + 20 * t, RAMP['sky'][0]), (2 + 14 * t, RAMP['cyan'][1]))):
            ring = np.abs(d - rad) < 1.2 - j * .4
            a[ring] = c + (int(255 * (1 - t)),)
        out.append(Image.fromarray(a, 'RGBA'))
    return out


# ----------------------------------------------------------------------------- 5x7 pixel font (original)

FONT = {
    'A': '01110 10001 10001 11111 10001 10001 10001', 'B': '11110 10001 10001 11110 10001 10001 11110',
    'C': '01110 10001 10000 10000 10000 10001 01110', 'D': '11110 10001 10001 10001 10001 10001 11110',
    'E': '11111 10000 10000 11110 10000 10000 11111', 'F': '11111 10000 10000 11110 10000 10000 10000',
    'G': '01110 10001 10000 10111 10001 10001 01111', 'H': '10001 10001 10001 11111 10001 10001 10001',
    'I': '11111 00100 00100 00100 00100 00100 11111', 'J': '00111 00010 00010 00010 00010 10010 01100',
    'K': '10001 10010 10100 11000 10100 10010 10001', 'L': '10000 10000 10000 10000 10000 10000 11111',
    'M': '10001 11011 10101 10101 10001 10001 10001', 'N': '10001 11001 10101 10011 10001 10001 10001',
    'O': '01110 10001 10001 10001 10001 10001 01110', 'P': '11110 10001 10001 11110 10000 10000 10000',
    'Q': '01110 10001 10001 10001 10101 10010 01101', 'R': '11110 10001 10001 11110 10100 10010 10001',
    'S': '01111 10000 10000 01110 00001 00001 11110', 'T': '11111 00100 00100 00100 00100 00100 00100',
    'U': '10001 10001 10001 10001 10001 10001 01110', 'V': '10001 10001 10001 10001 10001 01010 00100',
    'W': '10001 10001 10001 10101 10101 10101 01010', 'X': '10001 10001 01010 00100 01010 10001 10001',
    'Y': '10001 10001 01010 00100 00100 00100 00100', 'Z': '11111 00001 00010 00100 01000 10000 11111',
    '0': '01110 10001 10011 10101 11001 10001 01110', '1': '00100 01100 00100 00100 00100 00100 01110',
    '2': '01110 10001 00001 00010 00100 01000 11111', '3': '11110 00001 00001 01110 00001 00001 11110',
    '4': '00010 00110 01010 10010 11111 00010 00010', '5': '11111 10000 11110 00001 00001 10001 01110',
    '6': '00110 01000 10000 11110 10001 10001 01110', '7': '11111 00001 00010 00100 01000 01000 01000',
    '8': '01110 10001 10001 01110 10001 10001 01110', '9': '01110 10001 10001 01111 00001 00010 01100',
    '.': '00000 00000 00000 00000 00000 01100 01100', ',': '00000 00000 00000 00000 01100 00100 01000',
    ':': '00000 01100 01100 00000 01100 01100 00000', '!': '00100 00100 00100 00100 00100 00000 00100',
    '?': '01110 10001 00001 00010 00100 00000 00100', '-': '00000 00000 00000 11111 00000 00000 00000',
    '+': '00000 00100 00100 11111 00100 00100 00000', 'x': '00000 00000 10001 01010 00100 01010 10001',
    '/': '00001 00010 00010 00100 01000 01000 10000', '%': '11001 11010 00010 00100 01000 01011 10011',
    "'": '00100 00100 01000 00000 00000 00000 00000', '#': '01010 11111 01010 01010 01010 11111 01010',
    '(': '00010 00100 01000 01000 01000 00100 00010', ')': '01000 00100 00010 00010 00010 00100 01000',
    ' ': '00000 00000 00000 00000 00000 00000 00000', '*': '00000 10101 01110 11111 01110 10101 00000',
}


def font_atlas():
    """White glyphs with a 1px ink drop shadow, 7x9 cells. Tint in-app (SKLabel-free bitmap text)."""
    chars = list(FONT)
    cw, ch = 7, 9
    atlas = np.zeros((ch, cw * len(chars), 4), np.uint8)
    glyphs = {}
    for i, c in enumerate(chars):
        rows = FONT[c].split()
        for y, row in enumerate(rows):
            for x, v in enumerate(row):
                if v == '1':
                    atlas[y + 2, i * cw + x + 1] = INK + (255,)
        for y, row in enumerate(rows):
            for x, v in enumerate(row):
                if v == '1':
                    atlas[y + 1, i * cw + x] = (255, 255, 255, 255)
        glyphs[c] = {'x': i * cw, 'w': cw, 'advance': 6 if c not in ".,:!'" else 3}
    return Image.fromarray(atlas, 'RGBA'), {'cell': [cw, ch], 'baseline': 8, 'lineHeight': 10, 'glyphs': glyphs,
                                            'note': 'Original 5x7 font drawn for SURF.EXE. White fill + ink shadow; '
                                                    'multiply-tint the fill. Lowercase maps to uppercase except x.'}


# ----------------------------------------------------------------------------- build

def build():
    review = {}
    lib.group_contents('Icons')
    ic = icons()
    for name, a in ic.items():
        lib.imageset(a.img(), 'Icons', 'icon_' + name, f'UI icon: {name}')
    review['icons'] = [a.img() for a in ic.values()]

    lib.group_contents('Rewards')
    meds = []
    for t in TIERS:
        im = medal(t); meds.append(im)
        lib.imageset(im, 'Rewards', f'medal_{TIER_NAME[t]}', f'{TIER_NAME[t]} medal (challenges, mastery, contest heats)')
    for p in (1, 2, 3):
        im = trophy(p); meds.append(im)
        lib.imageset(im, 'Rewards', f'trophy_{p}', f'Contest trophy, place {p}')
    review['medals'] = meds
    bad = []
    for s in ACH_SYMBOLS:
        for t in TIERS:
            im = badge(s, t); bad.append(im)
            lib.imageset(im, 'Badges', f'badge_{s}_{TIER_NAME[t]}', f'Achievement badge {s}, {TIER_NAME[t]} tier')
    lib.group_contents('Badges')
    review['badges'] = bad
    lib.group_contents('Frames')
    fr = []
    for r in RARITY:
        im = rarity_frame(r); fr.append(im)
        lib.imageset(im, 'Frames', f'frame_{r}', f'Item tile frame, {r} (48x48; content goes in the 40x40 centre)')
    review['frames'] = fr
    lib.sheet(sheen_frames(), 'fx/tile_sheen.png', 'Epic/legendary tile sheen sweep overlay (alpha)', fps=16)

    lib.group_contents('Packs')
    pk = []
    for kind in PACK_RAMPS:
        im = pack(kind); pk.append(im)
        lib.imageset(im, 'Packs', f'pack_{kind}', f'{kind} pack, closed (40x72 incl. 16px headroom for the tear)')
        frames = [pack(kind, tear=min(1, k / 4), glow=max(0, (k - 3) / 5)) for k in range(9)]
        lib.sheet(frames, f'packs/pack_{kind}_open.png', f'{kind} pack opening: tear (0-4) then glow (4-8)', fps=12)
    review['packs'] = pk

    for name, frames, fps, use in (
        ('reward_burst_gold', burst_frames(rmp='gold2'), 20, 'Reward burst behind a reveal (legendary/coins)'),
        ('reward_burst_purple', burst_frames(rmp='purple'), 20, 'Reward burst, epic'),
        ('reward_burst_sky', burst_frames(rmp='sky'), 20, 'Reward burst, rare / XP'),
        ('sparkle', sparkle_frames(), 14, 'Twinkle on new items, rarity frames'),
        ('coin_spin', coin_spin(), 12, 'Coin counter / coin fly-in'),
        ('confetti', confetti_frames(), 20, 'Milestone confetti (level up, contest win)'),
        ('levelup_ring', levelup_ring(), 16, 'Level badge pulse'),
    ):
        lib.sheet(frames, f'fx/{name}.png', use, fps=fps)
        review[name] = frames

    atlas, meta = font_atlas()
    lib.save_png(atlas, 'font/surfexe_5x7.png')
    import json, os
    json.dump(meta, open(os.path.join(lib.OUT, 'font', 'surfexe_5x7.json'), 'w'), indent=1)
    lib.register(id='font/surfexe_5x7', kind='bitmap-font', path='font/surfexe_5x7.png', meta='font/surfexe_5x7.json',
                 use='Pixel font for numbers/labels (scores, coins, HUD). Original glyphs.')
    review['font'] = [atlas]
    return review
