# SURF.EXE simulation contract (sim 0.1.0)

This is what the Godot port is written against. The JavaScript in `prototype/sim/` is the
reference implementation; `tests/fixtures/` is the parity target.

## 1. Numeric units

All state is integer. No floats anywhere in `prototype/sim/`.

| Quantity | Unit | Notes |
| --- | --- | --- |
| Time | tick, 1/60 s | fixed step, authoritative |
| Length (`s`, `foam`, `z`) | 1/65536 m ("units", Q16) | a 250 m wave is 16.4 M units |
| Fractions (`h`, load, multipliers) | Q10, 1024 = 1.0 | |
| Speed | Q8, 256 = 1 speed point, range 0..25600 | the normalised 0–100 value |
| Rotation | deci-degrees | 3600 = one spin |
| Score | milli-points | 1000 = 1.0 raw point |
| Data files | mm, mm/s, ms, ticks, Q8/Q10 | converted once at `createSim` |

Arithmetic rules: `idiv(a,b)` truncates toward zero (GDScript `int / int`);
`rdiv(a,b)` rounds half away from zero; products are divided immediately so every
intermediate stays below 2^50. `smoothQ`, `keysAt` (piecewise linear, end values held)
are defined in `fixed.js` and covered by `tests/fixtures/math.json`.

## 2. Coordinates (wave-relative)

- `s` — progress down the line, from the takeoff end. Board position.
- `h` — position across the face, 0 = trough, 1024 = lip. May exceed 1024 briefly in a snap.
- `foam` — position of the breaking foam front along the same axis. The **pocket** is the
  water just ahead of it; in a hollow section the barrel covers `[foam, foam + barrelLen]`
  and `foam + barrelLen` is the **mouth**.
- `z`, `vz` — airborne height above the lip and its rate. `rot` — air rotation.

