#!/usr/bin/env python3
"""Composes PlaytestFilmTests frames into a phone-shaped clip with a thumb panel.

usage: compose.py FRAMES_DIR OUT.mp4 [title]
FRAMES_DIR holds 00000.png... (130x282 RideScene frames) and state.jsonl (one line per frame).
The panel shows the thumb on a phone-sized pad (touch, position, brake), the ride state (phase, height on the
face, gap to the white water, speed), the turn's power and the slowdown, and the rules' events as they happen.
"""
import json, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

src, out = sys.argv[1], sys.argv[2]
title = sys.argv[3] if len(sys.argv) > 3 else os.path.basename(src.rstrip('/'))
K = 3                      # 130x282 -> 390x846
PW = 260                   # panel width
font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf', 15)
big = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf', 18)
states = [json.loads(l) for l in open(os.path.join(src, 'state.jsonl')) if l.strip()]
tmp = tempfile.mkdtemp()
recent = []
for st in states:
    f = st['f']
    img = Image.open(os.path.join(src, '%05d.png' % f)).convert('RGB').resize((130 * K, 282 * K), Image.NEAREST)
    canvas = Image.new('RGB', (130 * K + PW, 282 * K), (14, 20, 32))
    canvas.paste(img, (0, 0))
    d = ImageDraw.Draw(canvas)
    x0 = 130 * K + 14
    d.text((x0, 12), title, font=big, fill=(240, 240, 240))
    # thumb pad: the phone screen scaled to the panel
    pad = (x0, 50, x0 + PW - 28, 50 + int((PW - 28) * 2.16))
    d.rectangle(pad, outline=(90, 110, 140), width=2)
    sx = (pad[2] - pad[0]) / 390.0
    if st['touch']:
        tx = pad[0] + st['tx'] * sx; ty = pad[1] + st['ty'] * sx
        r = 14
        d.ellipse((tx - r, ty - r, tx + r, ty + r), fill=(255, 200, 60))
    else:
        d.text((pad[0] + 70, pad[1] + 200), 'thumb lifted', font=font, fill=(160, 170, 190))
    y = pad[3] + 12
    rows = [
        'phase  %s' % st['phase'],
        'steer  %+4d  brake %3d' % (st['steer'], st['brake']),
        'height %4d / 1024 lip' % st['hQ'],
        'pocket %5.1f m ahead' % (st['gap'] / 1000.0),
        'speed  %5.1f m/s' % (st['v'] / 1000.0),
        'energy %3d%%' % round(st.get('mom', 0) * 100 / 1024.0),
        'power  %.2f' % (st['power'] / 1024.0) if st['phase'] in ('swing', 'recover') else 'power  -',
        'time   x%.2f' % st['slow'],
        'outcome %s' % st['outcome'],
    ]
    for r_ in rows:
        d.text((x0, y), r_, font=font, fill=(220, 225, 235)); y += 20
    for e in st['ev']:
        recent.append([e, 45])
    recent = [[e, n - 1] for e, n in recent if n > 0][-5:]
    y += 6
    for e, n in recent:
        d.text((x0, y), e[:28], font=font, fill=(120, 230, 160)); y += 18
    canvas.save(os.path.join(tmp, '%05d.png' % f))
subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', os.path.join(tmp, '%05d.png'),
                '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', out], check=True)
print(out, len(states), 'frames')
