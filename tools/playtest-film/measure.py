#!/usr/bin/env python3
"""Measures PlaytestFilmTests clips: usage measure.py FRAMES_DIR...
Per clip: distance ahead of the white water (mean, 10th-90th percentile), board speed, the share of frames with the
breaking section in frame (white-water pixels in the rendered frame below the horizon, behind the board), and the energy reserve at the
end. Pocket distance and speed come from the rules' state; visibility is read from the rendered pixels."""
import json, os, sys
from PIL import Image

def lip_in_frame(path):
    im = Image.open(path).convert('RGB'); w, h = im.size
    px = im.load(); n = 0
    for y in range(int(h * 0.33), h):
        for x in range(int(w * 0.55)):
            r, g, b = px[x, y]
            if r > 225 and g > 235 and b > 235: n += 1
    return n >= 60

print('clip|frames|ahead mean m|p10|p90|speed m/s|breaking section in frame %|energy end %')
for d in sys.argv[1:]:
    st = [json.loads(l) for l in open(os.path.join(d, 'state.jsonl')) if l.strip()]
    st = [s for s in st if s['outcome'] == 'riding']
    if not st: continue
    gaps = sorted(s['gap'] for s in st)
    vis = sum(lip_in_frame(os.path.join(d, '%05d.png' % s['f'])) for s in st)
    print('%s|%d|%.1f|%.1f|%.1f|%.1f|%d|%d' % (os.path.basename(d.rstrip('/')), len(st), sum(gaps) / len(gaps) / 1000, gaps[len(gaps) // 10] / 1000,
          gaps[len(gaps) * 9 // 10] / 1000, sum(s['v'] for s in st) / len(st) / 1000, vis * 100 // len(st), round(st[-1].get('mom', 0) * 100 / 1024)))
