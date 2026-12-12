---
name: surf-camera
description: Dynamic camera systems for SURF.EXE. Use when changing the riding camera, barrel camera, takeoff/beach camera, camera transitions, zoom by speed or wave size, shake/punch, occlusion and clipping, or framing in portrait.
---

# Dynamic camera

Owners: game-feel lead (riding and barrel camera, reactions); takeoff thread (`camera.beach`, cutscene framing).
Code: `RideScene.camera(_:)` and `tubeCam`, `lookAt` in `SurfRide/RideScene.swift`; `RideScene.punch` (PR 34);
tuning in `data/presentation.json` (`camera`, `ridingCamera`, `barrel`, `slowMotion`) and `data/wave_catching.json`
(`camera.beach`).

## Decided framing

- Riding: over the shoulder, three-quarter view from behind, a bit further out, higher and closer to shore than the
  first version (decisions brief s5), portrait.
- Takeoff: beach-side view, slightly wider than the riding camera, showing wave scale, shape, power and direction;
  blends seamlessly into the riding camera.
- Barrel: third person behind the surfer looking down the line; slides into the hollow behind the rider, slightly
  higher and tucked into the upper interior when clearance allows; shows the lip overhead, the curved wall, the
  rider's real stance, the board on the face and the open exit. No clipping through the wave, no washed-out exit, no
  abrupt jumps, no occlusion of the rider, no confusing orientation change.

## How the current camera works (read before changing)

- Distance/height/side/ahead offsets scale with `W.SZ`; distance grows with speed relative to peel; low turns drop
  the camera and raise the aim; airs pull back and up; wipeouts pull back.
- Barrel blend `tb` is a critically damped spring (stiffer entering than leaving); the in-tube position comes from a
  geometry search (`tubeCam`, every ~0.09 s) with a fallback under the lip's underside; a quadratic Bezier through a
  "door" point moves the camera into the tube; focal length narrows with how far back the camera sits.
- An exit clamp keeps the camera from swinging back into the tube after exit; a minimum distance from the head
  prevents near-plane clipping; per-axis exponential smoothing `1 - exp(-dt*k)` (frame-rate independent).
- Impact shake is squared, suppressed inside the barrel.

## Production methods

- **Geometry-driven placement.** Use the wave's real hollow polygon and underside to place the camera; validate the
  line of sight to the rider (`clearLine`) rather than trusting fixed offsets.
- **Look-ahead in the direction of travel**, more at speed, less during precise moments (barrel line, landing).
- **Reactions return exactly.** Punch, kick and shake always return to the unperturbed path; the HUD never moves.
- **Controls never invert.** Camera swings (barrel, wave direction) must not change what a thumb drag means.
- **Portrait framing** is its own tuning: keep the rider in the lower-middle third and the wave face above.
- **Wave size changes framing.** Bigger waves need more distance and height so scale reads; tune with the wave lead.

## Common mistakes

- Camera reactions applied to a hidden renderer (fixed in PR 34).
- Fixed offsets that clip into the wave on bigger or hollower sections.
- Slow-motion and zooms on ordinary events (they become noise).
- Too tight a riding camera: the player cannot see the next section in time.

## Testing

- Capture tapes through the barrel (barrel-newport-fs/bs) and turns/airs, before and after, at normal speed.
- Clipping checks: count frames where the camera is inside water geometry or the rider is occluded (add to the
  scenario report when touching the camera).
- Bigger-wave captures from the wave lead's curated waves.

## Field notes

- 2026-12-08: Jack sent a tube reference (inside looking out the mouth, rider small from behind, little whitewater)
  and asked not to change the barrel camera until he had played the build. Target frame: draft PR 23 (reference).
- 2026-12-10: the chase camera is about 6.5 m x size behind the board; white water further back than that is behind
  the lens. Build 5 held the board 8.4-10.3 m ahead, so Jack never saw the breaking section. `pocketFraming` eases
  the camera back. Top-turn camera and slowdown: `ManeuverCam.swift`, `data/maneuver_camera.json`, weight in
  `rs.maneuverW`, scaled by `st.trPower`.
- 2026-12-12 (barrel anticipation): under free movement the lip throws from the white water BEHIND the rider
  (barrelFromFoam), i.e. right where the chase camera sits, so the white wall filled the lens before the cut. Fix:
  `rs.barrelApproach` (from SurfCore `BarrelFlow`) eases the camera in close behind the rider ~2-3 s ahead, distance
  shrinks as `rs.barrelThrowS` nears 0; `rs.coverFrontX` clamps it ahead of the throw. A clearance pass after
  smoothing (`camClearance`: point + near-plane samples + path from last frame) picks the nearest clear fix.
  Two parking bugs seen: `keepInHollow` fell back to the old camera point while the rider rode away (freeze, then a
  4-6 wu jump) and `camInside`/`leadHold` latched the barrel shot after the exit. Gate both on the barrel phase.
  Test: `FreeMovementFilmTests.testBarrelCameraClearance` (headless, 10 scenarios, 0 frames in water, step < 2.5 wu).
  Clips: `tools/playtest-film/barrel_debug.py` (--plain for the game view).
