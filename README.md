# SURF.EXE — Water Lab

Experimental mobile-first surfing game. This browser implementation is a mechanics testbed, not the final native Godot game.

## Run
From a cloned repository:
```sh
python3 -m http.server 8000
```
Open http://localhost:8000. No dependencies. For static hosting import this repository with framework Other, root ./, no build command, output root.

## Controls (0.0.2)
Regular stance: right joystick, left actions; goofy: mirrored. Left/right or A/D steer relative to the board with unrestricted angular heading. Up/W loads tail and raises nose; down/S loads front and raises tail. Coordinate steering and weight transfer to pump. Shift grabs rail; E attempts contextual move. Classic retains Space paddle, Shift duck, E turn/pop. C camera, R reset. Practice drills: Normal, Shoulder cutback, High-line drop. Wave-relative baseline retains alternative directional mapping. Full Play enlarges the stage on landscape phones. Export Ride Trace saves detailed 10 Hz telemetry for the current ride.

## Regression checks
Run `node engine.test.js`. Scripted tests cover 30 s neutral trim, a nearly 180-degree cutback with >5 m actual backward travel and successful redirect, valid pump energy during that sequence, zero pump energy from vertical spam, pitch direction, mirrored break parity and classic takeoff. These are automated simulation checks, not human playtesting.

## Research hypotheses (not validated physics)
- Gravity-inspired acceleration down the face and climbing costs; pocket energy, drag and shoulder slowdown.
- A longboard's glide and a step-up's hold should matter in different conditions.
- Pump compression and release must be timed; repeated tapping should not dominate.
- Heavy reef waves should demand precise positioning, speed and rail control.
- Compare inertial, responsive and assisted steering on identical deterministic presets.
- Reference reading: https://www.surfline.com/ ; https://www.surfertoday.com/surfing ; https://www.surfscience.com/ . These are starting points for research, not evidence that the coefficients are accurate.

## Test protocol
Five rides per configuration. Begin with Doho/log, then Jetties/thruster, then Chopes/step-up. Compare neutral trim, pump cadence, held rail and aggressive steering. Change only one variable between sets. Export run history CSV; separately rate fun, control, readability and authenticity 1–5.

Acceptance targets (proposed): a novice can sustain a mellow ride within three attempts; heavy-wave success requires deliberate input; pump release improves speed only in usable sections; board tradeoffs are observable; camera changes do not change simulation; regular/goofy inputs are equivalent.

## Current limitations
Canvas projects 3D geometry in software; no GPU mesh pipeline or imported character rig yet. Wave shapes, barrel enclosure and maneuvers are approximations; the board follows the local tangent plane with pitch and roll offsets, and the chase camera rotates with heading. Stance presentation remains procedural, not a full character rig. The score is laboratory points, not competitive judging. No career unlocks, live multiplayer, replay editor or final customization yet. Browser rendering/touch input and revised tuning require hands-on testing. All presets are fictionalized interpretations. Source repository is private; hosting is not configured by this commit.

## Architecture
engine.js: 120 Hz-ready deterministic simulation, shared wave profile, specific-energy budget, grip-limited angular motion, weight transfer, trajectory-gated pump work and telemetry.
index.html: input, software 3D projection, HUD, presets, local telemetry.
