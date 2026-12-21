# Studio → game motion contract (surfstyle-clip/1)

Shared technical contract between the Created Good media studio (`Pelogical/surfexe-media`, mannequin and solver in
`render/blender/cg_mannequin.py` and `cg_pose.py`, motion data in `src/surfexe_media/motion/`) and SURF.EXE
(`game/SurfCore/Sources/SurfRide/StudioClip.swift`). Owner brief 2026-12-10, section 5. Version 1, 2026-12-10.

The game does not change its renderer or animation architecture for this. A clip is retargeted onto the game's code rig
and becomes an ordinary Surf Style move (`data/surf_style.json` entry with `"clip": "<id>"`, file in `data/studio_clips/`).

## 1. Skeleton hierarchy

Studio side (cg_mannequin `BONES`, `cg_standard` preset, 1.78 m): `pelvis → spine_01 → spine_02 → spine_03 → neck_01 →
neck_02 → head`; per side `l`/`r`: `clavicle → upperarm → lowerarm → hand`, `thigh → calf → foot → ball` (thigh parented to
pelvis, clavicle to spine_03). Each bone's **head** is the joint the clip records; `head_top` is the head bone's tail.

Game side (Rig.swift, line-for-line port of the approved rig1.js): a low-DOF rig built per frame from targets: pelvis
centre `P`, hip yaw `hy`, spine direction `sp`, shoulder yaw/tilt `sw`/`st`, hand targets `hf`/`hb`, knee pole hints
`kf`/`kb`, gaze `lk`, feet on the deck `fa`/`ba`; two-bone IK for legs (0.245 + 0.245) and arms (0.16 + 0.155).

| Studio joint (bone head) | Game target |
| --- | --- |
| `thigh_F`, `thigh_B` | `P` = midpoint (height re-seated, see 6), `hy` = yaw of the hip line |
| `calf_F`, `calf_B` (knees) | `kf`, `kb` = knee minus hip–ankle midpoint (pole direction) |
| `foot_F`, `foot_B` (ankles) | not copied: the rig keeps its deck stance `fa (0.23, 0, 0.035)`, `ba (-0.27, 0, 0.035)` |
| `upperarm_F`, `upperarm_B` | `sp` = pelvis → shoulder centre; `sw`, `st` from the shoulder line |
| `hand_F`, `hand_B` (wrists) | `hf`, `hb` |
| head forward (head bone Z axis) | `lk` |
| `lowerarm_*`, spine_0x, neck, clavicles | not driven (the rig solves them); used for QA error only |

`F` = the foot nearer the nose: left for regular, right for goofy.

## 2. Joint rotations

The clip carries **joint positions**, not local rotations, plus one orientation (`headForward`). Positions survive any
difference in bone roll and rest pose between the two rigs, and the game rig is solved from targets anyway. If the
studio later needs rotation export (for a richer game rig), add `rotations: {bone: [w, x, y, z]}` armature-space
quaternions in a `surfstyle-clip/2`; v1 readers ignore unknown keys.

## 3. Coordinate systems

| | Studio clip (rider space) | Game (rig stance space) |
| --- | --- | --- |
| units | metres | body heights (leg = 0.49) |
| up | +Z | +z |
| nose | +X regular, −X goofy | +x |
| rider faces | −Y (toes side) | +y (toes side) |
| origin | board centre on the deck plane, deck z = 0 | deck plane, feet midpoint (−0.02, 0, 0.035) |

Conversion: `x_rig = x · nose_sign · k`, `y_rig = −y · k`, `z_rig = z · k`, `k = 0.49 / (thigh + calf length)`, then a
translation that puts the ankles' midpoint on the rig's feet midpoint.

## 4. Frame timing

`fps` 30 (any integer allowed), `frames.count = seconds · fps + 1` (first and last frame both included), `t` in seconds.
The game samples keys every 2 frames (15 per second) and plays them over the rules' own maneuver time: the clip's
`seconds` is its authored length; in a ride the phase `u = t / seconds` maps onto the rules' `trT / trDur` (turns),
`airT / airTicks` (airs) or the authored time (bottom turn, loops). A clip never sets how long a maneuver takes.

## 5. Root motion

None. The game's rules own travel, speed and the board's attitude. `space.rootMotion` must say `none`; the per-frame
`board` (roll, pitch, yaw in degrees) is reference for previews and QA only.

## 6. Board orientation and foot contact

The board is the foundation and comes from the rules. Feet are pinned to the rig's deck stance every frame (`contact`
true for both feet is required for every non-longboard clip). Because the studio stance (≈0.32 rig units between ankles
on cg_standard) is narrower than the rig's deck stance (0.50), the pelvis is **re-seated**: its height is set so each
rig leg is exactly as extended (hip-to-ankle ÷ leg length) as the studio leg. Compression, the main read of a surf
silhouette, is preserved; absolute knee positions move by the stance difference. The upper body moves with the pelvis.

## 7. Maneuver phases

`phases: [{name, start, end}]` as fractions 0..1 of the clip, contiguous, first start 0, last end 1. Names per family:
bottom turn `setup, compress, drive, release`; top turn `approach, extend, whip, regather`; air `launch, tuck, grab,
spot, land`. The game aligns them to the rules' maneuver phases (top turn: `whip` ends at the rules' swing end,
`trSwing / trDur`); v1 plays them linearly and reports the alignment in tests.

## 8. Animation blending

Clip keys are absolute targets with weight 1, eased in and out by the move's `easeIn` / `easeOut` share and the
renderer's own pose smoothing (rate set by the riding-style package's `flow`), and blend with the barrel stances and
pump overlay like any Surf Style move. Board contact is re-enforced after blending (`StyleDeck.keepReach`).

## 9. Regular / goofy

Studio exports either stance (`stance`). The game converts both to the same stance-space pose (tested: pelvis within
0.004 body heights, hands within 0.006, shoulders within 1°), then mirrors at draw time. One clip serves both stances.

## 10. Frontside / backside

Clips declare `maneuver.side` (`fs` / `bs`). FS and BS are different movements (facing the wave vs back to it) and need
separate clips for top turns and barrels. For shared slots (bottom turn, air) a move may set `mirrorBS` so the game
mirrors y on backside (lean toward the wave = toes side FS, heel side BS).

## 11. Rendering compatibility

The game draws the rig as pixel art at ~45–90 px tall; clips are judged on silhouette (hips, knees, chest, head), not
finger detail. Every clip must pass `SurfStyleTests` (feet on the deck every frame, a silhouette distinct from the
slot's standard) and `StudioInteropTests` (shape error, compression, stance conversion).

## 12. Rights (hard rule)

`surf-game` is public. A clip is loaded only if `provenance.type` is `hand_keyed_original`, `captured_original` (our own
mocap or performer session) or `licensed` with a `rightsRecord`, **and** `clearedFor` contains `game`. Motion
reconstructed from third-party footage (SURF ID) is refused by the loader and must never be committed here (studio
`rights/legal-questions.md` section 4, "In-game motion").

## Export

```bash
# bpy 5.3 wheel + a checkout of Pelogical/surfexe-media (branch visuals/created-good-mannequin-v1 or later)
CG_BLENDER_DIR=/path/to/surfexe-media/render/blender python tools/studio-interop/export_clip.py data/studio_clips
CG_BLENDER_DIR=... python tools/studio-interop/export_clip.py tests/fixtures/studio --stance goofy   # writes <id>_goofy.json
# optional: --render DIR renders the studio mannequin per frame (Cycles CPU, ~0.4 s/frame at 360 px)
```
