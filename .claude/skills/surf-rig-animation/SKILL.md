---
name: surf-rig-animation
description: Character rigging and animation for SURF.EXE's code rig. Use when changing rider poses, the capsule rig, RiderAnimator, pose blending, pump/turn/barrel/takeoff animation, riding styles' body expression, or board-rider synchronisation.
---

# Character rig and animation

The in-water rider is drawn from a **procedural code rig**, not sprite sheets: `SurfRide/Rig.swift` (capsule rig in
rig1 stance space), `RideScene.buildPose` (board basis -> pose from a `BodyCommand`), `RideScene.settleCompression`,
`SurfRide/BarrelStance.swift` (barrel phase machine), `SurfRide/Styles.swift` and `data/riding_styles.json`
(body expression). `game/App/RiderAnimator.swift` + sprite sheets remain for menus and `-oldRidingView`.
JS reference rig: `tools/art/sprites/rig.mjs` (3-tone gameplay rider), poses `tools/art/sprites/poses.mjs`.
Owner: game-feel lead for animation state; WS01 core lead for the rules that drive it.

## Pipeline rules

- **Pose = f(state).** A pose is computed every frame from sim state (heading, rail, compression, maneuver phase,
  tube clearance, rhythm phase) through a `BodyCommand`. Animation never writes back to the rules.
- **Board frame first.** Build the board basis (H nose, Y toe-side, Z deck normal) from the wave face frame, then
  place feet on the deck, then solve legs, hips, spine, shoulders, arms, head. Feet never slide on the deck.
- **Phase-driven cycles.** Pumping is driven by the recognised rhythm phase (0..1 per cycle) and physical movement,
  not restarted on each input reversal. Turns use the rules' swing/regather/drive counters (trT, trSwing, trDur,
  driveT) so the regather lands after the swing.
- **Blend, don't snap.** Crossfade body commands with critically damped springs; give every state change (land,
  pop-up, turn exit, barrel entry/exit) its own in-between; minimum dwell so a state cannot flicker.
- **Clearance-driven compression.** Barrel compression and lean come from `tubeSpace` clearance and the
  `barrel_poses.json` phases (FS/BS x 9 phases x open/tight). Do not scale the rider.
- **Mirroring is explicit.** Goofy is handled in `toRig` (toe-side sign); test regular/goofy x left/right x FS/BS.
- **Styles change expression, not mechanics.** Amplitude, timing, arm style and grabs may vary; stance, foot
  placement and physics never do. A base (no style) rider must still look good.

## Takeoff cutscene

- Owned by "Replace lineup with takeoff cutscene": `SurfRide/TakeoffCutscene.swift`, `data/wave_catching.json`
  `cutscene` + `camera.beach`. Sequence: paddle, tail lift, acceleration, pop-up, stance, drop, compress, rail
  engage, redirect, blend to riding camera. Same wave, same rider, same board orientation, same light.

## Common mistakes

- One-block rotation in turns (head/shoulders must lead, hips follow, board last).
- Animation restarted per input event (pump looks like a wiggle).
- Pose computed in screen space, so frontside/backside look different for the wrong reasons.
- Long reward/celebration animations that block the next wave.
- Inventing new animation content outside a brief (AGENTS.md: mark unimplemented content explicitly).

## Testing

- Linux snapshot frames (`SnapshotTests`, `tools/ride-snapshots/pull.py`) for key poses; lay a cycle out side by side
  on the foot anchor and check for drift and side-flipping details.
- `ios-capture` motion clips at normal speed plus a slowed copy; both stances, both directions.
- Biomechanics check against `surf-biomechanics`.

## Field notes

- 2026-12-08: In-water cosmetics come from the code rig (`RigLook.wearing()`), patterns from
  `tools/art/sprites/patterns.mjs` with Swift contract `art/cosmetics/pattern_fixtures.json`.
- 2026-12-10: Surf Style moves (SurfRide SurfStyle.swift, data/surf_style.json from tools/surf-style/library.py) are a
  keyed overlay on buildPose, never a replacement: author FS keys in the barrel-stance vocabulary, BS mirrors y. Feet
  are clamped to the deck and StyleDeck.keepReach pulls the pelvis inside leg reach, or IK floats a foot. A "new move"
  must move hips/knees/chest/head >0.05 body heights from the standard (testEveryMoveIsItsOwnSilhouette): arm-only
  variants fail. Preview any move with StylePreview (same buildPose as the game).
- 2026-12-10: Studio (Created Good) clips enter through tools/studio-interop/CONTRACT.md + StudioClip.swift. The rig's
  stance is wider than the studio mannequin's: re-seat the pelvis to match leg extension (matchExtension) or every
  retargeted pose looks over-crouched. Compare shapes in the pelvis frame, not world.
