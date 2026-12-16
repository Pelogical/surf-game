# Playtest report — 2026-12-14

Categories are separate. A pass in one is not a pass in another.

## Automated tests

### Node (this machine)

- `npm test`: 141 tests, 0 failures. Includes `the shipped scope is free surf at Lower Trestles with every paused system off`.
- `npm run validate-data`: `data ok`.

### Linux Swift (this machine, Swift 6.0.3)

```sh
export PATH="/tmp/swift/swift-6.0.3-RELEASE-ubuntu24.04/usr/bin:$PATH"
swift test --package-path game/SurfCore
swift test --package-path game/SurfMeta
swift test --package-path game/SurfFrontEnd
```

- SurfMeta: 105 tests, 0 failures (28 s). Includes `BetaAccessTests`.
- SurfFrontEnd: 44 tests, 0 failures. Includes `ScopeTests`.
- SurfCore: **169 tests, 11 skipped, 0 failures** (1015 s). Includes `FixtureTests` (checksums match; `rulesVersion` unchanged), `BoardMechanicsTests` (7 run, 1 skipped because `MECH_SHEET` was unset), `BarrelFlowTests`, `FreeMovementTests`. Exit code 0.

### Not run here

- Xcode, simulator UI tests, ios-capture, gpu-bench.
- Gameplay lab full matrix (`LAB=1`). PR #66 was not rebased onto this branch.
- Held-out seeds 70001–70003. Nothing was tuned on them.

## Simulator / rendered gameplay

No new simulator capture. `qa/screens/pr-74`, `pr-76`, and `pr-77` on the remote contain the generic wave-review PNGs the ios-native workflow writes, not maneuver contact sheets. Claude's `/mnt/project-files/` films (`maneuver-anim/approval-1/`, `board-mechanics/`, `game-feel/barrel-cam/`) are not in the git tree and were not found as CI artifacts on those `qa/screens` branches.

Linux `ManeuverFilmTests` output, if this cycle produced it, is listed in `PRODUCTION_STATUS.md` and under `docs/production/approval/`. Those frames are a software render of `RideScene` at 130×282, 30 fps, same waves and thumb scripts with clips on and off. They are not an iPhone recording and not Jack's approval.

## Physical device

None. This environment has no iPhone. TestFlight build **0.1.0 (8)** (`afe238d`, workflow run 48934159901) is the latest upload found. This cycle did not install it and did not upload a replacement. Whether Jack has opened build 8 is not in the repo.

## Human / creative approval

None this cycle. Board mechanics default on is an integration choice, not an approval. The four maneuver clips are withheld.

## What would change a tuning number

Nothing was changed except the note string on `gameRulesVersion` and the integration of the existing `game-2.2.0` entry-window fields (`entryReachMm` 1800, `entryLineHQ10` 250) from `barrel/anticipation`. No bot score was edited.

## Automated control lab — 2026-12-14 (not human or device testing)

The #66 phone-thumb profiles were run through `ThumbGesture` and the current `FreeSim` on `WaveDesignConfig.trestles`. The comparison used shortboards, both stances and both Trestles directions, profiles first-time, casual, intermediate (experienced), ripper (aggressive), and barrel-specialist. Tuning seeds 11–13 and untouched held-out seeds 70001–70003 are reported separately. Each cell contains 60 rides (12 per profile); stance pairs have identical input and wave. Raw per-ride records: `control-lab-results.jsonl`. Run with `LAB_CONTROLS=1 swift test --package-path game/SurfCore --filter ControlDecisionLab`.

| Set | Configuration | Pumps | Power carve hits | Air starts / lands | Tube entries / exits / tube falls | Exit depth mean Q10 (samples) |
| --- | --- | ---: | ---: | ---: | ---: | ---: |
| Tuning | app defaults | 24 | 0 | 58 / 54 | 18 / 16 / 2 | 250 (16) |
| Tuning | sustained off | 24 | 0 | 58 / 54 | 18 / 16 / 2 | 250 (16) |
| Tuning | air rotation on | 24 | 0 | 58 / 54 | 18 / 16 / 2 | 250 (16) |
| Tuning | barrel drag on | 24 | 0 | 64 / 58 | 16 / 14 / 2 | 253 (14) |
| Held-out | app defaults | 22 | 0 | 54 / 54 | 26 / 12 / 14 | 247 (12) |
| Held-out | sustained off | 22 | 0 | 54 / 54 | 26 / 12 / 14 | 247 (12) |
| Held-out | air rotation on | 22 | 0 | 54 / 54 | 26 / 12 / 14 | 247 (12) |
| Held-out | barrel drag on | 22 | 0 | 54 / 54 | 26 / 12 / 14 | 247 (12) |

The first-time and casual profiles had no air starts in either set, so accidental rotation and their landing success are **not measured**. Across all profiles the held-out inputs had two airborne ticks beyond the spin dead band (tuning: zero); these are exposure counts, not a judgment of intent. The matrix produced no power carves, so equal pump totals do not establish that held turns avoid pump interference or accidental carves. The existing focused maneuver test covers one held input, not player rates. The held-out tube exits span depth Q10 152–389 in both barrel configurations; the aggregate is over exits and does not establish a benefit. In held-out runs, first-time and casual each entered four tubes and fell in all four in both configurations. These are paired stance duplicates, not independent players.

Regular/goofy checksum pairs matched 30/30 for each flag and each seed set. The inherited lab's same-wave mirrored thumb test also passed. Trestles left and right intentionally generate different waves, so comparing their outcomes is not a strict mirror-equivalence test. This matrix does not establish equivalence of those distinct wave populations.

