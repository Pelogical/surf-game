#!/usr/bin/env python3
"""Contact sheets, rider close-ups and preview clips of performance maneuvers from ManeuverFilmTests frames.

usage:
  sheets.py sheet  FILM_DIR OUT.png [trick_index|all] [label]     frame-by-frame sheet of each trick (close-up row + game-scale row)
  sheets.py compare BEFORE_DIR AFTER_DIR OUT.png [trick_index]     before (rows 1-2) vs after (rows 3-4), same ride
  sheets.py video  FILM_DIR OUT.mp4 [label] [--slow 4]            full gameplay frame (3x) + rider close-up, normal speed then slowed
FILM_DIR holds 00000.png... (130x282 RideScene frames) and state.jsonl (rx, ry: rider pixel, rS: px per body height,
clip/ct: maneuver clip and clip time, trName, phase, ev: rules events).
"""
import json, os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFont

FONT = '/usr/share/fonts/truetype/dejavu/DejaVuSansMono.ttf'
BOLD = '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'
f14 = ImageFont.truetype(FONT, 14); f18 = ImageFont.truetype(BOLD, 18); f12 = ImageFont.truetype(FONT, 12)
BG = (14, 20, 32)

def load(d):
    st = [json.loads(l) for l in open(os.path.join(d, 'state.jsonl')) if l.strip()]
    return st

def frame(d, f):
    return Image.open(os.path.join(d, '%05d.png' % f)).convert('RGB')

def phase_name(s):
    t = s.get('ct', -9)
    if s.get('clip') and t > -9:
        for lo, hi, n in [(-9, 0, 'prep'), (0, .2, 'compress'), (.2, .45, 'initiate'), (.45, .75, 'peak'), (.75, 1.0, 'release'), (1.0, 1.5, 'recover'), (1.5, 9, 'return')]:
            if lo <= t < hi: return n
    return s.get('phase', '')

def tricks(st, barrel=False):
    """(start, end) frame spans: from 8 frames before a setup / trick start to 10 frames after its regather
    (barrel=True: the rules' tube, from 20 frames before the pull-in to 20 after the exit)."""
    spans, i = [], 0
    starts, cont, pre, post = (('tube',), ('tube',), 20, 20) if barrel else (('setup', 'swing'), ('setup', 'swing', 'recover'), 8, 10)
    while i < len(st):
        s = st[i]
        if s['phase'] in starts:
            a = i
            while i < len(st) and st[i]['phase'] in cont: i += 1
            spans.append((max(0, a - pre), min(len(st) - 1, i + post)))
        i += 1
    return spans

def closeup(d, f, box=None):
    """The authoring close-up (cu/: the same pose and camera, drawn at S=56), cropped to the rider."""
    c = Image.open(os.path.join(d, 'cu', '%05d.png' % f)).convert('RGB')
    if box is None:
        bg = c.getpixel((0, 0)); px = c.load(); xs = []; ys = []
        for y in range(c.height):
            for x in range(c.width):
                if px[x, y] != bg: xs.append(x); ys.append(y)
        return c, (min(xs), min(ys), max(xs), max(ys))
    return c, box

def crop(img, s, box=None, k=6):
    rx, ry, rS = s['rx'], s['ry'], max(8, s['rS'])
    half = box or max(22, int(rS * 1.5))
    cy = ry - rS * 0.55
    c = img.crop((int(rx - half), int(cy - half), int(rx + half), int(cy + half)))
    return c.resize((c.width * k, c.height * k), Image.NEAREST)

def pick(span, n):
    a, b = span
    if b - a + 1 <= n: return list(range(a, b + 1))
    return [a + round(i * (b - a) / (n - 1)) for i in range(n)]

