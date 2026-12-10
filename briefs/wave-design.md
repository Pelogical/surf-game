# Wave design and procedural Newport waves (Operation One More Wave, workstream 02)

Owner: wave lead (thread "Design procedural Newport waves"). Started 2026-12-09. All numbers provisional.

## What changed

The wave is the level. A ride's WaveRecord is now **composed** (SurfCore `WaveDesign`, data `data/wave_design.json`)
from readable sections, instead of WaveGen's random list of five types.

| Layer | What it decides | Where |
| --- | --- | --- |
| Section types (9) | how long, how fast it peels, pace shape, barrel, look | `sections` |
| Personalities (12) | the order of sections: a wave's character | `personalities` |
| Newport conditions (9) | size, peel, barrel odds and room, ride length, personality mix, palette/texture/wind/ambience ids | `conditions` |
| Tiers (3) | ordinary / set / exceptional: ride window, size bump, personality pool, max barrels | `tiers` |
| Director | per-session tier and condition, streak reward, no long waits for a great wave | `director`, `WaveDirector` |
| Curated waves (8) | pinned seeds for onboarding, comparisons and capture, with asserted expectations | `curated` |
| Readable look | each section's look shapes the drawn wave along X | `SurfRide/WaveShape.swift`, `World.shape` |

FreeSim is untouched. Every design section rides as an existing rules type (`sim`): performance -> `bowl`, aerial ->
`ramp`, fast -> `open_wall`, shoulder -> `crumble`, close_soft -> `closeout`. Only start, length, peel, pace, barrel and
final reach the rules. `WaveSection.design`, `liftQ10`, `powerQ10` and `Wave.design` are optional (nil on old records,
encoding unchanged, replays and goldens untouched). `liftQ10`/`powerQ10` are hints for the core lead to wire into air
launch and turn power (agreed 2026-12-09).

## Section types

| Type | Seconds | Peel x base | Pace | Look (height, steep, reach, thick, crumble) | For |
| --- | --- | --- | --- | --- | --- |
| open_wall | 3.8-5.6 | 0.96-1.04 | steady | 1.00 1.00 1.00 1.00 0 | trim, pump, build momentum |
| performance | 3.4-4.6 | 1.00-1.08 | bowl | 1.12 1.26 1.12 1.08 0 | carves, snaps, top turns |
| aerial | 3.2-4.4 | 1.06-1.16 | ramp | 1.07 1.36 0.84 0.72 0 | a thin lip standing up ahead: launch |
| hollow | 4.0-5.6 | 1.08-1.20 | pulsing barrel | 1.06 1.30 1.25 1.25 0 | legitimate barrel (barrel 1.4-2.1 x face) |
| crumble | 3.4-4.6 | 0.80-0.90 | soft | 0.88 0.80 0.52 1.35 0.9 | rebounds, floaters |
| fast | 3.6-5.0 | 1.20-1.35 | steady | 0.96 1.32 1.00 0.92 0 | race the section |
| shoulder | 3.4-4.8 | 0.72-0.84 | soft | 0.83 0.70 0.72 0.90 0.25 | regather, cutback, style |
| closeout | 3.0-3.8 | 1.6-1.7 | steady | 1.00 1.20 1.10 1.15 0 | last hit or believable wipeout |
| close_soft | 3.2-4.4 | 0.64-0.74 | fade | 0.70 0.70 0.60 1.10 0.8 | runs out into the channel: clean kick-out |

Base peel by face height: 5.8 m/s at 4 ft rising to 8.0 m/s at 12 ft (`peelByWaveMm`). Each section's pace starts at
the previous section's peel and reaches its own by 16% of its length, so the white water never jumps speed at a seam.
Section lengths are designed in **seconds of peel**, so pacing is set by the data, not by distance.

Constraints (applied in a fixed order, the same in JS and Swift): no barrel below `hollowMinMm` (condition, default
1500 mm face) or past the tier's cap; first section must have a face (open wall, performance, fast or hollow); a
crumbling section or slow shoulder never pitches straight into a barrel or a fast wall; no identical feature twice in a
row; never three flat walls in a row; the closing is always last.

## Personalities

mixed (free chain), runner, carver, air_show, barrel_first, fast_hollow, building_set, double_barrel, short_closer
(catch records that shut down), and the onboarding lessons lesson_first, lesson_turns, lesson_pump.

## Conditions

clean_overhead, glassy_morning, sunset_glass (gold palette), hollow_offshore, powerful_sets, long_walls, fast_runners,
dream_barrels (Free Surf rotation weights 6/4/3/3/2/3/2/1), contest (Career only). They change size (0.92-1.10x),
peel (0.96-1.14x), barrel odds (0.7-2.6x) and room (0.95-1.3x), ride length (0.95-1.25x), personality mix and soft-close
odds. palette/texture/wind/ambience ids are for the game-feel thread; World has only `day` and `gold` palettes today.

## Tiers and the director (streaks)