These are five separate things: progress (`s`), face position (`h`), wave/pocket movement
(`foam`, advanced by the section's peel rate and pace keyframes), board travel speed
(`speedQ`), and airborne displacement (`z`, plus `s` advancing at the launch velocity).

## 3. Speed and displacement

```
trackVelocity(mm/s) = vMin + speed/100 × (vMax − vMin)        vMin 3000, vMax 13000 (provisional)
units per tick      = idiv(mm/s × 65536, 60000)
```

Speed is **track speed**: the board's velocity along `s`, relative to the wave's own
coordinate system. It is the only thing that moves the board. During a maneuver the move's
`line` profile says what fraction of track speed is spent going down the line
(`ds = v × line / 1024`; a cutback goes negative), so a move changes displacement by
redirecting speed, never by writing a position. `tests` assert `Δs == velocity(speed)` every
riding tick.

Track speed is not world-space velocity. World velocity = track velocity along the line,
plus the across-face component implied by `dh/dt`, plus the wave's shoreward propagation.
The last two are presentation-only today; the Godot wave geometry interface must supply
them without touching `s`.

Speed relaxes toward a target given by distance ahead of the foam
(`speed.targetByFoamDistanceMm`): close to the pocket the wave pushes hard, out on the
shoulder it fades. This is the soft track — there are no walls and no clamps. Idle, the
surfer settles where track velocity equals the peel rate. `clampi` is used only as numeric
safety on speed (0..25600) and on a move's *target* height; it never moves the board.

## 4. Update order (one tick)

1. Foam front advances by the current section's peel rate × pace.
2. Input edges (press, release) are derived from `down`; aim is latched while held so the
   release tick uses the last held aim.
3. The active mode updates: gesture → movement → speed → mode transitions.
   RIDE, MOVE, AIR, TUBE, DONE.
4. Chain timeout (only while riding).
5. Foam-overtake and wave-end checks.
6. `tick += 1`.

Events are appended in the order they happen and are returned from `step`. They are not
state and are not hashed. Emitted: `load_started`, `load_updated`, `stall_started`, `pump`,
`maneuver_released`, `maneuver_grade`, `maneuver_landed`, `release_buffered`,
`release_early`, `air_started`, `air_rotate_started`, `air_landing_prepared`, `air_landed`,
`tube_entered`, `tube_pumped`, `tube_exited`, `chain_updated`, `combo_hit`, `speed_changed`,
`wave_finished`.

## 5. Timing — one authoritative definition

**Timing error is measured at release, as predicted apex arrival.**

At the release tick the sim takes the track velocity after the move's speed cost, sums the
move's line profile up to its apex to get the predicted apex position, and compares that to
the section's sweet spot:

```
errTicks = rdiv(predictedApexPosition − sweetSpot, velocity)      positive = late
```

Between release and apex the speed is committed (no relaxation), so the board really does
arrive where predicted — within the per-tick truncation (measured: under 6 cm). The grade
is therefore spatial and temporal at once: it is "how many ticks earlier or later you
should have let go so the apex lands on the visible sweet spot". Faster surfers reach
sections sooner; nothing fires on an elapsed-time marker. `planRelease()` exposes the same
calculation without mutating state — the timing ring and the bots both use it, so players
release *into* a section.

Windows at 60 Hz (one tick = 16.67 ms), `rdiv(ms × 60, 1000)`, compared with `|err| <=`:

| Brief value | Ticks | Effective |
| --- | --- | --- |
| 50 ms | 3 | ±50.0 ms |
| 110 ms | 7 | ±116.7 ms (6.6 rounds up) |
| 200 ms | 12 | ±200.0 ms |

Beyond 200 ms and inside 400 ms the move is `off` (a bog: no score, no speed return, chain
lost, ride continues). Further than that there is no section in reach and the move is
`free` (small score, half speed return, no chain). `settings.trackGenerosity` (percent)
scales all four windows and is recorded in replays.

WaveRecords hold positions, not ticks. A nominal arrival tick can be derived for
scheduling but is never used for grading.

## 6. Gesture state machine

| State | Input | Result |
| --- | --- | --- |
| RIDE | press, release < 10 ticks | pump (gain ∝ (ticks since last pump / 24)², so spam is worth little) |
| RIDE | hold ≥ 10 ticks | load 0→1024 over 48 ticks (0.8 s) measured from the press; surfer drops into a bottom turn |
| RIDE | hold > 48 + 18 ticks | stall: drag, and the wave's push is refused, so the foam can catch up |
| RIDE | release after load | move chosen by aim zone (high / mid / low) and section context, data-driven by priority and `requiresSections`; every zone has an unconditional fallback |
| MOVE | press | load starts immediately (a lock never ignores input) |
| MOVE | release in final 12 ticks (0.2 s) | buffered; executes on the exit tick as a **link** (speed bonus) |
| MOVE | release earlier | reduced pump (`release_early`) |
| MOVE | still held at exit | load carries into RIDE |
| AIR | hold | rotate 12°/tick |
| AIR | release | landing prepared; rotation eases to the nearest full spin if within 45° |
| TUBE | tap | micro-pump: speed impulse, surfer advances toward the mouth |
| TUBE | hold | drag: the pocket deepens around the surfer |

## 7. Maneuver trajectories

A move is data: duration, apex fraction, `apexH` (+ aim gain), `exitH`, and a `line`
profile. Height follows `h0 → apexH → exitH` on two smoothsteps where `h0` is the board's
height at release, so entry is continuous by construction and exit hands the current `h`
to the line follower. Tests bound per-tick `Δs`, `Δh`, `Δz` across full bot rides.

## 8. Barrel

Depth is `mouth − s`. It is derived from positions every time it is needed; there is no
stored tube meter. Tube speed relaxes toward the pocket's current pace (slightly faster, so
an idle surfer drifts out safely). Pace keyframes change the pocket's speed; taps and holds
move the surfer relative to it. Clip when `s <= foam + clipMargin`; clean exit when the
mouth passes behind the surfer or the barrel pinches shut.

