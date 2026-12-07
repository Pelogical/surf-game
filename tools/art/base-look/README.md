# Base look preview (owner review, 2026-12-07)

Self-contained page (`index.html`) showing the candidate final rider model (`tools/art/sprites/rig2.mjs`, a copy of
the approved `rig.mjs` with 4-tone ramps, back/chest anatomy shading, broader shoulders, a pattern layer for
cosmetics, a wetsuit hood and the four board classes) next to the approved model, playing the existing moves live
on the Sprint B wave, plus one cosmetic template per rarity.

Status: **awaiting the owner's approval.** Nothing in the game reads rig2 yet; `rig.mjs` and the approved sheets
are unchanged.

Rebuild: `node exp.mjs` (writes moves.json from poses.mjs; paths inside point at /tmp/bl in the first build, adjust),
wrap rig.mjs and rig2.mjs as `window.RIG1` / `window.RIG2` scripts, then `python3 build.py`.
`bg.png` is `art/wave/review/02-trim-mid-face.png` with the old rider painted out.
Trick library and cosmetics plan: https://claude.ai/artifact/7iVixoqrZ4Ps48CrmwEJD5
