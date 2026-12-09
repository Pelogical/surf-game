---
name: surf-physics-tuning
description: Tuning SURF.EXE ride physics. Use when changing FreeSim numbers, data/free.json keys, board class multipliers, gravity, drag, momentum gain and decay, turn power, wave life, fixtures, simVersion, or comparing before/after ride metrics.
---

# Physics tuning

The rules are a fixed 60 Hz, integer-only simulation (`game/SurfCore/Sources/SurfCore/FreeSim.swift`,
`Fixed.swift`), ported line by line from `prototype/sim/free.js`; parameters live in `/data`, never in code.
Owners: core gameplay lead (FreeSim, movement, drive, assist, scoring); pump/momentum keys belong to
"Refine pumping and momentum". See `INTEGRATION.md` hot-file rules before touching `FreeSim.swift` or `data/free.json`.

## Units and conventions

- Lengths in mm, speeds in mm/s (`...Mmps`), accelerations mm/s^2, time in ticks (60 per second).
- `...Q10` = fixed-point multiplier where 1024 = 1.0. Board classes multiply on top of free.json in Q10.
- Size-keyed tables (`...ByWaveMm`) interpolate over wave face height in mm; 1 ft = 304.8 mm.
- No floats, `Math.random` or `Date` in the sim. Seeded PRNG only (`briefs/sim-contract.md`).

## Rules of change

1. New behaviour behind a flag or option first (pattern: `FreeOptions.waveLife`, `.rhythmPump`, `.pocketDrive`), so
   it can be compared and reverted. JS golden fixtures replay with new options off.
2. `data/free.json`: add keys; do not rename or retune another owner's keys in the same PR.
3. A change to free-carve results regenerates `tests/fixtures/free/` (`node tools/make-free-fixtures.mjs`) and
   updates SurfCore in the same commit; bump `simVersion` in `data/sim.json` when results change.
4. Where old fixtures enforce behaviour that One More Wave deliberately changes, set new native baselines and say so.

## Tuning method

- **State the feel target in words first** ("momentum should take about a wave's worth of good surfing to fill and
  survive an ordinary trim"), then turn it into measurable targets (ticks to fill, half-life while trimming, loss on
  a bogged rail).
- **Separate gain and decay**, with diminishing returns near the top and state-dependent loss (trimming ~ none,
  bad landing or bogged rail = meaningful). Add hysteresis to anything that toggles.
- **Smooth the cause, not only the display.** Do not hide a twitchy variable behind a smoothed HUD bar.
- **Change one family of numbers at a time** and record before/after tables in the PR.
- **Tune on development seeds, report on held-out seeds.**
- **Fast loop without a Mac:** a scratch copy of `prototype/sim` with the same hooks for quick sweeps (never committed
  as gameplay), then confirm in Swift tests that print tables (WL|, WLREC|, DRV|, DRVSIZE| lines in the swift-core log).

## Common mistakes

- Tuning bot scores or giving bots hidden advantages to pass a gate (forbidden; report failing gates as failing).
- Integrating on frame delta in the app layer (sim is fixed-step; drawing interpolates).
- Retuning a size table in one place when sizes moved: check every `...ByWaveMm` table (see surf-wave-generation).
- Fixing a feel complaint with a constant world-space speed or a hard clamp that reads as a leash.
- Forgetting board classes: every change is checked on all five (shortboard, fish, midlength, longboard, gun).

## Testing

- `swift test --package-path game/SurfCore` (no Swift in cloud containers: dispatch
  `gh api -X POST repos/Pelogical/surf-game/actions/workflows/swift-core.yml/dispatches -f ref=BRANCH`, ~2 min).
- `npm test`, `npm run validate-data` when `/data`, `/prototype/sim`, `/tools` or `/tests` change.
- Scenario harness and RideBots tables per board x size; capture tapes for motion.
- Report automated, mocked UI, browser and device results as separate categories.

## Field notes

- 2026-12-09: Jack's no-timer rule: idle riding must end through physics (peel, pocket, whitewater, sections, power),
  never an inactivity timer.
- 2026-12-09: Pumping must not be cancelled by the pocket target (pump thread asked the core lead to read `st.mom`).
