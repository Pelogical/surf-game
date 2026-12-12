#!/usr/bin/env python3
"""Barrel anticipation clips (2026-12-12): the game view alone, or the game view with a diagnostic panel.

usage: barrel_debug.py FRAMES_DIR OUT.mp4 [--plain] [--title T]
FRAMES_DIR holds 00000.png... and state.jsonl from FreeMovementFilmTests (PLAYTEST_FILM).

The panel shows the barrel phase (normal, forming, approach, entry, deep, exit, missed, collapse), the forecast
seconds until the lip throws and until the covered stretch reaches the rider, how much is covered, the time scale,
the camera's clearance from the water (and frames corrected / in the water), a top-down plot of the rider, the
camera's wanted point and its actual point, the thumb, and a strip of the whole ride (phase, cover, clearance) with
a cursor.
"""
import json, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

args = [a for a in sys.argv[1:] if not a.startswith('--')]
plain = '--plain' in sys.argv
title = sys.argv[sys.argv.index('--title') + 1] if '--title' in sys.argv else None
if title in args: args.remove(title)
src, out = args[0], args[1]
title = title or os.path.basename(src.rstrip('/'))
K = 3
PW = 0 if plain else 330
font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf', 14)
big = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 17)
states = [json.loads(l) for l in open(os.path.join(src, 'state.jsonl')) if l.strip()]
COL = {'normal': (90, 100, 120), 'forming': (240, 200, 60), 'approach': (250, 140, 40), 'entry': (60, 200, 250),
       'deep': (40, 120, 255), 'exit': (80, 220, 120), 'missed': (220, 70, 70), 'collapse': (200, 40, 160)}
n = len(states)
maxCover = max(1, max(s.get('cover', 0) for s in states))
tmp = tempfile.mkdtemp()
fixes = viol = 0
for st in states:
    f = st['f']
    img = Image.open(os.path.join(src, '%05d.png' % f)).convert('RGB').resize((130 * K, 282 * K), Image.NEAREST)
    canvas = Image.new('RGB', (130 * K + PW, 282 * K), (14, 20, 32))
    canvas.paste(img, (0, 0))
    if not plain:
        fixes += st.get('camFix', 0); viol += st.get('camViol', 0)
        d = ImageDraw.Draw(canvas)
        x0 = 130 * K + 12
        d.text((x0, 10), title, font=big, fill=(240, 240, 240))
        ph = st.get('flow', 'normal')
        d.rectangle((x0, 38, x0 + PW - 24, 66), fill=COL.get(ph, (90, 90, 90)))
        d.text((x0 + 8, 43), ph.upper() + (('  (' + st['miss'] + ')') if st.get('miss') and ph == 'missed' else ''), font=big, fill=(10, 10, 20))
        te, ee = st.get('throwEta', -1), st.get('entryEta', -1)
        rows = [
            'lip throws in  %s' % ('%.1f s' % (te / 60) if te >= 0 else '-'),
            'cover reaches  %s' % ('%.1f s' % (ee / 60) if ee >= 0 else '-'),
            'covered        %.1f m' % (st.get('cover', 0) / 1000),
            'gap to foam    %.1f m' % (st['gap'] / 1000),
            'time scale     %.2f' % st.get('slow', 1),
            'cam clearance  %.2f wu' % st.get('camClear', 0),
            'cam corrected  %d frames' % fixes,
            'cam in water   %d frames' % viol,
            'approach blend %.2f  tube %.2f' % (st.get('camAp', 0), st.get('camTube', 0)),
            'frame %d  tick %d' % (f, st['tick']),
        ]
        y = 76
        for r in rows:
            d.text((x0, y), r, font=font, fill=(220, 225, 235)); y += 19
        # top-down: X along the wave (right), Z toward the beach (down); rider at the centre
        box = (x0, y + 6, x0 + PW - 24, y + 186)
        d.rectangle(box, outline=(80, 95, 120))
        d.text((box[0] + 4, box[1] + 2), 'top view (along wave ->)', font=font, fill=(150, 160, 180))
        cx, cy = (box[0] + box[2]) / 2, (box[1] + box[3]) / 2 + 8
        S = 9.0
        rx, rz = st['rider'][0], st['rider'][2]
        def pt(p): return (cx + (p[0] - rx) * S, cy + (p[2] - rz) * S)
        def dot(p, c, r):
            x, yy = pt(p); x = min(max(x, box[0] + 3), box[2] - 3); yy = min(max(yy, box[1] + 3), box[3] - 3)
            d.ellipse((x - r, yy - r, x + r, yy + r), fill=c)
        dot(st['camT'], (120, 120, 255), 4)
        dot(st['cam'], (255, 255, 255), 5)
        dot(st['rider'], (255, 120, 120), 5)
        d.text((box[0] + 4, box[3] - 18), 'rider  cam  cam target', font=font, fill=(150, 160, 180))
        # side view: height of rider and camera
        y = box[3] + 8
        d.text((x0, y), 'cam height %.1f  rider %.1f wu' % (st['cam'][1], st['rider'][1]), font=font, fill=(220, 225, 235))
        # thumb
        y += 24
        pad = (x0, y, x0 + 110, y + 150)
        d.rectangle(pad, outline=(90, 110, 140), width=2)
        if st['touch']:
            sx = (pad[2] - pad[0]) / 390.0
            tx = pad[0] + st['tx'] * sx; ty = pad[1] + st['ty'] * sx * 0.64
            d.ellipse((tx - 8, ty - 8, tx + 8, ty + 8), fill=(255, 200, 60))
        d.text((pad[2] + 10, pad[1] + 4), 'thumb', font=font, fill=(150, 160, 180))
        d.text((pad[2] + 10, pad[1] + 24), 'brake %d' % st.get('brake', 0), font=font, fill=(150, 160, 180))
        # strip of the whole ride: phase colour, cover (yellow), clearance (white)
        sy0 = 282 * K - 120
        sx0, sw = x0, PW - 24
        for i, s in enumerate(states):
            x = sx0 + int(i * sw / n)
            d.line((x, sy0, x, sy0 + 20), fill=COL.get(s.get('flow', 'normal'), (90, 90, 90)))
            hcov = int(40 * s.get('cover', 0) / maxCover)
            d.point((x, sy0 + 70 - hcov), fill=(250, 220, 80))
            hc = int(min(40, max(0, s.get('camClear', 0) * 10)))
            d.point((x, sy0 + 110 - hc), fill=(230, 230, 230))
        cxr = sx0 + int(states.index(st) * sw / n)
        d.line((cxr, sy0 - 4, cxr, sy0 + 112), fill=(255, 60, 60), width=2)
        d.text((sx0, sy0 - 20), 'ride: phase / cover / cam clearance', font=font, fill=(150, 160, 180))
    canvas.save(os.path.join(tmp, '%05d.png' % f))
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', os.path.join(tmp, '%05d.png'),
                '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2', '-pix_fmt', 'yuv420p', '-c:v', 'libx264', '-crf', '20', out], check=True)
print(out)
