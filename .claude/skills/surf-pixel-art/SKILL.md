---
name: surf-pixel-art
description: Pixel-art technical direction for SURF.EXE. Use when producing or reviewing sprites, UI art, boards, avatar items, wave and water pixels, palettes, outlines, dithering, upscaling, sprite budgets or the Python/Node art generators.
---

# Pixel-art technical direction

Owner of production art: WS05 paths (`art/production/**`, `art/sprites/**`, `art/cosmetics/**`, `tools/art/**`).
Rules are enforced in code: `art/production/STYLE.md` (pass 2) and `tools/art/production/lib.py`; decisions log
`art/production/DECISIONS.md`; licences `art/production/LICENSES.md`.

## Look rules (approved direction, 2026-12-08)

- **One shared, slightly muted palette**; shadow tones lean to warm ink `#2B2129`; whites are warm paper. UI, icons,
  packs and effects snap to it. The ride's ocean palettes are `day` and `gold` (`PaletteColors` in `World.swift`).
- **Selective outline**: ink on the shadow side, the shape's darkest own tone on the lit side.
- **Flat base + one shadow band**; highlights only where needed (3-pixel cluster, never a streak); no dithered
  object shading. Title scene: solid bands with short 4x4 Bayer seams, no full-field dither.
- **Avatar** (menus): 64 x 112 canvas, head x1.13, shorter broader torso, simple face (1x2 eyes, 2px brows, one nose
  pixel, 2px mouth). Gameplay rider: code rig, 3-tone.
- **Consistent pixel density.** Native art grid for the ride is 130 x 282; never mix resolutions or rotate/scale
  pixel art at fractional factors; upscale with nearest neighbour at integer factors.

## Production methods

- Generate with the existing deterministic tools (`python3 tools/art/production/build_all.py` needs numpy, Pillow,
  SciPy, ffmpeg; Node tools under `tools/art/sprites`). Output and manifests under `art/production/`
  (index `production_manifest.json`; code refers to asset ids, not paths).
- Rebuild only what changed: `audio/` output is not byte-deterministic (revert `.caf` files you did not mean to
  change); `art/production/hero/hero.json` drifts (`itemsSource`) and should be reverted if untouched.
- Review sheets at 1x **and** at phone scale, on the actual wave background and in motion; check palette conformance
  (every pixel on-palette) with a script, not by eye.
- Animation cycles: check frames side by side on the foot anchor; no detail may flip sides between frames.
- Free/original assets only. Record every source and licence in `LICENSES.md`. No paid packs, no AI images of
  trademarked or real-person likeness.

## Common mistakes

- Generic asset-pack look: uniform 1px navy outline, pillow shading, saturated cold colours (pass-1 failures).
- Bilinear scaling, sub-pixel placement, mixed pixel sizes on screen.
- Dithering at 1x that turns into noise on a phone.
- Breaking the sprite budget (ride cosmetics budget raised 2 -> 3 MB; check `perf-report.sh` app size).
- Changing approved branding or studio intro (out of scope).

## Testing

- `node tools/art/sprites/validate.mjs`, `tools/art/sprites/tests`, pattern fixtures (`pattern_fixtures.mjs`).
- Palette and size checks in the generator; app size in the ios-native run summary (`perf-report.sh`).
- Jack approves look changes; show before/after sheets (`/mnt/project-files/production-assets/` has precedents).

## References

- `/mnt/project-files/knowledge/claude/SURF.EXE pixel art crash course.md`,
  `... art direction and generation plan.md`, `... sprite pipeline brief.md`.

## Field notes

- 2026-12-08: Jack on the first draft: "close but stylistically off" (too generic, clean, uniform). Pass 2 rules above
  answer that; keep fidelity to his standing-character reference and the title scene.
