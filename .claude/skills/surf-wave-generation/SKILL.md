---
name: surf-wave-generation
description: Procedural wave generation and wave design for SURF.EXE. Use when changing wave size, shape, peel, sections, conditions, set waves, curated waves, barrel geometry, wave readability or the seeded wave validation harness.
---

# Procedural waves (the wave is the level)

Owner: wave lead thread "Design procedural Newport waves" (`Wave*`, `data/waves/**`, `data/section_types.json`,
`data/breaks.json`, World wave shape). Wave-life physics stays with the core gameplay lead. Newport is the only
playable break.

## Where the code and data are

| Layer | Path |
| --- | --- |
| Look of the wave (approved v5/wave4, CPU pixel buffer 130 x 282) | `game/SurfCore/Sources/SurfRide/World.swift` (axes: X down the line, Y up, Z shoreward; 1 world unit = 2 ft) |
| Seeded generator (Swift port of `tools/wavegen`) | `SurfCore/WaveGen.swift`, fixtures `tests/fixtures/wavegen` |
| Composer, curated waves, director (PR 35, behind `wave_design.json` `enabled`) | `SurfCore/WaveDesign.swift`, `data/wave_design.json`, `SurfRide/WaveShape.swift`, `World.shape`, `briefs/wave-design.md` |
| JS reference + validation | `tools/wavedesign/validate.mjs [--held-out]`, `make-swift-fixtures.mjs` -> `tests/fixtures/wavedesign/cases.json` |
| Section rules types | `data/section_types.json` (performance->bowl, aerial->ramp, fast->open_wall, shoulder->crumble, close_soft->closeout) |

## Decided targets

- Face heights (perceived against the surfer): small 4-6 ft, standard 6-8, good sets 8-10, exceptional 10-12.
- A wave is a readable sequence of sections: open wall, performance, aerial, hollow, crumbling, fast, slow shoulder,
  closing. Sections emerge from geometry, not scripted obstacles.
- Ride length research range: standard about 20-40 s, with shorter and much longer rides.
- Rare memorable sets (long walls, immediate barrel, multiple barrels, great air sections, dramatic takeoffs) tie into
  streaks as a reward, and new players see an impressive wave early.
- Conditions vary gameplay, not just colour: power, section mix, ride length, light/palette (day, gold), water colour,
  barrel likelihood, ambience.

## Production methods

- **Controlled procedural variety.** Compose from weighted section grammars with physical constraints (height, period,
  power, steepness, peel speed, face width, section length, lip thickness, hollowness, shoulder, termination). Reject
  impossible transitions rather than relying on luck.
- **Design size and assistance together.** Peel speed, camera framing, face room, bottom-turn space, air height,
  barrel clearance and pocket drive all change with size; check every size-keyed table (free.json
  `waveLife.sagAngByWaveMm`, `rhythm.powerByWaveMm`, board_classes `fitByWaveMm`, `tube.sizeQ10ByWaveMm`,
  trick_scoring `sizeRefMm`) when sizes move.
- **Readability through water, not UI.** Steepening face, feathering crest, thickening lip, darker hollow, foam
  ahead for a closeout; give the player enough lead time to set up. Optional beginner cues stay subtle.
- **One continuous body of water.** No seams or hard colour boundaries between face, trough and flats; texture flow
  runs up the face while the wave peels; pixel density stays consistent.
- **Curated waves by id, not seed.** `WaveDesign.curated(D, id)`; onboarding uses `first_wave`,
  `second_wave_turns`, `third_wave_pump` (and `first_barrel` once barrels are accessible).
- **Deterministic everywhere.** Weighted picks must walk JSON keys **sorted** (Swift dictionaries are unordered);
  JS and Swift must produce identical fixtures. Tune on development seeds, report on held-out seeds.

## Common mistakes

- Stretching the wave vertically instead of reworking geometry, peel and physics together.
- Beautiful waves that are mechanically unrideable (barrel room under 0.58 body heights for the stance, pocket racing
  away faster than the drive can follow, no room for a bottom turn).
- Pulling the rider through a key section too fast to react.
- Editing `wave_design.json` without regenerating `tests/fixtures/wavedesign/cases.json`.
- Unfair closeouts with no visual warning.

## Quality bar

- Seeded batch over sizes x conditions: no impossible transitions, no section repeated more than the grammar allows,
  barrels only where geometry permits, every wave has at least one maneuver opportunity and a natural end.
- Bots finish standard waves across all five board classes; a hands-off rider survives a forgiving wave but scores little.
- Captured clips of representative and curated waves at normal speed.

## Testing

- `node tools/wavedesign/validate.mjs` and `--held-out`; Swift `WaveDesign` tests via `swift-core.yml` dispatch.
- Frames: `tools/ride-snapshots/pull.py RUN DIR` (wd_* frames).
- Bots: `SurfCoreTests/RideBots.swift` tables (DRV| / DRVSIZE| lines in the swift-core log).
- Motion: `ios-capture` tapes on compare_standard / showcase waves, before and after.

## Field notes

- 2026-12-09: Harness found every bot falls in the tube at 6-12 ft on current rules: tube pull-in draws a mid-face
  trim line into the barrel because the sweet spot rises with size. Owned by the core lead (barrel accessibility).
- 2026-12-09: Procedural waves live in data/wave_design.json + SurfCore WaveDesign.swift, mirrored by the JS reference
  tools/wavedesign/ (weighted picks walk JSON keys SORTED; regenerate tests/fixtures/wavedesign/cases.json after any
  data change). With forward drive (PR 36) the harness uses the shared RideBots; a barrel right at the takeoff made
  carvers fall at 6 ft, so ordinary waves may not open with a hollow section (tier `firstAllowed`).
- 2026-12-12 (barrel anticipation): barrel sections now develop before they throw. `World.formingAt` (from
  `RideAdapter.formingAt(sim.barrelZones)`) marks each barrel section; within `formingLeadWU` (peel x 4 s) of the break
  point the face steepens, stands taller, leans, thickens and the trough deepens (`World.formingLook`), and fades
  within half a phase behind the break (else the natural break lip throws a hollow lip the rules never cover).