## 9. PRNG

xorshift32. `seed(n)`: `x = n XOR 0x9E3779B9` (uint32), `0x6D2B79F5` if zero, discard 8.
`next`: `x ^= x << 13; x ^= x >> 17; x ^= x << 5`, each masked to 32 bits.
`int(n) = next % n`; `range(lo, hi) = lo + int(hi − lo + 1)`. Fixtures: `tests/fixtures/prng.json`.
The sim itself uses no randomness; bots and the generator do.

## 10. Presentation time

- The renderer interpolates between the previous and current tick and reads state only.
- **Hit-stop** pauses the tick clock (50 ms on a perfect grade). No ticks run, so nothing
  is skipped. Input that arrives during a hit-stop is latched and applied to the next tick.
- **Slow motion** scales how fast ticks are consumed. Inputs are stamped with the tick they
  are sampled for, never with wall-clock time, so a replay is identical with effects on or
  off. Consequence to decide deliberately: slow motion gives the player more real time per
  tick, so it widens timing windows in real milliseconds.
- "Reduced effects" turns hit-stop and shake off. It cannot change results.

## 11. Replay format (`formatVersion` 1)

`simVersion`, `dataHash` (FNV-1a 32 over canonical JSON of the six sim data files),
`breakId`, `waveId`, `waveSeed`, the full embedded `wave` record, `loadout`, `settings`,
`inputs` as `[tick, down, aim]` changes, `totalTicks`, `result`, and `checksum`
(FNV-1a 32 over 17 state integers; see `checksum()`).

Archival strategy. A version string does not preserve a replay. `verifyReplay` refuses to
run on a different `simVersion` or `dataHash`. To keep old replays valid:
1. tag every released `simVersion` in git and keep `prototype/sim` (later the Godot sim
   module) buildable at that tag;
2. snapshot `/data` by `dataHash` (a `data/archive/<hash>/` copy made at release time);
3. the replay already embeds its WaveRecord, so it does not depend on the generator;
4. for anything shown to players long-term (leaderboard ghosts), also store the per-tick
   position track, which needs no simulation to play back.
Steps 1 and 3 are in place; 2 and 4 are not built yet.

## 12. Scoring

Raw score = Σ move points + combo bonuses, in milli-points. Move points =
base × grade × load × section affinity × section power × pocket proximity × speed ×
variety × chain. Variety multiplies by 1.0 / 0.60 / 0.35 / 0.20 for the 1st–4th use of a
move within the last four scored moves. Chain grows by 0.1 per scored move inside a
300-tick window, capped at 2.0. Displayed score out of ten is not implemented in the sim;
the intended mapping is `min(10, raw / wave.reference.perfectBotMilli × 10)`, with the
caveat that the reference is a bot's score, not a maximum (measured: expert bots beat it
on some waves). Equipment and cosmetics have no effect on anything.

## 13. Provisional values and deviations

The Consolidated Game Brief was not available. Taken from the kickoff: 60 Hz, 0–100 speed,
0.8 s load, 50/110/200 ms windows, 0.2 s link window, the event names, the section list
for Newport. **Everything else in `/data` is a tuning guess.** Specific choices that need
a decision against the brief:

- Stalling (over-holding) can put the surfer in the barrel without the entry move. The
  entry move is the intended route and scores better, but the permissive path exists and
  the batch shows it can be farmed on hollow waves.
- A fall ends the ride. Newport: air falls on, wider clean tolerance, no tube. Tube lab:
  clips are falls. The brief's beginner-forgiveness rules are not implemented beyond
  `breaks.json: forgiveness`.
- Being overtaken by foam inside the final closeout section counts as a finished ride.
- Half rotations are not landable; only full spins.
- Chain window 5 s so that consecutive sections chain.
