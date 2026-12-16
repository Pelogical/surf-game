# Pull requests and integration order

Read 2026-12-14 from the GitHub API (`state=open`). Mergeability on the API was stale for several (bases had moved). "Clean" below means `git` on that day, not a promise after the next rc push.

## Already on `integration/rc` (`afe238d`)

Squash merges through PR #75, including assisted barrel (#70), drawn-carve judging (#72), composed waves (#69), Newport Tour (#68), founder playtest riding zone / brake / assisted top turn (#61), and free movement at Lower Trestles (#75). The unsquashed `gameplay/free-movement` tip `eefea5c` has the same tree as `afe238d`.

PR #63's barrel camera and lip geometry were merged into `gameplay/free-movement` before the squash (`tubePitch`, `BarrelShot` on rc). The GitHub PR is still open against `gameplay/barrel-assist` (37 commits, draft). Treat it as superseded, not as a second camera to merge.

`release/testflight` points at `afe238d`. TestFlight workflow run_number **8** uploaded marketing version 0.1.0. See `PRODUCTION_STATUS.md`.

## Open, and what to do

| PR | Head | Base on GitHub | Draft | Relation to rc | Recommendation |
| --- | --- | --- | --- | --- | --- |
| #74 | `scope/trestles-free-surf` `5034557` | `integration/rc` @ `83f1378` | no | 5 commits, cherry-picked clean onto `afe238d` in `cursor/trestles-beta-2ec8` | Land via the beta PR. Do not also merge #74 or the menus will conflict |
| #76 | `feel/board-body-mechanics` `e6f8bfb` | `gameplay/free-movement` | yes | 1 commit on the matching tree; cherry-picked clean | In the beta PR. Leave #76 open until that merges, then close as included |
| #77 | `anim/performance` `0cc3d57` | `integration/rc` @ `afe238d` | yes | 2 commits. Conflicts with #76 on `lastBoard` and board frame order | **Do not merge.** Reconciled on `cursor/maneuver-approval-2ec8` |
| barrel anticipation (no PR) | `barrel/anticipation` `e109399` | on top of free-movement | — | 2 commits; `RideScene.resetRider` and a film JSON line conflicted with #76 and were combined | In the beta PR |
| #45 | `gameplay/pacing` | `integration/rc` @ `afe238d` | yes | Flag `FreeOptions.pacing` defaults off | After the beta. Re-test on free-movement waves before turning the flag on. Do not stack another drive change on top of anticipation in the same PR |
| #50 | `camera/drone` | `integration/rc` @ `afe238d` | yes | Offset on the chase camera; claims barrel wins | After barrel anticipation camera is accepted. Both edit `RideScene` camera. One camera owner at a time |
| #57 | `style/surf-style` | `integration/rc` @ `afe238d` | no | Large cosmetic library, not wired into the app | After maneuver approval. Two pose overlays will fight in `buildPose` if both land blindly |
| #62 | `perf/lab` | `integration/rc` @ `d1f9f87` (older) | yes | Instrumentation only | Rebase onto rc after the beta. No gameplay. Needs a device session to mean anything |
| #66 | `qa/gameplay-lab` | `gameplay/assisted-top-turn` | yes | Test-only thumb profiles | Rebase onto the beta. Run smoke always; `LAB=1` as evidence. Do not tune on seeds 70001–70003 |
| #23 | `art/tube-interior` | `integration/rc` | yes | Art reference | Not a gameplay merge |
| #6 | `ci/ios-native` | `production` | no | CI that rc already has | Do not merge (would touch `production`) |
| #2 | `beta/testflight-ready` | `production` | no | Early beta, superseded by rc | Do not merge |
| #1 | `intro/studio-ident` | `production` | no | Intro is already on rc | Do not merge |
| #3 | `game/progression` | `beta/testflight-ready` | yes | Progression is on rc | Do not merge |

## Safest order from here

1. Beta PR (`cursor/trestles-beta-2ec8` → `integration/rc`): product scope, board mechanics, barrel anticipation. Green Linux tests and one ios-native compile.
2. Jack plays that build on a phone (checklist in `PLAYTEST_REPORT.md`). No TestFlight upload until he asks.
3. Jack reviews the maneuver films on `cursor/maneuver-approval-2ec8`. Merge only the moves he accepts. The app does not load the clips until that merge wires `loadManeuvers`.
4. Rebase #66 (lab) and #62 (perf recorder).
5. One camera PR: either keep anticipation's barrel camera or add #50's drone offsets, not both in one diff.
6. Pacing (#45) stays flag-off until a held-out lab run on Trestles waves.
7. Surf-style library (#57) after the maneuver direction is approved, and only if `buildPose` has a single overlay owner.

```mermaid
flowchart TD
  rc["integration/rc afe238d"] --> beta["beta: scope + board mechanics + barrel anticipation"]
  beta --> phone["Jack on device"]
  beta --> anim["draft: 4 maneuver clips reconciled with board frame"]
  anim --> jack["Jack visual approval"]
  jack --> moreMoves["more clips only after approval"]
  beta --> lab["rebase gameplay lab and perf recorder"]
  phone --> cam["one camera pass: anticipation or drone, not both at once"]
  cam --> pacing["pacing flag still off until a held-out run"]
```