| Tier | Ride window | Size | Pool |
| --- | --- | --- | --- |
| ordinary | 16-30 s | 1.00x | mixed, runner, carver, air_show, fast_hollow |
| set | 22-38 s | 1.00x (the catch record's set size) | + barrel_first, building_set |
| exceptional | 32-52 s | 1.08x | runner, air_show, barrel_first, building_set, double_barrel; mostly soft closes |

A set wave becomes exceptional 22% of the time, 55% when it is the streak's set-wave reward. The first exceptional
wave comes by wave 4 and never more than 12 waves apart. Newport's condition changes every 8-12 waves, never to the same
condition twice.

## Validation (static, `node tools/wavedesign/validate.mjs`)

Held-out seeds (1000001-1000300) x 9 conditions x 3 tiers, faces 4.3-11.2 ft, 8,100 waves:

- Ride length p10/p50/p90: ordinary about 21/28/31 s, set 25/34/38 s, exceptional 33/40/44 s (long walls to 51 s).
- 2.6-4.0 feature sections per wave; barrels on 9-34% of ordinary waves by condition (ordinary tier scales chain barrel odds to 0.6x), 28-61% of sets, 39-67% of
  exceptional waves.
- Structural issues: 5 fast sections peeling past 12 m/s on the biggest fast days, 1 cramped performance section; no
  forbidden transitions, no early closeouts, no missing closings, no repeated features, no barrels on small waves.
- 1,444 distinct section sequences in 8,100 waves; the most common is 2.8% of waves (the fast_hollow signature).

Dynamic (Swift, `WaveDesignTests.testHarnessRidesComposedWaves`, HARNESS| lines in the swift-core log): 8 waves per size
x 5 boards x 4 bots on the integration/rc rules (2026-12-09, before wave life and pocket drive). Every ride ends. Bots
are caught by the white water on 4 of 800 rides. **Finding for the core lead:** on every wave with a hollow section at
6-12 ft every bot, even hands-off and the beginner, falls in the tube (identical across boards); the ripper loses
5-6 of 8 rides to lip falls on 4 ft waves on midlength, longboard and gun. Barrel accessibility is the core lead's.

## Curated waves (pinned, asserted)

| id | Use | Wave |
| --- | --- | --- |
| first_wave | onboarding ride 1 | 6.6 ft glassy, 24.6 s: open wall, open wall, performance, shoulder, soft close |
| second_wave_turns | onboarding ride 2 | 6.6 ft, 26.3 s: two performance sections (first at about 5 s) |
| third_wave_pump | onboarding ride 3 | 6.6 ft long walls, 34.1 s: long open wall start for pumping |
| first_barrel | onboarding express stage | 7.9 ft hollow offshore, 29.5 s: one barrel after a fast lead-in |
| showcase_runner | marketing / comparison | 10.2 ft sunset, 47.8 s runner |
| showcase_barrels | marketing / comparison | 12.1 ft double barrel |
| showcase_airs | marketing / comparison | 7.9 ft air show, two aerial sections |
| compare_standard | before/after tapes | 6.9 ft ordinary Newport wave, 25.1 s |

`WaveDesign.curated(cfg, id)` returns the Wave. Onboarding references these ids, never raw seeds.

## Integration plan (WS06 order: bigger waves are step 5)

1. PR "Wave design composer" (this): composer, data (flag `enabled: false`), validation, curated waves, World.shape.
   No ride behaviour change: nothing calls the composer in the game yet and World.shape is nil on WaveGen waves.
2. After the takeoff PR (33) and forward drive land: `CatchLineup.rideWave` composes with the director's plan when
   `enabled`, RideView sets `world.shape`, before/after capture tapes on `compare_standard` and the showcase waves.

## Decisions made independently (reversible, all in data)

- Section length is designed in seconds, not metres.
- New design types ride as existing rules types; `section_types.json` and the content hash are unchanged.
- Base peel rises with wave size (5.8 -> 8.0 m/s).
- Exceptional waves come by wave 4 for a new player and at least every 12 waves.
- Barrel sections ease the drawn look back to neutral inside the rules' barrel span, so tube room is the rules' own.
- Ordinary waves never open with a barrel at the takeoff (tier `firstAllowed`); set and exceptional waves may, from 8 ft
  (barrel_first minHeightMm 2400). Harness
  with forward drive (PR 36) found carvers and rippers carving straight into a takeoff barrel at 6 ft.
- 2026-12-09 pacing retune (numbers from the "Retune wave pacing" thread, measured on Linux swift-core run 48430168369):
  base peel by size 4.6/5.4/6.4/7.4/8.6 m/s at 4/6/8/10/12 ft (was 5.8-8.0, so small waves are slower and big waves faster);
  sections differ more in peel (open wall 0.94-1.00, crumble 0.78-0.88, shoulder 0.68-0.80, soft close 0.60-0.70,
  hollow 1.12-1.22, fast 1.25-1.40); ordinary waves open on an open wall or a performance section (no fast opener);
  leadInMs 2800 (3000 was asked; fitting long runner waves into the 30 s ordinary window squeezes the section before an
  aerial below 3 s). The validator's peel floor drops to 2.6 m/s (slow fading shoulders at 4 ft are intended). Held-out:
  peel_fast 245 (fast sections above 12 m/s on 11-12 ft fast_runners days), no_leadin_aerial 5; curated waves all pass.

## 2026-12-10: larger waves (standing rule) and Newport Tour hooks
- Catch sizes: Newport swell 7.4 ft, beach sizePermille [820, 1100], setSizePermille 1300. Measured over 4,000 director
  waves: ordinary 6-8 ft (83%; 13% at 5.9 ft), sets mostly 8-10 ft (61%, 35% over 10), exceptional 10.5-12.1 ft.
- tiers.exceptional.minHeightMm 3000: the break range is squeezed onto [3000, top] so a pity-promoted ordinary catch
  still rides 10 ft+. Curated waves (fixed personality) keep their heights.
- Career: WaveDirector holdCondition keeps a stop's waveCondition all session; compose/rideWave heightBand maps the
  catch range onto the stop's waveMm. GameScene.sessionWaves is the one seam the career thread sets.
- gameRulesVersion game-1.2.0 (default play changed: wave sizes).
