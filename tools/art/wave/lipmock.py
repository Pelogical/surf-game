# Correct-scale riding-view mockup built from the style test pieces (backdrop, wave v3 foam and blues, surfer).
# The owner-approved reference study for the lip, spray and face (sprint B brief, appendix; 2026-12-05). Kept as it was
# approved, for its shapes and constants: the app's drawing is WaveRenderer.swift. Its white-water block is the version
# the owner did NOT approve. Only the asset folder R is changed: put 01_backdrop.png (art/backdrop) and the style test's
# clean/03_surfer.png (branch art/style-test-01) next to this file, or set SURF_STUDY_ASSETS.
#   python3 tools/art/wave/lipmock.py 3.15 3.98 out.png    the approved frame
#   python3 tools/art/wave/lipmock.py 1.7 2.55 out.png     the head-high framing
import math, random, os
from PIL import Image, ImageDraw
import numpy as np
R = os.environ.get('SURF_STUDY_ASSETS', os.path.dirname(os.path.abspath(__file__))) + '/'
W, H = 195, 422
fW, fH = 216, 384
sc = max(390 / fW, 844 / fH); offX = (390 - fW * sc) / 2; k = sc / 2
import sys
HEAD = float(sys.argv[1]); KY = float(sys.argv[2]); OUT = sys.argv[3]
CF = dict(dist=7.28, focal=300, yaw=0.26, cx=0.6, hor=0.2, fx=0.72, kx=0.42, ky=KY, fy=0.75)
faceW = 7 * .85
V = dict(s=30.0, h=0.30, foam=27.2)

def lf(d):
    if d < 0: return max(.25, .9 + d * .23)
    if d <= 8: return .9
    if d <= 15: return .9 + (d - 8) / 7 * .15
    return min(1.3, 1.05 + (d - 15) / 15 * .18)
def crest(s): return HEAD * lf(s - V['foam']) / .9
def wp(s, h): return ((.5 - h) * faceW, (min(h, 1.1) ** 1.8) * crest(s) if h > 0 else 0.0)
sa = wp(V['s'], V['h'])
camX = sa[0] * CF['fx'] + faceW * CF['kx']; camY = sa[1] * CF['fy'] + CF['ky']; camS = V['s'] - CF['dist']
horY = fH * CF['hor'] * k
def proj(s, x, y):
    dx = x - camX; dz0 = s - camS; cy, sy = math.cos(CF['yaw']), math.sin(CF['yaw'])
    xr = dx * cy + dz0 * sy; dz = max(.7, -dx * sy + dz0 * cy)
    return ((offX + (fW * CF['cx'] + xr * CF['focal'] / dz) * sc) / 2, ((fH * CF['hor'] + (camY - y) * CF['focal'] / dz) * sc) / 2, CF['focal'] / dz * k)
def on(s, h, lift=0.0):
    x, y = wp(s, h); return proj(s, x, y + lift)

NAVY = (10, 30, 57); DEEP = (15, 45, 80)
BANDS = [(23, 74, 134), (19, 97, 173), (37, 113, 190), (43, 139, 223), (61, 174, 233), (81, 200, 237), (143, 218, 244), (172, 234, 250)]
WHITE = (247, 254, 253); PALE = (191, 228, 245); PALE2 = (228, 246, 253)
rnd = random.Random(7)
def hsh(a, b):
    n = (int(a) * 73856093 ^ int(b) * 19349663) & 0xffffffff; n = ((n ^ (n >> 13)) * 1274126177) & 0xffffffff; return (n & 0xffff) / 65536

img = Image.new('RGB', (W, H), BANDS[2]); d = ImageDraw.Draw(img)
bd = Image.open(R + '01_backdrop.png').convert('RGB')
y0 = int(round(horY)) - 100
img.paste(bd.crop((150, 0, 150 + W, 150)), (0, y0))
seaRow = bd.crop((150, 149, 150 + W, 150))
for y in range(y0 + 150, H): img.paste(seaRow, (0, y))

def band(h, s):
    hh = h
    if hh > .88: return 0
    if hh > .72: return 1
    if hh > .55: return 2
    if hh > .38: return 3
    if hh > .22: return 4
    if hh > .08: return 5
    if hh > -.25: return 6
    return 7
