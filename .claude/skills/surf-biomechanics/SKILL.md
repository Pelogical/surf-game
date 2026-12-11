---
name: surf-biomechanics
description: Authentic surfing biomechanics for SURF.EXE poses and motion. Use when animating or judging a stance, pop-up, pump, bottom turn, top turn, snap, carve, cutback, floater, air, frontside or backside barrel, kick-out or wipeout.
---

# Authentic surfing biomechanics

An actual surfer must recognise the movement. Motion starts in the legs and hips; the board, rail, body and travel
direction must always agree. Use this skill with `surf-rig-animation` (how the code rig produces it) and
`surf-camera` (how it is seen).

## Ground truth in the repo

- Rider is drawn from the **code rig** (`SurfRide/Rig.swift`, `RideScene.buildPose`, `RiderAnimator.swift`), not
  sprite sheets (sheets remain for menus and `-oldRidingView`).
- Barrel stances: `art/production/anim/barrel_poses.json` (rig1 stance space, FS/BS x 9 phases x open/tight; tight
  fit BS 0.558, FS 0.587 body heights), phase machine `SurfRide/BarrelStance.swift`.
- Research: `/mnt/project-files/knowledge/claude/SURF.EXE barrel research report.md`, `... barrel research and
  design.md`, `... camera and animation brief.md`, `... character pipeline research.md`.

## Movement reference (what each move must show)

| Move | Must read as |
| --- | --- |
| Stance | Feet across the stringer, back foot over the fins, front foot near the middle; knees soft; regular = left foot forward, goofy = right. Never mirror the rig in a way that swaps the front foot. |
| Pop-up | Hands under chest, chest lifts, both feet land together in stance in one motion (no knee step for a shortboard), eyes down the line. |
| Pump | Compress (load the board at the bottom of each arc) then extend (unweight at the top); weight shifts front-to-back; rear knee drives; arms balance low; head leads. Phase driven by the recognised rhythm, not restarted per input reversal. |
| Bottom turn | Deep compression, low centre of mass, rail buried, eyes and lead shoulder look up at the target section before the board turns. |
| Top turn / snap | Head and shoulders rotate first, hips follow, back foot drives the tail through; release of spray at the apex; brief regather *after* the turn; extend and drive away. |
| Carve / cutback | Long rail-to-rail arc, sustained lean, arms open; cutback rebounds off the foam back toward the shoulder. |
| Floater | Board rides on the lip, weight centred and slightly forward, compress for the drop back to the face. |
| Air | Compress before the lip, extend to launch, knees pull up, board stays under the feet, spot the landing, absorb on landing with knees. |
| Frontside barrel | Facing the wave, toe-side rail, compact crouch, leading hand toward the face, eyes on the exit. |
| Backside barrel (default = rail grab) | Back to the wave, heel-side rail, deep compression, **rear knee tucked in**, hand on the outside rail, back and shoulders lean into the curved face (wave-relative lean, not a vertical crouch). Pig-dog is a style variant only. |
| Kick-out / wipeout | Two distinct wipeouts: over the top, and caught by the whitewater. Kick-out climbs and exits over the back. |

## Production methods

- **Wave-relative frames.** Lean, compression and rail angle are computed in the wave face frame
  (`faceFrame`, `boardFrame`), so frontside/backside and left/right produce the same body logic mirrored correctly.
- **Pose from clearance.** Barrel compression comes from the actual room under the lip (`tubeSpace` clearance), so
  tight barrels give compact poses and big barrels relaxed ones. Never shrink the rider or inflate the tube to fit.
- **Anticipation and follow-through.** Head leads the shoulders, shoulders lead the hips, the board follows; every
  big move has preparation, action and recovery frames.
- **Body type and style.** Riding styles (`data/riding_styles.json`, body-expression fields owned by WS01) vary
  amplitude and timing, never the underlying mechanics or the physics.

## Common mistakes

- "Wiggling the board" pumping with a static body.
- Rotating the whole rider as one block in a turn; turning before the head and shoulders commit.
- Vertical crouch in a backside barrel instead of leaning into the face; front foot swapping between stances.
- Feet sliding on the deck between frames; board angle and travel direction disagreeing.
- Copying a pose from a single still frame without checking it in motion.

## Testing

- Linux frames: `SnapshotTests` (e.g. `testPumpSequenceFrames`) via a manual `swift-core.yml` run, then
  `python3 tools/ride-snapshots/pull.py <run-id> <dir> [scale]` to rebuild the PNGs from the log.
- Motion: `ios-capture` tapes for FS and BS of each move at normal speed; lay key frames side by side on the foot
  anchor to catch drift; check regular and goofy, left and right.
- Verdict from someone who surfs (Jack) on device; record his corrections here.

## Field notes

- 2026-12-05: Backside barrel default is the rail grab (Jack). Pig-dog only as a style variant.
- 2026-12-10: Pump timing, as built (RideScene.pumpPose, briefs/pumping-biomechanics.md): the legs fold (compress,
  unweight) while the board climbs to the top of the arc, and extend, pressing the board, on the way down through the
  bottom. "Load at the bottom" in the table means the pressure peaks there while the legs are extending, not a crouch.
  Hip travel about ±8 cm; turn lean kept at 55% while pumping so the body rides each swing.
- 2026-12-08: At Newport the room under the approved lip was 0.35-0.54 body heights; pig-dog needs 0.58. Solved with
  a hollower lip on barrel sections (World.hollowAt), not by shrinking the rider.
