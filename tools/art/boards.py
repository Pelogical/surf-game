"""Procedural pixel-art surfboards for SURF.EXE concept sheets.

A board = class (outline, length) + nose + tail + graphic (fixed layout) + colour scheme (three colours).
Top view, nose up, light from the top left. Output: transparent PNGs, nearest-neighbour upscaled.

    python3 tools/art/boards.py            # writes art/boards/*.png and art/boards/index.json
"""
import json
import math
import os
import random
from PIL import Image

PPI = 1.5            # pixels per inch of board
SCALE = 4            # upscale for the concept sheets
INK = (26, 31, 58)
OUT = os.path.join(os.path.dirname(__file__), '..', '..', 'art', 'boards')

CLASSES = {
    # L, W in inches; wp = wide point (0 nose .. 1 tail); twk scales the tail width; pad = traction pad
    'shortboard': dict(L=72, W=18.75, wp=0.50, twk=1.00, nose='pointed', tail='squash', pad=True, side=dict(rn=7, rt=3, th=5, fins='thruster')),
    'midlength':  dict(L=90, W=21.50, wp=0.47, twk=1.00, nose='rounded', tail='round_pin', pad=False, side=dict(rn=5, rt=2, th=6, fins='2+1')),
    'gun':        dict(L=110, W=19.25, wp=0.41, twk=0.80, nose='pointed', tail='pin', pad=True, side=dict(rn=9, rt=3, th=6, fins='thruster')),
    'longboard':  dict(L=114, W=22.75, wp=0.50, twk=1.12, nose='full', tail='square', pad=False, side=dict(rn=4, rt=2, th=6, fins='single')),
}
NOSES = {            # exponent pair: f = (1 - u^e)^(1/q)
    'pointed': (2.0, 1.00),
    'semi':    (2.0, 1.35),
    'rounded': (2.0, 1.90),
    'full':    (2.6, 2.70),
}
TAILS = {            # tw = end width as a share of max width; end treatment
    'squash':    dict(tw=0.56, end='squash'),
    'square':    dict(tw=0.56, end='square'),
    'round':     dict(tw=0.44, end='round'),
    'round_pin': dict(tw=0.24, end='round'),
    'pin':       dict(tw=0.00, end='pin'),
    'swallow':   dict(tw=0.60, end='swallow'),
    'fish':      dict(tw=0.76, end='fish'),
    'diamond':   dict(tw=0.58, end='diamond'),
}
SCHEMES = {          # A base, B main graphic colour, C pinline / second colour
    'classic': ('#F7EFE2', '#E8615F', '#17687F'),
    'sunset':  ('#FCD265', '#FF5D7A', '#2B1055'),
    'mint':    ('#BFF3E0', '#1B8C93', '#FFD23F'),
    'ink':     ('#232A4D', '#63D6C0', '#FF5D7A'),
    'clear':   ('#F4FFF9', '#63D6C0', '#F79A4B'),
    'coral':   ('#E8615F', '#F7EFE2', '#123A58'),
}
GRAPHICS = ['solid', 'rails', 'nose_dip', 'tail_dip', 'stripes', 'panel', 'slash', 'checker', 'sunburst', 'split']


def rgb(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, k):
    return tuple(round(a[i] + (b[i] - a[i]) * k) for i in range(3))


def ramp(c):
    """light, mid, dark tones of one colour (dark leans toward the ink blue, light toward warm white)."""
    return mix(c, (255, 250, 235), 0.42), c, mix(c, INK, 0.34)