**Verdict from the original matrix:** keep air rotation and barrel drag off: neither showed a clear held-out win. Sustained turn remained at its existing on default, but that batch left its decision gate **unresolved** because it did not trigger it; see the targeted follow-up below. Do not treat this report as confirmation of feel, casual safety, or a completed control gate. More representative ordinary gestures with measurable exposure are needed before deciding that flag.

## Automated lab follow-up: targeted gesture exposure (2026-12-15)

These are controlled automated scenarios, not human or device testing or estimates of real-world accident rates. They use real `ThumbGesture` pointer events on actual generated Lower Trestles waves, with the app switches and identical paired gestures. The held-turn scenario seeks the lower face, performs a 270-point horizontal swipe over six ticks, then holds; the same deliberate gesture is used for all three profile labels. The pump scenario keeps the thumb down and alternates 65-point drags at first-time/casual/experienced cadences (36/28/20 ticks per half-cycle), without an intended flick. The air scenario seeks a climbing line, makes a 180-point up-swipe over four ticks, then drifts 65 points for first-time or 48 for casual after the post-flick follow period. A 55-second cap limits each ride. These are chosen exposures, not a calibrated model of how often players make those gestures.

Seeds are 11–13 for tuning and 70001–70003 for held-out. Each table cell below is **per stance**: regular and goofy produced identical values on each same-wave case, so each fraction has three waves per stance, not six independent waves. Left and right use the game's distinct wave generators. `control-exposure-results.jsonl` contains every result and `LAB_EXPOSURE=1 swift test --package-path game/SurfCore --filter ControlExposureTests` reproduces the batch.

Power-carve rate is successful power-carve hits / deliberate held-turn attempts. Accidental-carve rate is rides with a power carve / pumping rides, where no flick or carve was intended. Pump counts are the paired sums with sustained turn off/on; the rides are matched, including length.

| Seeds | Profile | Wave | Held carve off / on | Pump count off / on | Accidental carve off / on |
| --- | --- | --- | --- | --- | --- |
| tuning | first-time | left | 0/3 / 3/3 | 124 / 124 | 0/3 / 0/3 |
| tuning | first-time | right | 0/3 / 3/3 | 187 / 187 | 0/3 / 0/3 |
| tuning | casual | left | 0/3 / 3/3 | 161 / 161 | 0/3 / 0/3 |
| tuning | casual | right | 0/3 / 3/3 | 256 / 256 | 0/3 / 0/3 |
| tuning | experienced | left | 0/3 / 3/3 | 228 / 228 | 0/3 / 0/3 |
| tuning | experienced | right | 0/3 / 3/3 | 360 / 360 | 0/3 / 0/3 |
| held-out | first-time | left | 0/3 / 3/3 | 124 / 124 | 0/3 / 0/3 |
| held-out | first-time | right | 0/3 / 3/3 | 169 / 169 | 0/3 / 0/3 |
| held-out | casual | left | 0/3 / 3/3 | 165 / 165 | 0/3 / 0/3 |
| held-out | casual | right | 0/3 / 3/3 | 230 / 230 | 0/3 / 0/3 |
| held-out | experienced | left | 0/3 / 3/3 | 170 / 170 | 0/3 / 0/3 |
| held-out | experienced | right | 0/3 / 3/3 | 326 / 326 | 0/3 / 0/3 |

An accidental rotation here means an air with **nonzero rotation added by the flag** while the scripted lateral movement is labelled incidental. Landing rate is clean `air_landed` events / air starts. The off column still crosses the steering dead band but applies no extra spin. It does not say whether a real player intended the drift.

| Seeds | Profile | Wave | Rotation off / on | Landings off / on | Added rotation units on |
| --- | --- | --- | --- | --- | --- |
| tuning | first-time | left | 0/3 / 3/3 | 3/3 / 3/3 | 510 |
| tuning | first-time | right | 0/3 / 3/3 | 3/3 / 3/3 | 430 |
| tuning | casual | left | 0/3 / 3/3 | 3/3 / 3/3 | 279 |
| tuning | casual | right | 0/3 / 3/3 | 3/3 / 3/3 | 239 |
| held-out | first-time | left | 0/3 / 3/3 | 3/3 / 3/3 | 566 |
| held-out | first-time | right | 0/3 / 3/3 | 3/3 / 3/3 | 302 |
| held-out | casual | left | 0/3 / 3/3 | 3/3 / 3/3 | 307 |
| held-out | casual | right | 0/3 / 3/3 | 3/3 / 3/3 | 175 |

The units are the signed sum of the simulation's added per-tick spin values, not degrees. All 48 air pairs had different accumulated airborne rotation with the switch on; their final checksums matched because landing resets `rot`. The deliberate held-turn checksums differed in all 72 pairs. Every one of the 72 continuous-pump pairs had equal pump counts and no power carve. Those same 72 pairs had identical final checksums. All 192 same-wave regular/goofy pairs matched for the recorded measures. This checks the simulation and transformed thumb input; it does not establish that independently generated left and right wave populations are mirror images.

**Automated-lab verdict:** retain sustained turn on provisionally: it converts these held gestures to power carves without changing the tested pump counts or causing a carve in the tested slow pumps. This controlled result does not establish real-player accidental-carve frequency. Keep air rotation off: all tested incidental drifts applied added rotation when enabled, with no landing improvement in these cases. Barrel drag remains off for the reasons in the earlier matrix. No defaults, fixtures, or game-rules version changed.