def sheet_rows(d, st, span, n=12, label=''):
    fr = pick(span, n)
    if os.path.isdir(os.path.join(d, 'cu')): return sheet3(d, st, fr, label)
    half = max(22, int(max(st[f]['rS'] for f in fr) * 1.5))
    cells = [crop(frame(d, f), st[f], half) for f in fr]
    games = [frame(d, f).resize((130 * 2, 282 * 2), Image.NEAREST) for f in fr]
    cw = max(cells[0].width, games[0].width)
    W = cw * len(fr) + 8 * (len(fr) + 1)
    H = 30 + cells[0].height + 22 + games[0].height + 26
    im = Image.new('RGB', (W, H), BG); dr = ImageDraw.Draw(im)
    dr.text((8, 6), label, font=f18, fill=(240, 240, 240))
    for i, f in enumerate(fr):
        x = 8 + i * (cw + 8)
        im.paste(cells[i], (x, 30))
        s = st[f]
        dr.text((x, 30 + cells[0].height + 3), '%s  f%d' % (phase_name(s), f), font=f12, fill=(255, 210, 90))
        im.paste(games[i], (x, 30 + cells[0].height + 22))
    return im

def sheet3(d, st, fr, label, k=3):
    """Three bands per frame: authoring close-up (same pose and camera, larger), the game's own pixels around the
    rider at 4x, and the whole phone frame (130x282) at 1.5x."""
    cus = [closeup(d, f) for f in fr]
    bw = max(b[2] - b[0] for _, b in cus) + 8; bh = max(b[3] - b[1] for _, b in cus) + 8
    cells = []
    for c, b in cus:
        cx = (b[0] + b[2]) // 2; cy = (b[1] + b[3]) // 2
        cells.append(c.crop((cx - bw // 2, cy - bh // 2, cx - bw // 2 + bw, cy - bh // 2 + bh)).resize((bw * k, bh * k), Image.NEAREST))
    games = [crop(frame(d, f), st[f], 24, 4) for f in fr]
    fulls = [frame(d, f).resize((195, 423), Image.NEAREST) for f in fr]
    cw = max(cells[0].width, games[0].width, fulls[0].width)
    W = cw * len(fr) + 8 * (len(fr) + 1)
    H = 34 + 18 + cells[0].height + 6 + games[0].height + 6 + fulls[0].height + 8
    im = Image.new('RGB', (W, H), BG); dr = ImageDraw.Draw(im)
    dr.text((8, 6), label, font=f18, fill=(240, 240, 240))
    for i, f in enumerate(fr):
        x = 8 + i * (cw + 8); y = 34
        s = st[f]
        dr.text((x, y), '%s  f%d  t=%s' % (phase_name(s), f, ('%.2f' % s['ct']) if s['ct'] > -9 else '-'), font=f12, fill=(255, 210, 90))
        y += 18; im.paste(cells[i], (x, y)); y += cells[0].height + 6
        im.paste(games[i], (x, y)); y += games[0].height + 6
        im.paste(fulls[i], (x, y))
    return im

def cmd_sheet(d, out, which='all', label=None, barrel=False):
    st = load(d); sp = tricks(st, barrel)
    if not sp: sys.exit('no tricks in ' + d)
    sel = range(len(sp)) if which == 'all' else [int(which)]
    rows = []
    for i in sel:
        a, b = sp[i]
        mid = st[min(b, a + 14)]
        name = next((s['trName'] for s in st[a:b] if s['trName']), '?')
        rows.append(sheet_rows(d, st, sp[i], label='%s  #%d %s  clip=%s  %s' % (label or os.path.basename(d.rstrip('/')), i, name,
                                                                              next((s['clip'] for s in st[a:b] if s['clip']), 'none'),
                                                                              'FS' if mid.get('fs') else 'BS')))
    W = max(r.width for r in rows); H = sum(r.height for r in rows)
    im = Image.new('RGB', (W, H), BG); y = 0
    for r in rows: im.paste(r, (0, y)); y += r.height
    im.save(out); print(out, im.size)

def cmd_compare(bd, ad, out, which='0', barrel=False, n=12):
    stb, sta = load(bd), load(ad)
    i = int(which)
    sb, sa = tricks(stb, barrel)[i], tricks(sta, barrel)[i]
    rb = sheet_rows(bd, stb, sb, n, label='BEFORE (current build): ' + next((s['trName'] for s in stb[sb[0]:sb[1]] if s['trName']), 'barrel'))
    ra = sheet_rows(ad, sta, sa, n, label='AFTER: ' + next((s['clip'] for s in sta[sa[0]:sa[1]] if s['clip']), 'backside pig dog (barrel_poses.json)'))
    im = Image.new('RGB', (max(rb.width, ra.width), rb.height + ra.height + 6), (60, 70, 90))
    im.paste(rb, (0, 0)); im.paste(ra, (0, rb.height + 6)); im.save(out); print(out, im.size)

def cmd_video(d, out, label=None, slow=4, span=None, barrel=False):
    st = load(d)
    tmp = tempfile.mkdtemp()
    seq = list(range(len(st)))
    spans = tricks(st, barrel)
    if span is not None: seq = list(range(spans[span][0], spans[span][1] + 1))
    frames = [(f, 1) for f in seq]
    # slowed replay of every trick after the normal-speed pass
    for (a, b) in ([spans[span]] if span is not None else spans):
        frames += [(f, slow) for f in range(a, b + 1)]
    n = 0
    for f, rep in frames:
        s = st[f]
        g = frame(d, f).resize((390, 846), Image.NEAREST)
        if os.path.isdir(os.path.join(d, 'cu')):
            cu, b = closeup(d, f)
            mx, my = (b[0] + b[2]) // 2, (b[1] + b[3]) // 2
            c = cu.crop((mx - 60, my - 60, mx + 60, my + 60)).resize((336, 336), Image.NEAREST)
            g2 = crop(frame(d, f), s, 24, k=7)
        else:
            c = crop(frame(d, f), s, 26, k=12); g2 = None
        canvas = Image.new('RGB', (390 + 16 + max(c.width, 340), 846), BG)
        canvas.paste(g, (0, 0)); canvas.paste(c, (406, 120))
        if g2 is not None: canvas.paste(g2.resize((336, 336), Image.NEAREST), (406, 120 + c.height + 44))
        dr = ImageDraw.Draw(canvas)
        dr.text((406, 14), label or os.path.basename(d.rstrip('/')), font=f18, fill=(240, 240, 240))
        dr.text((406, 44), 'NORMAL SPEED' if rep == 1 else 'SLOWED x%d' % slow, font=f14, fill=(255, 210, 90) if rep > 1 else (150, 220, 160))
        dr.text((406, 66), 'move: %s' % (s['trName'] or ('barrel' if s['phase'] == 'tube' else '-')), font=f14, fill=(220, 220, 230))
        dr.text((406, 86), 'phase: %s   clip: %s' % (phase_name(s), s.get('clip') or '-'), font=f14, fill=(220, 220, 230))
        dr.text((406, 120 + c.height + 8), 'close-up: same pose, same camera, drawn larger', font=f12, fill=(150, 160, 180))
        if g2 is not None: dr.text((406, 120 + c.height + 24), 'below: the game\'s own pixels around the rider', font=f12, fill=(150, 160, 180))
        for _ in range(rep):
            canvas.save(os.path.join(tmp, '%06d.png' % n)); n += 1
    subprocess.run(['ffmpeg', '-y', '-loglevel', 'error', '-framerate', '30', '-i', os.path.join(tmp, '%06d.png'),
                    '-vf', 'pad=ceil(iw/2)*2:ceil(ih/2)*2', '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', out], check=True)
    print(out, n, 'frames')

if __name__ == '__main__':
    a = sys.argv[1:]
    barrel = '--barrel' in a
    a = [x for x in a if x != '--barrel']
    if a[0] == 'sheet': cmd_sheet(a[1], a[2], a[3] if len(a) > 3 else 'all', a[4] if len(a) > 4 else None, barrel)
    elif a[0] == 'compare': cmd_compare(a[1], a[2], a[3], a[4] if len(a) > 4 else '0', barrel)
    elif a[0] == 'video':
        slow = 4
        if '--slow' in a: i = a.index('--slow'); slow = int(a[i + 1]); a = a[:i] + a[i + 2:]
        sp = None
        if '--span' in a: i = a.index('--span'); sp = int(a[i + 1]); a = a[:i] + a[i + 2:]
        cmd_video(a[1], a[2], a[3] if len(a) > 3 else None, slow, sp, barrel)
