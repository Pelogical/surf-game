# Maneuver contract

2026-12-14. Shared by gameplay (this branch) and the animation agent (stacked on PR #79).

The animation agent owns clip keyframes (`art/production/anim/maneuvers.json`, `barrel_poses.json`), pose authoring, `tools/maneuver-anim/`, and `docs/production/ANIMATION_REGISTRY.md`. Gameplay owns selection, the rules trajectory, and this schema. A new clip drops in by adding a record the trigger below already understands. No new Swift case.

## Categories

| Category | id | When the thumb asks | Rules trick | Clip `kind` |
| --- | --- | --- | --- | --- |
| Bottom turn | `bottomTurn` | Lower third (`hQ` < 360), hard horizontal swipe, released | carve, name `bottom turn` | `bottomTurn` |
| Power carve | `powerCarve` | That same swipe, thumb kept in the turn (up to 16 extra ticks) | carve, name `power carve` | `carve` (existing `fs_power_carve`) |
| Upper-face carve | `upperCarve` | Left trick at `hQ` >= 520 and below the lip | carve, name `upper carve` | `upperCarve` (no clip until authored) |
| Cutback | `cutback` | Shoulder (`hQ` >= 450), not climbing, swipe back down the face | cutback | `cutback` |
| Lip attack | `lipAttack` | `hQ` >= 700, hard swipe | top-turn loadout (check / snap / hack / gouge by speed) | `turn` plus `anim` id. **BS `snap` is the approved benchmark.** |
| Aerial | `aerial` | Upward swipe with speed near the lip | existing air | not a maneuver clip |
| Barrel stance | `barrelStance` | Already in the tube. No new gesture | existing barrel | pigdog / rail-grab poses |

FS / BS is the existing side: frontside when stance and wave direction match (`regular` on a right, `goofy` on a left). Clips stay one per side. Goofy is the rig's toe-side sign, not a second clip.

The app loads `art/production/anim/maneuvers.json` at ride start (`PlaytestSwitches.maneuverClips`, default on, `-maneuverClips NO` for the procedural body). The BS snap clip plays when the rules' top-turn anim id is `snap`.

`hQ` is `hF / 64` (0 trough, about 1024 lip). Swipe 2 is the right trick, 4 the left trick, 1 an air. Selection is a pure function, `ManeuverContext.pick`. Same inputs, same category. No random cycling.

## Lifecycle

The rules clock is the clip clock (`trT / trSwing / trDur`), already mapped in `RideAdapter.maneuverBody`:

| Phase | Rules | Clip `t` |
| --- | --- | --- |
| Approach | assisted setup (`setupT`) or the first ticks of a low-face carve | -1...0 |
| Load | early swing | 0...0.25 |
| Execution | the whip | 0.25...0.75 |
| Peak expression | `trT == trSwing / 2`, event `trick_hit` | ~0.5 |
| Recovery | regather after `trSwing` | 1...1.5 |
| Return to trim | `trT >= trDur`, mode back to ride | >1.5 |

## Power carve trajectory

A power carve is a lower-face move. While its name is `power carve`, each swing tick eases height toward `hQ` 480 and never past 620. It must not finish on the lip. The lip attack is the move that finishes there. The animation agent re-keys the pose against this path; gameplay does not edit clip keys.

## Feedback profile

Presentation only. Peak hold, punch, spray and haptic do not change `FreeSim` ticks, scores, or input. The sim keeps stepping. `RideScene` repeats the peak frame for 4 to 7 frames (about 66–116 ms at 60 fps), longer when `trPower` is higher, then draws the live frame (caught up). It does not use `session.timeScale` (that scale slows the sim; the older maneuver-camera slowdown still does, and this sprint does not retune it).

Major moves only (`power carve`, `snap`, `layback hack`, `cutback`, `roundhouse`), and only at tier 2 or `trPower` >= 680. A bottom turn and a check turn get no hold.

Schema (data, not code). Clips may add a `feedback` object later; missing fields use these defaults.

```json
{
  "id": "powerCarve",
  "peakHoldFrames": [4, 7],
  "minPowerQ10": 680,
  "spray": { "origin": "rail", "kind": "fan", "count": [8, 20] },
  "camera": { "zoom": 0.05, "shake": 0.15, "seconds": 0.1 },
  "haptic": { "style": "medium", "intensity": [0.45, 1.0] },
  "sound": "existing trick cue"
}
```

Feel targets, for whoever keys the clip: carve heavy and sustained, snap quick, layback committed, cutback flowing, air weightless then a landing, barrel tense and smooth.

## Repertoire slots

Cosmetic. One equipped id per category per side. Empty means the standard clip. No score bonus for a rare variant. Stored on front-end prefs (`repertoire`), not in the SurfMeta save, so old saves still load.

Keys: `bottomTurn.FS`, `bottomTurn.BS`, `powerCarve.FS`, `powerCarve.BS`, `cutback.FS`, `cutback.BS`, `lipAttack.FS`, `lipAttack.BS`, `aerial.FS`, `aerial.BS`, `barrelStance.FS`, `barrelStance.BS`.

## Flags (app defaults)

| Flag | Default in the app | FreeOptions default | Verdict |
| --- | --- | --- | --- |
| `contextManeuvers` | on | off (fixtures stay on the old mapping) | Shipped. Mandated selection, not an experiment. |
| `sustainedTurn` | on | off | Shipped. A held rail lengthens the low-face carve; a quick release stays a bottom turn. See tests. |
| `airRotate` | off | off | Left off. Dead band is in place; casual-profile rates were not re-run on held-out seeds. |
| `barrelDrag` | off | off | Left off. The mapping is tested; barrel completion versus wipeouts was not measured on held-out seeds. |

Launch `-contextManeuvers NO`, `-sustainedTurn NO`. `-airRotate YES`, `-barrelDrag YES` turn the parked experiments on.