ds = .3; hs = [-1.6 + i * .04 for i in range(int(2.6 / .04) + 1)]
s = V['s'] + 60
foam = np.zeros((H, W), np.uint8)
foamImg = Image.new('L', (W, H), 0); fd = ImageDraw.Draw(foamImg)
sclImg = Image.new('L', (W, H), 0); sd = ImageDraw.Draw(sclImg)
while s > camS + .9:
    broken = s < V['foam']
    for i in range(len(hs) - 1):
        h0, h1 = hs[i], hs[i + 1]
        q = [on(s, h0), on(s + ds, h0), on(s + ds, h1), on(s, h1)]
        pts = [(p[0], p[1]) for p in q]
        if max(p[1] for p in pts) < 0 or min(p[1] for p in pts) > H: continue
        b = band((h0 + h1) / 2, s)
        c = BANDS[b]
        if s >= V['foam'] and (h0 + h1) / 2 > .93 - .30 * max(.12, min(1.0, 1 - (s - V['foam']) / 15.0)): c = DEEP
        d.polygon(pts, fill=c)
        if broken and h0 > -.35:
            rag = .12 * math.sin(s * 5) + .1 * hsh(round(s * 4), 3)
            if h0 < 1.02 + rag: fd.polygon(pts, fill=5); sd.polygon(pts, fill=int(min(255, q[0][2])))
    s -= ds

