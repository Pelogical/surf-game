# SURF.EXE — Water Lab

Experimental mobile-first surfing game. This browser implementation is a mechanics testbed, not the final native Godot game.

## Run
From a cloned repository:
```sh
python3 -m http.server 8000
```
Open http://localhost:8000. No dependencies. For static hosting import this repository with framework Other, root ./, no build command, output root.

## Controls
Regular stance: right joystick, left actions. Goofy: mirrored. Keyboard: arrows/WASD, Space pump/paddle, Shift rail/duck, E move/turn/pop, C camera, R reset. Practice starts on the wave; classic begins paddling out. Select presets and modifiers before reset. Full Play enlarges the stage on a landscape phone.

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
Canvas projects 3D geometry in software; no GPU mesh pipeline or imported character rig yet. Wave shapes, barrel enclosure and maneuvers are approximations. The score is laboratory points, not competitive judging. No career unlocks, live multiplayer, replay editor or final customization yet. Browser rendering/touch input and revised tuning require hands-on testing. All presets are fictionalized interpretations. Source repository is private; hosting is not configured by this commit.

## Architecture
engine.js: deterministic simulation and snapshots.
index.html: input, software 3D projection, HUD, presets, local telemetry.
