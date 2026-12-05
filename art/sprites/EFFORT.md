# Sprite tool effort log

Status: **M2 done, waiting on the owner's look review.** The brief fills this in at M3; the table below holds only
what was measured so far.

Minutes per drawing were not timed separately. All 8 drawings (4 columns x 2 sides) came out of one build pass. The
whole M1 + M2 session, including the tool, the checks, the viewer and the screenshots, took roughly one working
session. "Adjusted" counts how many times a pose's numbers were changed after the first render.

| Drawing | Side | Source | Adjusted |
| --- | --- | --- | --- |
| trim | FS | `POSES.trimFS` | 0 |
| trim | BS | `POSES.trimBS` | 0 |
| C | FS | `SNAP[5]` Recovery | 0 |
| C | BS | authored (provisional) | 0 |
| snap_whip | FS | `SNAP[2]` Lip contact | 0 |
| snap_whip | BS | authored (provisional) | 0 |
| snap_pause | FS | `SNAP[3]` Extension + tail release | 0 |
| snap_pause | BS | `POSES.topBS` | 0 |

Cost per extra drawing once the tool exists: one pose object in `tools/art/sprites/poses.mjs`. A full rebuild of
12 variants takes about 1 s.

Could the remaining moves be made the same way at this cost? To be answered at M3, after `bottom_turn` and `air`.
