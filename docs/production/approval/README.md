# Performance maneuver approval package

2026-12-14. Draft for Jack. Do not merge PR #77, and do not author more moves, until he accepts or rejects this direction.

Branch `cursor/maneuver-approval-2ec8`. It sits on the Lower Trestles beta (board mechanics + barrel anticipation). The clip's extra board attitude is applied **after** `mechBoardFrame()`, and there is one `lastBoard`. `ManeuverAnimTests` (5) passed on Swift 6.0.3, including `testPresentationOnlyAndDeterministic`.

## What was filmed

Linux `RideScene` at 130×282, 30 fps. Same Lower Trestles wave and the same thumb script with clips off and on. Rules events and tick counts matched:

| Ride | Rules result (both passes) | Clip that actually played |
| --- | --- | --- |
| `carves_regular_right_FS` | `power carve` at tick 500, then foam at 545 | `fs_power_carve` (21 frames) |
| `snaps_regular_right_FS` | snap at 354, layback hack at 634, 923, 1207; tube 950–1083 | `fs_layback_snap` (74 frames). The rules event named snap did not select a second clip |
| `snaps_goofy_right_BS` | snap at 350 and 628; layback hack events also logged | `bs_vertical_snap` (113 frames) |
| `barrel_goofy_right_BS` | tube 838–1004, still riding at 1800 | no maneuver clip. Pigdog is the `barrel_poses.json` blend. "Before" was re-rendered with the poses from `fea1efc` (board mechanics still on). "After" uses this branch's poses |

These are not iPhone recordings and not an approval.

## Files

Contact sheets are before (top) and after (bottom). Videos are the trick span at normal speed, then the same span slowed 3×. Phone frame on the left, close-up on the right.

- `01-fs-power-carve-compare.png`, `01-fs-power-carve-before.mp4`, `01-fs-power-carve-after.mp4`
- `02-fs-layback-compare.png`, `02-fs-layback-before.mp4`, `02-fs-layback-after.mp4`
- `03-bs-vertical-snap-compare.png`, `03-bs-vertical-snap-before.mp4`, `03-bs-vertical-snap-after.mp4`
- `04-bs-pigdog-compare.png`, `04-bs-pigdog-before.mp4`, `04-bs-pigdog-after.mp4`

The app target does not call `loadManeuvers`. Clips do not appear in a ride until that wiring lands, after approval.

Known from the original draft, still true here: the carve reads compact in the chase camera. The close-up row is the one to judge.
