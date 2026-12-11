#!/usr/bin/env python3
"""Before/after lab films: measure each ride's barrel frames and compose side-by-side clips from 3 s before the
first tube entry. Usage: compare.py BEFORE_DIR AFTER_DIR OUT_DIR "before label" "after label" COMPOSE_PY
Measurements are automated only (no aesthetic judgement): tube frames, covered share, rider px, camera below the
water outside the open hollow, identical-ride check (tick and outcome per frame)."""
import json, os, subprocess, sys
B, A, O, lb, la, comp = sys.argv[1:7]
os.makedirs(O, exist_ok=True)
def rows(d): return [json.loads(l) for l in open(os.path.join(d, 'state.jsonl'))]
out = []
for n in sorted(os.listdir(A)):
    if not os.path.isdir(os.path.join(B, n)): continue
    rb, ra = rows(os.path.join(B, n)), rows(os.path.join(A, n))
    same = [(r['tick'], r['outcome']) for r in rb] == [(r['tick'], r['outcome']) for r in ra]
    line = {'ride': n, 'identicalRide': same}
    for tag, R in (('before', rb), ('after', ra)):
        T = [r for r in R if r['inTube'] == 1]
        px = sorted(r['riderPx'] for r in T) or [0]
        line[tag] = {'tubeFrames': len(T), 'coveredShare': round(sum(r['covered'] for r in T) / max(1, len(T)), 2),
                     'riderPxMinMedMax': [round(px[0]), round(px[len(px) // 2]), round(px[-1])],
                     'camBelowWaterOutsideHollow': sum(1 for r in R if r['camWater'] <= 0 and r['camIn'] == 0),
                     'outcome': R[-1]['outcome']}
    out.append(line); print(json.dumps(line))
    f0 = next((r['f'] for r in ra if r['inTube'] == 1), 0); ss = max(0, (f0 - 90) / 30)
    vb, va = f'/tmp/_b_{n}.mp4', f'/tmp/_a_{n}.mp4'
    subprocess.run(['python3', comp, os.path.join(B, n), vb, f'{lb}: {n}'], check=True, capture_output=True)
    subprocess.run(['python3', comp, os.path.join(A, n), va, f'{la}: {n}'], check=True, capture_output=True)
    subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-ss', str(ss), '-i', vb, '-ss', str(ss), '-i', va, '-filter_complex', 'hstack=inputs=2',
                    '-c:v', 'libx264', '-pix_fmt', 'yuv420p', '-crf', '20', os.path.join(O, f'{n}-before-after.mp4')], check=True)
json.dump(out, open(os.path.join(O, 'measurements.json'), 'w'), indent=1)
