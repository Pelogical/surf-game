"""SURF.EXE wave effects as pixel sprite sheets (deterministic).

Style follows the owner's lip direction (Dec 5): clumpy, connected foam with a dark navy outline, pale blue inside
shading and scattered white spray dots, no soft blobs. Every sheet is one row of frames on a transparent ground,
drawn at game pixel size (1 art px = 2 pt on device). The game places, mirrors and tints them; nothing here touches
the simulation.

    python3 tools/art/fx/fx.py      # writes art/fx/*.png, art/fx/index.json and art/fx/review/*.png
"""
import json, math, os, random
from PIL import Image

OUT = os.path.join(os.path.dirname(__file__), '..', '..', '..', 'art', 'fx')
WHITE, PALE, SHADE, INK = (244, 255, 249, 255), (191, 243, 224, 255), (120, 190, 220, 255), (26, 58, 107, 255)

def blobs_frame(w, h, balls, dots, thresh=1.0):
    """balls: (x, y, r); a metaball field thresholded, outlined in ink, shaded pale on the lower-right."""
    im = Image.new('RGBA', (w, h), (0, 0, 0, 0)); px = im.load()
    field = [[0.0] * w for _ in range(h)]
    for (bx, by, r) in balls:
        x0, x1 = max(0, int(bx - r * 2)), min(w, int(bx + r * 2) + 1)
        y0, y1 = max(0, int(by - r * 2)), min(h, int(by + r * 2) + 1)
        for y in range(y0, y1):
            for x in range(x0, x1):
                d2 = (x + .5 - bx) ** 2 + (y + .5 - by) ** 2
                field[y][x] += r * r / (d2 + 1e-3)
    inside = [[field[y][x] >= thresh for x in range(w)] for y in range(h)]
    for y in range(h):
        for x in range(w):
            if not inside[y][x]:
                continue
            below = y + 1 < h and inside[y + 1][x]
            right = x + 1 < w and inside[y][x + 1]
            deep = field[y][x] > thresh * 2.2
            px[x, y] = WHITE if (deep or not below or not right) and field[y][x] > thresh * 1.25 else PALE
            if field[y][x] < thresh * 1.25 and (y + 1 >= h or not inside[y + 1][x]):
                px[x, y] = SHADE
    for y in range(h):
        for x in range(w):
            if inside[y][x]:
                continue
            if any(0 <= x + dx < w and 0 <= y + dy < h and inside[y + dy][x + dx] for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = INK
    for (dx, dy, big) in dots:
        dx, dy = int(dx), int(dy)
        for a in range(2 if big else 1):
            for b in range(2 if big else 1):
                if 0 <= dx + a < w and 0 <= dy + b < h and px[dx + a, dy + b][3] == 0:
                    px[dx + a, dy + b] = WHITE if (dx + dy) % 3 else PALE
    return im

def strip(frames):
    w, h = frames[0].size
    s = Image.new('RGBA', (w * len(frames), h), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        s.paste(f, (i * w, 0))
    return s

def turn_spray(tier):
    """Fan thrown off the tail at the end of a turn's swing. Origin = tail at bottom-centre. Thrown up and back."""
    n, size, W, H = [(14, 3.2, 48, 40), (24, 4.0, 64, 52), (38, 5.0, 88, 72)][tier]
    rnd = random.Random(10 + tier)
    parts = [(rnd.uniform(-2.5, -0.6), rnd.uniform(.55, 1.0), rnd.uniform(.6, 1.0)) for _ in range(n)]  # angle, speed, size
    frames = []
    for f in range(8):
        t = (f + 1) / 8
        balls, dots = [], []
        for (a, sp, sz) in parts:
            d = sp * (t ** .6) * W * .62
            x = W * .7 + math.cos(a) * d
            y = H - 4 + math.sin(a) * d * 1.05 + (t * t) * H * .22
            r = size * sz * (.45 + .4 * (1 - t)) * (.6 if f == 0 else 1)
            if r > 1.1:
                balls.append((x, y, r))
            else:
                dots.append((x, y, sz > .85))
            if t > .3 and rnd.random() < .5:
                dots.append((x + rnd.uniform(-4, 4), y + rnd.uniform(-4, 4), False))
        frames.append(blobs_frame(W, H, balls, dots, 1.35))
    return strip(frames), (W, H), 8

def rail_trail():
    """Looping foam line left on the face behind the board while carving and trimming. 4 frames, scrolls down."""
    W, H = 16, 48
    rnd = random.Random(3)
    frames = []
    for f in range(4):
        balls, dots = [], []
        for i in range(10):
            y = (i * 6 + f * 1.5) % H
            balls.append((W / 2 + rnd.uniform(-1.5, 1.5), y, 2.2 * (1 - y / H * .6)))
        for i in range(8):
            dots.append((W / 2 + rnd.uniform(-6, 6), rnd.uniform(0, H), False))
        frames.append(blobs_frame(W, H, balls, dots))
    return strip(frames), (W, H), 4

def lip_spray():
    """Spray thrown off the crest toward the shore on top turns and floaters (arching claw clumps)."""
    W, H = 72, 64
    rnd = random.Random(7)
    claws = [(rnd.uniform(8, 60), rnd.uniform(.7, 1.2)) for _ in range(7)]
    frames = []
    for f in range(8):
        t = (f + 1) / 8
        balls, dots = [], []
        for (x0, s) in claws:
            for k in range(5):
                u = k / 5
                a = -1.45 - u * 1.6 * (.4 + t)
                L = 8 + 30 * t * s
                x = x0 + math.cos(a) * L * u
                y = H - 6 + math.sin(a) * L * u * 1.5 + t * t * 10 * u
                balls.append((x, y, (2.8 - u * 1.8) * (1 - t * .45)))
            for _ in range(4):
                dots.append((x0 + rnd.uniform(-10, 18) * t, H - 8 - rnd.uniform(0, 30) * t + t * t * 14, rnd.random() < .3))
        frames.append(blobs_frame(W, H, balls, dots, 1.3))
    return strip(frames), (W, H), 8

def landing_splash():
    W, H = 56, 32
    rnd = random.Random(5)
    frames = []
    for f in range(6):
        t = (f + 1) / 6
        balls, dots = [], []
        for i in range(12):
            a = math.pi + (i / 11) * math.pi
            d = 6 + 20 * t
            x, y = W / 2 + math.cos(a) * d, H - 4 + math.sin(a) * d * .45 + t * t * 8
            balls.append((x, y, 3.2 * (1 - t * .7)))
            if t > .3:
                dots.append((x + rnd.uniform(-5, 5), y - rnd.uniform(2, 8), rnd.random() < .3))
        frames.append(blobs_frame(W, H, balls, dots))
    return strip(frames), (W, H), 6

def board_shadow():
    """Soft board shadow on the face, one frame per board class, drawn nose-up; the game rotates it to the heading."""
    lens = {'shortboard': 40, 'midlength': 48, 'gun': 54, 'longboard': 62}
    frames = []
    for cls, L in lens.items():
        W, H = 14, 66
        im = Image.new('RGBA', (W, H), (0, 0, 0, 0)); px = im.load()
        for y in range(H):
            for x in range(W):
                u = (y - H / 2) / (L / 2)
                if abs(u) > 1:
                    continue
                half = 5.5 * math.cos(u * math.pi / 2) ** .6
                if abs(x + .5 - W / 2) <= half and (x + y) % 2 == 0:
                    px[x, y] = (18, 58, 88, 150)
        frames.append(im)
    return strip(frames), (14, 66), 4

def main():
    os.makedirs(os.path.join(OUT, 'review'), exist_ok=True)
    index = {}
    jobs = {'turn_spray_small': lambda: turn_spray(0), 'turn_spray_medium': lambda: turn_spray(1), 'turn_spray_large': lambda: turn_spray(2),
            'rail_trail': rail_trail, 'lip_spray': lip_spray, 'landing_splash': landing_splash, 'board_shadow': board_shadow}
    for name, fn in jobs.items():
        sheet, (w, h), n = fn()
        sheet.save(os.path.join(OUT, name + '.png'))
        rv = Image.new('RGBA', sheet.size, (31, 127, 196, 255)); rv.alpha_composite(sheet)
        rv.resize((sheet.width * 4, sheet.height * 4), Image.NEAREST).save(os.path.join(OUT, 'review', name + '_x4.png'))
        index[name] = {'file': name + '.png', 'frameSize': [w, h], 'frames': n}
    index['board_shadow']['frameNames'] = ['shortboard', 'midlength', 'gun', 'longboard']
    json.dump({'status': 'generated, awaiting owner review', 'sheets': index}, open(os.path.join(OUT, 'index.json'), 'w'), indent=1)
    print(json.dumps(index))

main()
