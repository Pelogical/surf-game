# SURF.EXE — Water Lab 0.0.5: The Living Wave
Created Good Technologies · experimental browser surfing game.

## Run
```sh
python3 -m http.server 8000
```
Open http://localhost:8000. No dependencies. Vercel serves the static project.

## Controls
Regular: left foot forward, right joystick by default. Goofy: right foot forward, left joystick. Layout can override stance. Left/right or A/D steer board-relative; hold progressively loads rail. Down/S shifts weight back (nose rises); Up/W shifts forward (tail rises). Brief down then up pumps; sustained back weight stalls. Longboard: holding forward/back walks the deck; short taps still pump. E releases contextual Flow maneuver on shorter boards; Shift grabs rail. Classic: Space paddles, Shift ducks, E turns/pops. C changes camera, R restarts. Board, seed, scale and assistance apply on reset. Reduced effects disables camera swing and apex time scaling. The floating-stick option currently uses a touch-relative origin within the existing joystick pad.

## Living Wave
Seeded sections include open, flat, fast wall, bowl, crumbling lip, hollow, short and end closeouts, reform and double-up. Shared breakTime/sampleBreak control feathering, crumbling, temporary tubes and foam collapse. Doho is trim-first with broad recovery; Jetties and Chopes need active riding. Wider performance faces, flats grace, clean kickouts, shoreward propagation, board/wave energy fit, and time-limited sections. Wave and shore position are distinct. Preset heights/widths and all coefficients are arcade hypotheses, not real-break measurements.
Renderer: software-projected low-resolution canvas, raised animated foam, world-anchored shoreline and landmarks, tail wake and spray pool, board-specific outlines, cross-step pose and camera effects. Foam and tubes read the same break state as physics. Guide overlay optional.
Flow sequences: commit, arc, apex, exit (up to 1.6 s locked), then one-second assisted recalibration. Context selects turn, cutback or floater-labeled sequence. A floater is not a separate physical airborne/contact model yet. Longboard uses deck position instead of Flow turns.

## Test / replay
```sh
node engine.test.js
```
Outputs measured benchmark data and target booleans. Core invariants assert; unmet experimental thresholds remain visible in targets rather than being silently discarded. Export replay JSON records the per-tick input stream and config; current ride can be played back from the laboratory or finish screen. Export trace CSV provides raw input, section, break phase, foam, turn radius, assistance, sequence and other telemetry. Simulation steps at 120 Hz; rendering/particles are not inputs to the engine.

Latest scripted benchmark:
- T1: 20/20 Doho log finishes; all four boards fail early on Jetties and Chopes, 20/20 each.
- T2: 20/20 Chopes log and fish line-hold runs fail to complete.
- T3: Jetties thruster 60/72, Chopes thruster 66/72, Chopes step-up 64/72 reach upper third after drop/turn and survive 1 s; Doho thruster 32/72 (trim-first).
- T4: sustained back weight 16.4%, 17.3%, 20.8% speed loss relative to paired neutral; 0.2 s tap losses below 1%.
- T5: no pump work from 4/6/8/12 Hz input spam.
- T6: 36/50 scripted handbacks within face/heading limits, target 45/50; maximum lock 1.592 s. This remains an unmet target.
- T7: exact same-config per-tick engine replay. Full browser effects-on/off human/device parity not measured.
- Core regressions: classic takeoff, stance/direction mapping, mirrored cutback, pitch, pump, longboard deck movement, timed break lifecycle.

## Remaining work
The external brief is a design target, not fully certified. Full parameter extraction, geometric tell lead validation, 200-point rendered foam comparison, all flats/edge and noseride recovery checks, improved sequence handback, visual silhouette recognition, human H1-H3, and real browser/device FPS testing remain. Floating pad and floater sequence are provisional. No actual 3D rig, aerials, audio, backend or new dependencies. Visuals have passed mocked canvas initialization/frame smoke checks, not a human visual inspection. Preserve the existing controls and deterministic simulation. Original 0.0.4 baseline is commit d77628e.
