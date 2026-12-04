# Godot production handoff (preparation only — no project has been created)

Check the current stable Godot release on the day the project is initialised and record
it in `game/README.md`. Nothing below depends on a specific version beyond typed GDScript
and 64-bit `int`.

## Project structure

```
game/
  project.godot
  sim/            pure logic, no Node dependencies, no floats
    fixed.gd  prng.gd  hash.gd  content.gd  sim.gd  replay.gd
  data/           copied from /data at build time (res://data), never edited here
  input/          gesture_input.gd  (port of prototype/app/input.js)
  wave/           wave_geometry.gd, wave_mesh.gd
  presentation/   surfer.tscn, camera_director.gd, effects/, audio/
  ui/
  tests/          parity runner (headless), reads /tests/fixtures
```

## Module boundaries

- `sim/` extends `RefCounted`, takes dictionaries, returns events. It may not reference
  `Node`, `Time`, `randf`, or any float. One-to-one with `prototype/sim/*.js`.
- A single `RideController` node owns the tick clock: accumulates frame delta, samples
  `GestureInput` once per tick, calls `sim.step`, forwards events on a signal.
- Everything else subscribes to events and reads `sim.derived()`. Nothing else holds a
  reference that can mutate sim state.

## Coordinates and numeric units

As in `sim-contract.md` §1–2. In GDScript: `idiv` is `a / b` on ints (truncates toward
zero); `rdiv` must be written out; after each `<<` in the PRNG and each multiply in
FNV-1a mask with `& 0xFFFFFFFF`. JavaScript `Math.imul` is the masked multiply. Avoid
`%` on negative numbers (the sim only applies it to non-negative values, except the
rotation wrap which adds 3600 first).

## PRNG

xorshift32 as specified in `sim-contract.md` §9. First test to pass: `tests/fixtures/prng.json`.

## Gesture state machine

`sim-contract.md` §6. `GestureInput` tracks one touch index, ignores others, latches a
press that begins and ends inside one tick, releases on `NOTIFICATION_APPLICATION_FOCUS_OUT`
and on touch cancel. Modes A and B live here, not in the sim.

## Wave geometry interface

```
class_name WaveGeometry
func lip_height(s_m: float, foam_m: float) -> float      # metres above trough
func face_point(s_m: float, h: float) -> Vector3          # h 0..1 across the face
func face_normal(s_m: float, h: float) -> Vector3
func barrel(foam_m: float) -> Dictionary                  # { length_m, mouth_m } from sim.derived()
func shoreward_offset(tick: int) -> float                 # presentation-only wave travel
```

Built from the same WaveRecord the sim uses. It maps sim coordinates to world space; it
never feeds anything back. Section shapes (bowl, ramp, crumble, hollow, closeout) must be
readable at the sweet spot, because that is what the player times against.

## Animation trajectory contract

The sim owns where the board is. Animation owns pose only.
- Clips are authored in board-local space, normalised to move progress `u` 0..1 with the
  apex at the move's `apexQ10`. No root motion.
- Board transform each frame = `WaveGeometry.face_point(s, h)` + air `z`, oriented from
  the interpolated velocity; air rotation from `rot`.
- Entry blends from the current pose; never snap to a clip's first frame.
- `animationRef` in `moves.json` is null for every move today.

## Camera director interface

```
func on_event(e: Dictionary) -> void     # maneuver_released, air_started, tube_entered, ...
func update(view: Dictionary, delta: float) -> void
```
`cameraRef` ids in `moves.json` (`cam_ride`, `cam_turn_high`, `cam_turn_wide`, `cam_air`,
`cam_tube`) are names only. Constant down-the-line framing that keeps the foam, the surfer
and the next sweet spot on screen; hit-stop and slow motion per `sim-contract.md` §10.

## Replay format and data loading

Replay: `sim-contract.md` §11, JSON, unchanged. Data: load the six sim JSON files with
`JSON.parse_string`, build the same `content` dictionary, compute `dataHash` over the same
canonical JSON (sorted keys, no whitespace, integers only so number formatting cannot
differ). Reject floats on load.

## Cross-language parity tests (in order)

1. `tests/fixtures/math.json` — `idiv`, `rdiv`, `smoothQ`, `keysAt`, `mmToUnits`, hashes.
2. `tests/fixtures/prng.json`.
3. `dataHash` equals the value in `tests/fixtures/sim.json`.
4. `tests/fixtures/replays/*.replay.json` — re-simulate, compare the checksum every 60
   ticks against `sim.json: checksumEvery60Ticks`, then the final checksum and score.
   The per-second checksums locate the first divergent second.
Run headless in CI; the port is not done until all eight replays match.

## Initial asset requirements

Placeholder-grade only: one surfer rig with poses for trim, crouch/load, top turn, carve,
air tuck, tube crouch; one board mesh; a procedural low-poly wave mesh driven by
`WaveGeometry`; foam and spray particles; landing ring; five short audio cues (pump,
release, grade, land, tube). No finished character art.
