# Release checklist

2026-12-14. Internal TestFlight is allowed only when Jack asks. This checklist does not authorise an upload. Public App Store submission is not approved. Real-money purchases and ads stay off.

## macOS runner (2026-12-14)

`ios-native` on PRs #78 and #79 was cancelled before any step ran. The check annotation was: "The job was not acquired by Runner of type hosted even after multiple attempts" plus a notice that macOS arm64 runners are capacity-constrained. The workflow label is `macos-15`, which is the arm64 hosted image, overridden only by the repository variable `IOS_RUNNER`. No log line mentioned a spending limit or a missing payment method. Do not switch the default to `macos-15-intel`: that image was tried on 2026-12-09 and the simulator did not reach unit tests. Do not switch to a larger paid runner.

## Already true of `integration/rc` `afe238d`

- [x] ios-native success on that SHA: run [48912943885](https://github.com/Pelogical/surf-game/actions/runs/48912943885).
- [x] TestFlight workflow run_number 8 uploaded 0.1.0 (8) from `release/testflight` at the same SHA: [48934159901](https://github.com/Pelogical/surf-game/actions/runs/48934159901). That build is free movement without product scope.
- [x] `production` was not moved.
- [ ] Jack has not recorded a play verdict on build 8 in the repo.

## Before the beta branch is a TestFlight candidate

- [ ] `cursor/trestles-beta-2ec8` ios-native: compile, unit tests. UI tests (`FreeSurfScopeUITests`) still need the `ui-tests` label or a dispatch with `ui_tests` true. Not run yet.
- [ ] Linux: `swift test` SurfCore, SurfMeta, SurfFrontEnd; `npm test`; `npm run validate-data`. Record the counts in `PLAYTEST_REPORT.md`.
- [ ] `FixtureTests` still pass with `rulesVersion` `free-0.15.0`. `gameRulesVersion` `game-2.2.0` is the default-play stamp only.
- [ ] Play Now shows LOWER TRESTLES, four doors, no Career, no Shop, no coin balance.
- [ ] A ride's `breakId` is `lower_trestles` and the wave is a composed Trestles recipe (not the Newport generator).
- [ ] `-fullGame YES` still reaches Career and the shop (regression). Save data from a full-game profile still loads.
- [ ] `-boardMechanics NO` and `-freeMovement NO` still launch (A/B).
- [ ] Maneuver branch is **not** in the archive.
- [ ] Privacy manifest and release-readiness workflow green (they run on `game/**` PRs).
- [ ] No new secret, product id, or ad SDK.

## Phone session (Jack)

Build: install from Xcode off the beta branch, or a TestFlight upload he explicitly requests. Do not call simulator frame time an iPhone number.

1. Fresh profile. Skip intro. Time from launch to standing on the first wave.
2. Confirm the menu: Play Now, My Quiver, My Surfer, Settings. Break name Lower Trestles. No shop, no career, no level, no coins.
3. Regular, right-hand wave: thumb right of centre, drag toward the lip and back down. Then goofy (thumb should sit on the left by default) on a right and on a left. Steering must not flip.
4. Hold a neutral thumb for most of a wave. The ride should end. It should not pay a session record for doing nothing.
5. Two slow pumps, then a bottom turn and a top turn. Note if speed builds and if the board banks onto the rail or stays flat. `-boardMechanics NO` is the comparison.
6. Watch a hollow section from the shoulder. The face should steepen and the lip should pitch before the barrel camera and before the game treats you as tubed. If the tube call happens on an open face, that is a fail of D038.
7. Shortboard, fish, and longboard on the same conditions. They should turn and carry differently. Write one sentence each.
8. Change board graphic and a riding style in My Surfer. The next wave should show that board and that body style.
9. End the session. Personal bests should show. Force-quit and relaunch: bests remain, career progress if any old save existed is unchanged.
10. Twenty minutes: heat, hitches, audio, haptics. Graphics Lab → Play report if a later build includes PR #62. This beta does not.

## Explicitly not this release

- Merge to `production`.
- Public App Store.
- More than the four approval maneuvers, and those four only after Jack says the direction is right.
- Drone camera, pacing default-on, surf-style unlock economy.
- New breaks beyond Lower Trestles.
- Logo lockup. Current mark is provisional.
