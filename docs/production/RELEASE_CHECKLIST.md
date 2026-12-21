# Release checklist

2026-12-16. Internal TestFlight is allowed only when Jack asks. This checklist does not authorise an upload. Public App Store submission is not approved. Real-money purchases and ads stay off.

Evidence words are never mixed: **automated** (Linux or unit tests), **simulator** (UI tests on a GitHub Mac), **device** (a real iPhone), **human** (Jack's verdict).

## Already true of `integration/rc` `2148464` (TestFlight 0.1.0 (9))

- [x] ios-native success on that SHA, unit and simulator UI tests: run [49618899098](https://github.com/Pelogical/surf-game/actions/runs/49618899098). 83 unit tests and 28 UI tests, 0 failures.
- [x] release-readiness success on that SHA: run [49618899093](https://github.com/Pelogical/surf-game/actions/runs/49618899093). `ReleaseReadinessTests` (privacy manifest bundled, no non-exempt encryption, app icon present, portrait only) passed in the ios-native run.
- [x] TestFlight workflow run_number 9 uploaded 0.1.0 (9) from `release/testflight` at the same SHA: [49631816539](https://github.com/Pelogical/surf-game/actions/runs/49631816539). Internal testers only. Jack approved this upload on 2026-12-15.
- [x] `production` was not moved.
- [ ] Jack has not recorded a play verdict on build 8 or build 9 in the repo.

## Checks from the beta list, now on rc

- [x] Linux: swift-core, surf-meta, surf-frontend and quality-gates success on `c21544a` (PR #78's head, merged into rc as `4bc1b03`). Automated.
- [x] `FixtureTests` pass with `rulesVersion` `free-0.15.0`; `gameRulesVersion` stays `game-2.2.0` on rc (PR #85 proposes `game-2.3.0`; not merged). Automated.
- [x] Play Now shows LOWER TRESTLES, four doors, no Career, no Shop, no coin balance: `FreeSurfScopeUITests.testTheMenuHasFourDoorsAndNoProgression`. Simulator.
- [x] Free Surf chains waves and ends with personal bests: `FreeSurfScopeUITests.testPlayNowChainsWavesQuicklyAndEndsWithPersonalBests`. Simulator.
- [x] A ride's `breakId` is `lower_trestles`: `ScopeTests` (surf-frontend). Automated.
- [x] `-fullGame YES` still reaches Career and the shop: `JourneysUITests.testCareerOpensAndStartsAContestHeat`, `testShopHoldToBuySpendsCoinsAndEquips`. Simulator.
- [x] Save data from a full-game profile still loads in the beta: `BetaAccessTests` (surf-meta). Automated.
- [x] `-freeMovement NO` launches and rides: `BarrelScreenshotUITests.testBarrelStates` shoots the tell with it off. Simulator.
- [ ] `-boardMechanics NO` launches and steers: PR #88 (`DragUITests.testSteeringNeverFlipsForStanceOrWaveDirection`). Simulator, waiting on its run.
- [ ] Steering never flips for regular or goofy on lefts or rights (D042): same PR #88. Simulator. The phone check below still stands.
- [x] Maneuver branches (#79, #81, #82, #83) are **not** in rc or in build 9.
- [x] No new secret, product id, ad SDK or package in rc since build 8: `afe238d..2148464` read on 2026-12-16; `project.yml` only adds two data files (`barrel_flow.json`, `product_scope.json`) and the icon note.

## Before friends can install (App Store Connect, Jack's steps)

- [ ] Privacy policy page at a public URL. Draft exists; waiting on whose name goes on it (Jack or Created Good).
- [ ] Feedback email set in TestFlight (the createdgoodtech mailbox was suggested).
- [ ] Beta description and What to Test notes (drafts in the playtest kit).
- [ ] External test group created and build 9 (or a later one) submitted for Beta App Review.
- [x] App icon: Jack picked the board icon on 2026-12-15; it is in build 9.

## Phone session (Jack)

Build: TestFlight 0.1.0 (9), or a later upload he explicitly requests. Do not call simulator frame time an iPhone number.

1. Fresh profile. Skip intro. Time from launch to standing on the first wave.
2. Confirm the menu: Play Now, My Quiver, My Surfer, Settings. Break name Lower Trestles. No shop, no career, no level, no coins.
3. Regular, right-hand wave: thumb right of centre, drag toward the lip and back down. Then goofy (thumb should sit on the left by default) on a right and on a left. Steering must not flip (D042).
4. Hold a neutral thumb for most of a wave. The ride should end. It should not pay a session record for doing nothing.
5. Two slow pumps, then a bottom turn and a top turn. Note if speed builds and if the board banks onto the rail or stays flat. `-boardMechanics NO` is the comparison.
6. Watch a hollow section from the shoulder. The face should steepen and the lip should pitch before the barrel camera and before the game treats you as tubed. If the tube call happens on an open face, that is a fail of D038.
7. Shortboard, fish, and longboard on the same conditions. They should turn and carry differently. Write one sentence each (D043).
8. Change board graphic and a riding style in My Surfer. The next wave should show that board and that body style.
9. Let a score card run out: the "next wave" tip must be gone before the takeoff (D035, fixed in code, never seen on a phone).
10. End the session. Personal bests should show. Force-quit and relaunch: bests remain, career progress if any old save existed is unchanged.
11. Twenty minutes: heat, hitches, audio, haptics.

## Explicitly not this release

- Merge to `production`.
- Public App Store.
- More than the four approval maneuvers, and those four only after Jack says the direction is right.
- Barrel tuning PR #85 until Jack says yes.
- Drone camera, pacing default-on, surf-style unlock economy.
- New breaks beyond Lower Trestles.
- Logo lockup. Current mark is provisional.
