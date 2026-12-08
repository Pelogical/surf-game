#!/usr/bin/env python3
"""Rebuilds the riding-view contact frames that a manual swift-core run prints in its log (SurfRideTests/SnapshotTests).
Usage: tools/ride-snapshots/pull.py <run-id> <out-dir> [scale]   (needs gh)"""
import base64, os, subprocess, sys
run, out = sys.argv[1], sys.argv[2]
scale = int(sys.argv[3]) if len(sys.argv) > 3 else 3
os.makedirs(out, exist_ok=True)
job = subprocess.check_output(['gh', 'api', f'repos/Pelogical/surf-game/actions/runs/{run}/jobs', '--jq', '.jobs[0].id'], text=True).strip()
log = subprocess.check_output(['gh', 'api', f'repos/Pelogical/surf-game/actions/jobs/{job}/logs'], text=True)
name, buf, n = None, [], 0
for line in log.splitlines():
    text = line.split(' ', 1)[1] if line[:4].isdigit() and ' ' in line else line
    if text.startswith('SNAPSHOT-BEGIN '): name, buf = text.split(' ', 1)[1].strip(), []
    elif text.startswith('SNAPSHOT-END') and name:
        path = os.path.join(out, name + '.png')
        open(path, 'wb').write(base64.b64decode(''.join(buf)))
        if scale > 1:
            try:
                from PIL import Image
                im = Image.open(path); im.resize((im.width * scale, im.height * scale), Image.NEAREST).save(path)
            except ImportError: pass
        n += 1; name = None
    elif name: buf.append(text.strip())
print(n, 'frames ->', out)
