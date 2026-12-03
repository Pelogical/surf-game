# SURF.EXE — Water Lab

Experimental mobile-first surfing game. This browser implementation is a mechanics testbed, not the final native Godot game.

## Run
From a cloned repository:
```sh
python3 -m http.server 8000
```
Open http://localhost:8000. No dependencies. For static hosting import this repository with framework Other, root ./, no build command, output root.

## Controls (0.0.4)
Regular stance: right joystick, left actions; goofy: mirrored. Left/right or A/D steer relative to the board with unrestricted angular heading. Down/S (back) loads tail and raises nose; up/W (forward) loads front and raises tail. Press down then up rhythmically to boost; steering is independent. The chase camera pulls back on a valid pump. Shift grabs rail; E releases a Flow-powered turn. Hold left/right to progressively build rail lean; analog stick deflection controls lean intensity. Flow tracks speed, rail load, pocket and balance. At 44% or more, E with steering commits a roughly 0.78 s animated arc, spends 42 Flow points, and gives an exit boost if the board remains in a viable position. These thresholds and the assistance are provisional arcade tuning. Classic retains Space paddle, Shift duck, E turn/pop. C camera, R reset. Practice drills: Normal, Shoulder cutback, High-line drop. Wave-relative baseline retains alternative directional mapping. Full Play enlarges the stage on landscape phones. Export Ride Trace saves detailed 10 Hz telemetry for the current ride.

## Regression checks
Run `node engine.test.js`. Scripted tests cover 30 s neutral trim, a nearly 180-degree cutback with >5 m actual backward travel and successful redirect, valid pump energy during that sequence, repeated straight-line pump boosts, zero pump energy from 8 Hz vertical spam, corrected pitch direction, four stance/direction combinations, mirrored break parity and classic takeoff. Additional tests verify progressive angular acceleration, charge consumption, successful exit acceleration and rejection of a premature power turn. Mellow zero-input longboard trim travels more than twice as far shoreward as along the crest. These are automated simulation checks, not human playtesting.

## Research hypotheses (not validated physics)
- Gravity-inspired acceleration down the face and climbing costs; pocket energy, drag and shoulder slowdown.
- A longboard's glide and a step-up's hold should matter in different conditions.
- Wave propagation shoreward is independent of lateral peel. Doho starts on a shoreward trim line; the faster reef wave starts more down the line. Longboard trim has mild automatic line assistance.
- Arcade pumping is a back-to-forward weight-transfer boost with minimum load duration, cooldown, pocket/face checks and speed ceiling; no steering requirement.
- Heavy reef waves should demand precise positioning, speed and rail control.
- Compare inertial, responsive and assisted steering on identical deterministic presets.
- Reference reading: https://www.surfline.com/ ; https://www.surfertoday.com/surfing ; https://www.surfscience.com/ . These are starting points for research, not evidence that the coefficients are accurate.

## Test protocol
Five rides per configuration. Begin with Doho/log, then Jetties/thruster, then Chopes/step-up. Compare neutral trim, pump cadence, held rail and aggressive steering. Change only one variable between sets. Export run history CSV; separately rate fun, control, readability and authenticity 1–5.

Acceptance targets (proposed): a novice can sustain a mellow ride within three attempts; heavy-wave success requires deliberate input; pump release improves speed only in usable sections; board tradeoffs are observable; camera changes do not change simulation; regular/goofy inputs are equivalent.

## Current limitations
Canvas projects 3D geometry in software; no GPU mesh pipeline or imported character rig yet. Wave shapes, barrel enclosure and maneuvers are approximations; the board follows the local tangent plane with pitch and roll offsets, and the chase camera rotates with heading. Stance presentation remains procedural, not a full character rig. The score is laboratory points, not competitive judging. No career unlocks, live multiplayer, replay editor or final customization yet. Browser rendering/touch input and revised tuning require hands-on testing. All presets are fictionalized interpretations. Source repository is private; hosting is not configured by this commit.

## Architecture
engine.js: 120 Hz-ready deterministic simulation, shared wave profile, specific-energy budget, grip-limited angular motion, weight transfer, rhythm-gated pump work and independent shoreward propagation and telemetry.
index.html: input, software 3D projection, HUD, presets, local telemetry.