def half_widths(cls, nose, tail):
    C = CLASSES[cls]
    H = round(C['L'] * PPI)
    W = C['W'] * PPI / 2
    wp = C['wp']
    ne, nq = NOSES[nose]
    T = TAILS[tail]
    tw = T['tw'] * C['twk']
    hw = []
    for y in range(H):
        t = (y + 0.5) / H
        if t < wp:
            u = (wp - t) / wp
            f = (1 - u ** ne) ** (1 / nq)
        else:
            v = (t - wp) / (1 - wp)
            if T['end'] == 'pin':
                f = (1 - v ** 2.3) ** (1 / 1.2)
            else:
                f = tw + (1 - tw) * (1 - v ** 2.2) ** (1 / 1.6)
        hw.append(W * f)
    # end treatments over the last rows
    end = T['end']
    if end == 'squash':
        for i, cut in enumerate((2.6, 1.2, 0.4)):
            hw[H - 1 - i] -= cut
    elif end == 'round':
        r = max(3, round(hw[H - 1] * 1.15))
        base = hw[H - r - 1] if H - r - 1 >= 0 else hw[H - 1]
        for i in range(r):
            p = (i + 1) / r
            hw[H - r + i] = min(hw[H - r + i], base * math.sqrt(max(0.0, 1 - p * p)) + 0.3)
    elif end == 'diamond':
        d = max(4, round(H * 0.045))
        for i in range(d):
            hw[H - d + i] *= 1 - (i + 0.6) / d
    notch = {}
    if end in ('swallow', 'fish'):
        d = round(H * (0.075 if end == 'swallow' else 0.15))
        k = 0.62 if end == 'swallow' else 0.86
        for i in range(d):
            notch[H - d + i] = hw[H - d + i] * k * ((i + 1) / d)
        for i in range(2):                       # soften the tips
            hw[H - 1 - i] -= (1.4, 0.5)[i]
    return H, hw, notch


