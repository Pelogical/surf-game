# SURF.EXE production status

Updated 2026-12-14, refinement sprint. Facts below were read from the repo and GitHub Actions. Assumptions are marked.

## Refinement sprint (on `cursor/gameplay-closure-2ec8`, stacked above PR #79)

Jack, 2026-12-14: BS vertical snap is the quality benchmark. FS power carve, FS layback and BS pigdog stay and get refined. Rail mechanics and barrel anticipation are provisionally accepted; comparison switches stay (`-boardMechanics NO`, `-freeMovement NO`).

Contract: `docs/production/MANEUVER_CONTRACT.md`. Selection is `ManeuverContext` (flag `contextManeuvers`, on in the app). A low-face swipe is a bottom turn; holding the drag becomes a power carve that climbs toward mid-face and is capped below the lip. A quick release stays a bottom turn. Lip swipes stay the loadout top turn, so the approved snap clip still matches `kind: turn` / `anim: snap`. Upper-face carves are a separate id (`upper carve`) and do not play the power-carve clip.

Control experiments, one cycle, evidence in `ManeuverContextTests` (not the full #66 matrix; that branch still touches `RideScene` / `RideAdapter` and was not rebased on top of the animation files):

| Experiment | App default | Evidence |
| --- | --- | --- |
| Sustained turn | on | Held rail becomes `power carve`, peak height stays at or under hQ 620, and pump count does not rise by more than one. Quick release stays `bottom turn`. Two runs checksum-equal. |
| Airborne horizontal spin | off | Dead band ignores steer under 20. Casual-profile rates on held-out seeds were not re-run, so the flag stays off. |
| Barrel drag | off | Steer toward the curl raises brake weight; small steer does not. Completion versus wipeouts was not measured, so the flag stays off. |

Peak feedback is render-only (`RideScene.notePeak`): 4–7 held frames, rail spray, a small camera punch, one impact haptic. It does not change `session.timeScale`.

macOS CI: both #78 and #79 `ios` jobs were cancelled with annotation "The job was not acquired by Runner of type hosted even after multiple attempts" and "capacity constraints" on macOS arm64. `runs-on` is `macos-15` (arm64). This is not a spending-limit message and not a wrong label. Intel (`macos-15-intel`) is deliberately not the default: a 2026-12-09 run booted the simulator in 18 minutes and never started unit tests. Jack does not need to change billing for this message. Re-run `ios-native` when the arm pool has capacity. The Actions rerun API is not available to this agent's token.

#66 gameplay lab and #62 perf recorder are not rebased in this commit. Both edit files the ride and the animation branch also edit. The closure tests above are the evidence for the flags that shipped.

Release candidate: `integration/rc` at `afe238d` (Free movement at Lower Trestles, PR #75).
`main` is the old browser prototype. `production` is the December 6 sprint-B snapshot (`73f69ba`) and is an ancestor of `integration/rc`. Do not merge into `production`.

This cycle's candidate (not merged): `cursor/trestles-beta-2ec8`.
Visual-approval branch (draft, do not merge until Jack approves the moves): `cursor/maneuver-approval-2ec8`.

## Source of truth

| System | Where it lives | Automated tests | Native compile | Simulator | iPhone | Jack visual approval |
| --- | --- | --- | --- | --- | --- | --- |
| Free movement, Lower Trestles waves, open-face look | `integration/rc` `afe238d` (squash of `gameplay/free-movement`; trees match) | Linux swift-core on that push (see CI) | ios-native run [48912943885](https://github.com/Pelogical/surf-game/actions/runs/48912943885) success | qa/screens branches hold stills from earlier pushes; not a feel test | TestFlight upload of this SHA succeeded (run 8). No play report from that build is in the repo | Not recorded for free movement |
| Career, packs, store, Newport Tour | On `integration/rc`, hidden when product scope is the free-surf beta | SurfMeta tests | Compiled in the same ios-native run | Older journey UI tests | Not this cycle | N/A (paused for beta, not deleted) |
| Product scope: 4-door menu, beta access, session records | `cursor/trestles-beta-2ec8` (from PR #74, cherry-picked). Not on rc yet | Node `tests/product-scope.test.mjs`; SurfFrontEnd `ScopeTests`; SurfMeta `BetaAccessTests` (this cycle, Linux) | Pending this PR's ios-native | UI test `FreeSurfScopeUITests` not run here (no Xcode) | No | Direction is Jack's 2026-12-11 brief; the menu art is not newly approved |
| Board on the face, rail bank, body lean, rail spray | Same beta branch (PR #76). Presentation only. `-boardMechanics NO` restores the previous pose | `BoardMechanicsTests` passed locally 2026-12-14 | Pending ios-native | No new stills | No | Not approved. Default on |
| Barrel forming shape, approach camera, entry window (`game-2.2.0`) | Same beta branch (`barrel/anticipation`, two commits). Read-only phase machine plus a pull-in that starts only near the mouth | `BarrelFlowTests` in that commit; full SurfCore run this cycle | Pending ios-native | No | No | The complaint (barrels appear suddenly) is Jack's. This integration is not yet approved on a phone |
| Performance maneuver clips (4 moves) | `cursor/maneuver-approval-2ec8` only. Reconciled with board mechanics: clip offset applies after `mechBoardFrame()`; one `lastBoard` | Maneuver tests on that branch | Not requested (draft) | Films rendered on Linux if present under `docs/production/approval/` | No | **Blocked on Jack.** Do not merge |
| Drone camera, wave pacing, surf-style library, gameplay lab, perf recorder | Open PRs, not in rc | As claimed in those PRs; not re-run here | Mixed / stale bases | qa/screens for several PRs are generic wave stills, not the feature | No | Drone and pacing are drafts "for the build after next" |
| Barrel camera / lip geometry (PR #63) | Already inside the free-movement tree on rc (`tubePitch`, `BarrelShot`) | On rc | On rc | Prior capture branches | Jack said the barrel cam still needed work (build 5). Later free-movement camera is in rc | Not closed |
| Studio intro, old TestFlight-ready branch, progression PR | PRs #1 #2 #3 against `production` / `beta/testflight-ready` | Superseded by rc | Superseded | — | — | Do not merge those PRs |

## Latest playable build that was actually uploaded

- Branch `release/testflight`, commit `afe238d96cd92ff78aafc6ef2b646ab8ba87bf74` (same tree as `integration/rc`).
- Marketing version `0.1.0` (`game/project.yml`). Build number is the TestFlight workflow `run_number`: **8**.
- Workflow: [testflight run 48934159901](https://github.com/Pelogical/surf-game/actions/runs/48934159901) (attempt 2), job `upload` success, 2026-12-12. The log step "Upload to App Store Connect" succeeded. This agent did not upload anything.
- Native evidence gate for that upload: ios-native [48912943885](https://github.com/Pelogical/surf-game/actions/runs/48912943885) success on the same SHA.
- That build does **not** include product scope, board mechanics, barrel anticipation, or maneuver clips. Play Now on that build still uses the pre-scope menus. Free movement is on by default, and with it every ride is a composed Lower Trestles wave (`GameScene.designedRide`).

## What this cycle did not do

- No merge to `production`. No TestFlight or App Store upload. No monetization SDK.
- No merge of PR #77 and no mass-produced animation library.
- No physical iPhone session. No claim that the beta feels right.