s = V['s'] + 50
while s > camS + 1.2:
    if hsh(round(s * 3), 5) > .45:
        last = None
        for i in range(0, 44):
            h = .03 + i * .02
            p = on(s, h)
            if last and hsh(round(s * 3), i // 5) > .28:
                d.line([last, (p[0], p[1])], fill=BANDS[min(7, band(h, s) + 1)])
            last = (p[0], p[1])
    s -= .55 if s < V['s'] + 12 else 1.4
for n in range(140):
    ss = camS + 1.2 + rnd.random() * 30; hh = -1.5 + rnd.random() * 1.35
    p = on(ss, hh)
    if 0 <= p[1] < H: d.line([(p[0], p[1]), (p[0] + 2 + p[2] * .08, p[1])], fill=WHITE if rnd.random() > .5 else BANDS[7])

def throw(s): return max(.12, min(1.0, 1 - (s - V['foam']) / 15.0))
RX, RU, DROP = .58 * HEAD, .11 * HEAD, .34 * HEAD
def lip_pt(s, psi, t, pm=9.0):
    x0, y0 = wp(s, 1.0)
    x = x0 + RX * t * (1 - math.cos(psi))
    y = y0 + (RU * math.sin(psi) if psi < math.pi / 2 else RU - (RU + DROP * t) * (1 - math.sin(psi)))
    e = max(0.0, psi - .8 * pm)
    x -= 1.6 * RX * t * e * e; y -= .30 * HEAD * t * e
    return proj(s, x, y)
def vn(x, y=0.0):
    xi, yi = math.floor(x), math.floor(y); fx, fy = x - xi, y - yi
    fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
    a, b_ = hsh(xi, yi), hsh(xi + 1, yi); c, d_ = hsh(xi, yi + 1), hsh(xi + 1, yi + 1)
    return (a * (1 - fx) + b_ * fx) * (1 - fy) + (c * (1 - fx) + d_ * fx) * fy
def fbm(x, y=0.0): return .6 * vn(x, y) + .28 * vn(x * 2.3 + 17, y * 2.3 + 5) + .12 * vn(x * 5.1 + 3, y * 5.1 + 41)
def psibase(s): return math.pi * (.26 + .40 * throw(s))
def psimax(s):
    n = fbm(s * 1.9 + 100)
    claw = max(0.0, vn(s * 4.3 + 50) - .62) * 1.6
    small = abs(vn(s * 8.7 + 7) - .5) * .5
    return psibase(s) * (.58 + .60 * n + claw + small)
fa = np.asarray(foamImg).copy()
lipImg = Image.new('L', (W, H), 0); ld = ImageDraw.Draw(lipImg)
NP = 26; dl = .04
s = V['s'] + 55
xs = []
while s > V['foam'] - .3:
    t = throw(s); pm0, pm1 = psimax(s), psimax(s + dl)
    lenm = RX * t * pm0 + .3 * HEAD * t
    start = .10 + .16 * vn(s * 3.7 + 9)
    for kq in range(NP):
        f0, f1 = kq / NP, (kq + 1) / NP
        q = [lip_pt(s, pm0 * f0, t, pm0), lip_pt(s + dl, pm1 * f0, throw(s + dl), pm1), lip_pt(s + dl, pm1 * f1, throw(s + dl), pm1), lip_pt(s, pm0 * f1, t, pm0)]
        pts = [(p[0], p[1]) for p in q]
        if max(p[1] for p in pts) < 0 or min(p[1] for p in pts) > H: continue
        f = (f0 + f1) / 2
        if f < start: d.polygon(pts, fill=BANDS[5] if f0 < .05 else (BANDS[3] if f < start * .5 else BANDS[2])); ld.polygon(pts, fill=0)
        else:
            v = fbm(s * 2.6, f * lenm * 3.4 + s * .9) + .22 * f - .10
            ld.polygon(pts, fill=1 if v < .47 else 2 if v < .58 else 3 if v < .68 else 4); sd.polygon(pts, fill=int(min(255, q[0][2])))
    tip = lip_pt(s, pm0, t, pm0); xs.append((tip[0], tip[1], tip[2], s))
    s -= dl
la = np.asarray(lipImg)
px = img.load()
def grow(mask):
    g = mask.copy(); g[1:, :] |= mask[:-1, :]; g[:-1, :] |= mask[1:, :]; g[:, 1:] |= mask[:, :-1]; g[:, :-1] |= mask[:, 1:]; return g
ww = fa == 5
inner = np.zeros((H, W), np.int16); cur = ww.copy()
for i in range(1, 14):
    cur = ~grow(~cur) & cur; inner[cur] = i
for y in range(H):
    for x in range(W):
        if not ww[y, x]: continue
        de = inner[y, x]
        bump = 1 + 5 * vn(x / 7.0, y / 6.0 + 9) + 2 * max(0.0, vn(x / 3.0 + 17, y / 3.0) - .55)
        if de < bump: ww[y, x] = False; fa[y, x] = 0
for y in range(H):
    for x in range(W):
        if not ww[y, x]: continue
        ang = 6.2 * vn(x / 14.0 + 3, y / 14.0 - 2) + .7 * y / H
        dx, dy = math.cos(ang), math.sin(ang)
        xw = x + 7.0 * dx; yw = y + 7.0 * dy
        flow = .50 * vn(xw / 3.2, yw / 3.2 + 11) + .32 * vn(xw / 1.6 + 7, yw / 1.6 + 3) + .18 * vn(xw / 6.5 + 21, yw / 6.5)
        v = flow
        j = hsh(x, y)
        if j > .975: v += .22
        if v > .72:   fa[y, x] = 1
        elif v > .52: fa[y, x] = 2
        elif v > .32: fa[y, x] = 3
        else:         fa[y, x] = 4 if j > .55 else 3
fa[la > 0] = la[la > 0]
m = fa > 0
edge = grow(m) & ~m
for y in range(H):
    for x in range(W):
        if m[y, x]: px[x, y] = (WHITE, PALE, (159, 205, 232), NAVY if ww[y, x] else (125, 167, 196))[fa[y, x] - 1]
        elif edge[y, x] and y > horY - 30: px[x, y] = NAVY
scl = np.asarray(sclImg).astype(np.float32)
dist = np.zeros((H, W), np.int16); src = scl.copy(); cur = m.copy()
for i in range(1, 17):
    g = grow(cur); new = g & ~cur; dist[new] = i
    nb = np.maximum.reduce([np.roll(src, 1, 0), np.roll(src, -1, 0), np.roll(src, 1, 1), np.roll(src, -1, 1)])
    src[new] = nb[new]; cur = g
below = np.full((H, W), 99, np.int16)
for x in range(W):
    last = None
    for y in range(H - 1, -1, -1):
        if m[y, x]: last = y
        elif last is not None: below[y, x] = last - y
for y in range(2, H - 1):
    for x in range(1, W - 1):
        dg = dist[y, x]
        if dg == 0 or m[y, x]: continue
        reach = max(5.0, min(18.0, src[y, x] * .42))
        up = below[y, x]
        ur = min(24.0, reach * 1.8)
        pr = .62 * max(0.0, 1 - up / ur) ** 1.9 if up < ur else 0.0
        pr = max(pr, .34 * max(0.0, 1 - dg / (reach * .55)) ** 1.6)
        if dg == 1: pr *= .45
        r = rnd.random()
        if r < pr:
            px[x, y] = WHITE
            if r < pr * .10 and reach > 6: px[x + 1, y] = WHITE; px[x, y - 1] = WHITE
        elif r < pr * 1.25: px[x, y] = PALE2

sf = Image.open(R + '03_surfer.png').convert('RGBA')
rp = on(V['s'], V['h'])
for j in range(40):
    f = j / 40; p = on(V['s'] - .5 - f * 4.5, V['h'] + .05 * f)
    if 0 <= p[1] < H and hsh(j, 9) > .25: px[int(p[0]), int(p[1])] = WHITE;
img.paste(sf, (int(rp[0]) - 26, int(rp[1]) - 50), sf)
print('rider at', [round(v, 1) for v in rp], 'px per metre', round(rp[2], 1), 'crest y', round(on(V['s'], 1.0)[1], 1), 'foot y', round(on(V['s'], 0)[1], 1))
img.save(OUT)
img.crop((0, 96, 130, 226)).resize((130 * 6, 130 * 6), Image.NEAREST).save(OUT.replace('.png', '_lip.png'))