def slot(graphic, x, y, hwy, H, cx):
    """Which scheme colour a pixel takes: 0 base, 1 main, 2 second."""
    t = (y + 0.5) / H
    edge = hwy - abs(x)                          # pixels in from the rail
    if graphic == 'solid':
        return 0
    if graphic == 'rails':
        return 1 if edge < 4.5 else (2 if edge < 5.5 else 0)
    if graphic == 'nose_dip':
        b = 0.26 + 0.012 * x
        return 1 if t < b - 0.012 else (2 if t < b else 0)
    if graphic == 'tail_dip':
        b = 0.72 - 0.010 * x
        return 1 if t > b + 0.012 else (2 if t > b else 0)
    if graphic == 'stripes':
        if -8.5 <= x <= -5.5:
            return 1
        if -4.5 <= x <= -3.5:
            return 2
        return 0
    if graphic == 'panel':
        if 0.14 < t < 0.70 and edge > 6.5:
            return 1
        if 0.13 < t < 0.71 and edge > 5.5:
            return 2
        return 0
    if graphic == 'slash':
        if 0.24 < t < 0.70:
            k = int((y + x * 1.3 + 400) // 6) % 5
            return 1 if k in (0, 1) else (2 if k == 3 else 0)
        return 0
    if graphic == 'checker':
        if t < 0.30:
            return 1 if (int((x + 60) // 4) + y // 4) % 2 == 0 else 0
        return 2 if t < 0.312 else 0
    if graphic == 'sunburst':
        if t < 0.80:
            a = math.atan2(x, H * 0.86 - y)
            return 1 if int((a + math.pi) / (math.pi / 15)) % 2 == 0 else 0
        return 0
    if graphic == 'split':
        return 2 if abs(x) < 1 else (1 if x > 0 else 0)
    return 0


def draw_board(cls, nose=None, tail=None, graphic='solid', scheme='classic'):
    C = CLASSES[cls]
    nose = nose or C['nose']
    tail = tail or C['tail']
    H, hw, notch = half_widths(cls, nose, tail)
    Wpx = int(max(hw) * 2) + 6
    cx = Wpx // 2
    cols = [ramp(rgb(c)) for c in SCHEMES[scheme]]
    inside = [[False] * Wpx for _ in range(H + 4)]
    oy = 2
    for y in range(H):
        for x in range(Wpx):
            dx = x - cx + 0.5
            if abs(dx) <= hw[y] and not (y in notch and abs(dx) < notch[y]):
                inside[y + oy][x] = True
    img = Image.new('RGBA', (Wpx, H + 4), (0, 0, 0, 0))
    px = img.load()

    def ins(xx, yy):
        return 0 <= yy < H + 4 and 0 <= xx < Wpx and inside[yy][xx]

    pad_top, pad_bot = int(H * 0.80), int(H * 0.945)
    for yy in range(H + 4):
        for x in range(Wpx):
            if not inside[yy][x]:
                continue
            y = yy - oy
            dx = x - cx + 0.5
            if not (ins(x - 1, yy) and ins(x + 1, yy) and ins(x, yy - 1) and ins(x, yy + 1)):
                px[x, yy] = INK + (255,)
                continue
            light, mid, dark = cols[slot(graphic, dx, y, hw[y], H, cx)]
            # distance to the edge on the lit (left/top) and shaded (right/bottom) sides
            l = 0
            while ins(x - l - 1, yy) and l < 6:
                l += 1
            r = 0
            while ins(x + r + 1, yy) and r < 6:
                r += 1
            c = mid
            if l <= 2:
                c = light
            elif l == 3 and (x + yy) % 2 == 0:
                c = light
            if r <= 3:
                c = dark
            elif r == 4 and (x + yy) % 2 == 0:
                c = dark
            if not ins(x, yy + 2) or not ins(x + 1, yy + 2):
                c = dark
            # gloss streak on the upper left
            g = dx + (y - H * 0.20) * 0.42
            if H * 0.10 < y < H * 0.33 and -hw[y] * 0.62 < dx < -hw[y] * 0.30 and -1.2 < g + hw[y] * 0.46 < 1.2:
                c = mix(light, (255, 255, 255), 0.6)
            # stringer
            if abs(dx) < 0.6 and y > 3 and y < H - 4:
                c = mix(c, INK, 0.38)
            px[x, yy] = c + (255,)
    # traction pad, leash plug, maker's mark
    if C['pad']:
        for y in range(pad_top, pad_bot):
            padw = min(hw[y] - 3.5, hw[pad_top] * 0.74)
            for x in range(Wpx):
                dx = x - cx + 0.5
                if abs(dx) <= padw and inside[y + oy][x] and px[x, y + oy][:3] != INK and not (y in notch and abs(dx) < notch[y] + 2):
                    base = (44, 50, 78)
                    if (y - pad_top) % 4 == 3:
                        base = (72, 80, 112)                      # grooves
                    if abs(dx) < 0.6:
                        base = (28, 32, 54)                       # centre split
                    if y >= pad_bot - 2:
                        base = (92, 102, 138)                     # kick
                    if y == pad_top or abs(abs(dx) - padw) < 0.9:
                        base = (28, 32, 54)
                    px[x, y + oy] = base + (255,)
    py = int(H * 0.962)
    if py + oy < H + 3 and inside[py + oy][cx] and py not in notch:
        px[cx, py + oy] = (244, 255, 249, 255)
        px[cx - 1, py + oy] = (244, 255, 249, 255)
    my = int(H * 0.36)
    mark = mix(rgb(SCHEMES[scheme][2]), INK, 0.15)
    for ddx, ddy in ((0, -2), (-1, -1), (0, -1), (1, -1), (-2, 0), (-1, 0), (1, 0), (2, 0), (-1, 1), (0, 1), (1, 1), (0, 2)):
        xx, yy = cx + 5 + ddx, my + ddy + oy
        if ins(xx, yy) and px[xx, yy][:3] != INK:
            px[xx, yy] = mark + (255,)
    return img


def draw_side(cls, scheme='classic'):
    """Side profile, nose to the right: shows nose/tail rocker, thickness and the fin setup."""
    C = CLASSES[cls]
    S = C['side']
    L = round(C['L'] * PPI)
    Hh = S['rn'] + S['th'] + 14
    img = Image.new('RGBA', (L + 4, Hh), (0, 0, 0, 0))
    px = img.load()
    light, mid, dark = ramp(rgb(SCHEMES[scheme][0]))
    base = S['rn'] + S['th'] + 1
    cells = set()
    for x in range(L):
        t = 1 - (x + 0.5) / L                    # 0 at the nose (right)
        lift = 0.0
        if t < 0.34:
            lift = S['rn'] * ((0.34 - t) / 0.34) ** 2.1
        elif t > 0.72:
            lift = S['rt'] * ((t - 0.72) / 0.28) ** 2
        th = max(1.0, S['th'] * math.sin(math.pi * min(1, max(0, t * 0.96 + 0.02))) ** 0.55)
        bot = base - lift
        for y in range(int(round(bot - th)), int(round(bot)) + 1):
            cells.add((x + 2, y))
    fins = []
    tail_x = 2
    if S['fins'] in ('thruster', '2+1'):
        fins = [(tail_x + 6, 6, 6), (tail_x + 15, 5, 5)]
    if S['fins'] == '2+1':
        fins = [(tail_x + 8, 9, 9), (tail_x + 19, 4, 4)]
    if S['fins'] == 'single':
        fins = [(tail_x + 9, 10, 11)]
    fin_cells = set()
    for fx, fw, fh in fins:
        t = 1 - (fx + 0.5 - 2) / L
        lift = S['rt'] * ((t - 0.72) / 0.28) ** 2 if t > 0.72 else 0
        top = int(round(base - lift)) + 1
        for j in range(fh):
            w = max(1, round(fw * (1 - j / fh) ** 0.8))
            for i in range(w):
                fin_cells.add((fx - j // 2 + i - w // 3, top + j))
    allc = cells | fin_cells
    for (x, y) in allc:
        if not (0 <= x < L + 4 and 0 <= y < Hh):
            continue
        edge = not all(n in allc for n in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)))
        if edge:
            c = INK
        elif (x, y) in fin_cells and (x, y) not in cells:
            c = (58, 66, 98)
        else:
            c = light if (x, y - 2) not in cells else (dark if (x, y + 2) not in cells else mid)
        px[x, y] = c + (255,)
    return img


def save(img, name):
    img.resize((img.width * SCALE, img.height * SCALE), Image.NEAREST).save(os.path.join(OUT, name + '.png'), optimize=True)
    return dict(file=name + '.png', w=img.width * SCALE, h=img.height * SCALE)


def main():
    os.makedirs(OUT, exist_ok=True)
    index = dict(classes=[], sides=[], tails=[], noses=[], graphics=[], schemes=[], generated=[])
    class_look = {'shortboard': ('stripes', 'classic'), 'midlength': ('rails', 'mint'), 'gun': ('nose_dip', 'coral'), 'longboard': ('panel', 'clear')}
    for cls, (g, s) in class_look.items():
        index['classes'].append(dict(save(draw_board(cls, graphic=g, scheme=s), f'class-{cls}'), label=cls))
        index['sides'].append(dict(save(draw_side(cls, s), f'side-{cls}'), label=cls))
    for tail in TAILS:
        index['tails'].append(dict(save(draw_board('shortboard', tail=tail, graphic='solid', scheme='classic'), f'tail-{tail}'), label=tail.replace('_', ' ')))
    for nose in NOSES:
        index['noses'].append(dict(save(draw_board('midlength', nose=nose, tail='round', graphic='solid', scheme='clear'), f'nose-{nose}'), label=nose))
    for g in GRAPHICS:
        index['graphics'].append(dict(save(draw_board('shortboard', graphic=g, scheme='classic'), f'graphic-{g}'), label=g.replace('_', ' ')))
    for s in SCHEMES:
        index['schemes'].append(dict(save(draw_board('shortboard', graphic='stripes', scheme=s), f'scheme-{s}'), label=s))
    rnd = random.Random(2026)
    seen = set()
    while len(index['generated']) < 8:
        combo = (rnd.choice(list(CLASSES)), rnd.choice(list(NOSES)), rnd.choice(list(TAILS)), rnd.choice(GRAPHICS[1:]), rnd.choice(list(SCHEMES)))
        if combo in seen:
            continue
        seen.add(combo)
        cls, nose, tail, g, s = combo
        n = len(index['generated']) + 1
        index['generated'].append(dict(save(draw_board(cls, nose, tail, g, s), f'generated-{n:02d}'), label=f'{cls} / {nose} nose / {tail.replace("_", " ")} / {g.replace("_", " ")}'))
    index['combinations'] = dict(classes=len(CLASSES), noses=len(NOSES), tails=len(TAILS), graphics=len(GRAPHICS),
                                 shapes=len(CLASSES) * len(NOSES) * len(TAILS), with_graphics=len(CLASSES) * len(NOSES) * len(TAILS) * len(GRAPHICS))
    json.dump(index, open(os.path.join(OUT, 'index.json'), 'w'), indent=1)
    print(index['combinations'])


if __name__ == '__main__':
    main()
