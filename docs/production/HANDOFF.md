# Handoff — 2026-12-14

How to run the app on a Mac is still `HANDOFF.md` at the repo root (XcodeGen, scheme SURF.EXE, team 3V8DT3XBH6). This file is the production state for the next thread. `briefs/decisions-brief.md` wins on any conflict with this note.

## Branch to pull

`integration/rc` is the release candidate. The candidate that adds the Lower Trestles free-surf product, board mechanics, and barrel anticipation is `cursor/trestles-beta-2ec8` (PR against `integration/rc`). Do not push `release/testflight` and do not merge `production`.

Launch arguments that matter on the beta branch:

- `-fullGame YES` — career, shop, XP, coins, every break the full game already has.
- `-freeMovement NO` — build 7 Newport waves.
- `-boardMechanics NO` — rider pose from before the rail-bank pass.
- `-freshProfile YES`, `-skipIntro YES` — as in the root handoff.

## What a player gets if the beta PR merges

Play Now, My Quiver, My Surfer, Settings. Career, contests, XP, attributes, currency, packs, shop, and extra breaks stay in the code and the save, switched off by `data/product_scope.json`. Every board class, design, wearable, and riding style is granted with source `beta`. The equipped board graphic and riding style are what the ride draws. Personal bests are per break in front-end prefs, not in the progression save.

Lower Trestles is `playBreak`. `data/breaks.json` marks it `playable`. `ProductScope.surfBreak` returns it. With free movement on (the default), `GameScene.designedRide` composes a Trestles wave for every ride. Newport stays in the data for regression and is listed in `hiddenBreaks`.

## Rules version

`data/free.json` `gameRulesVersion` is `game-2.2.0` on the beta branch (entry window: a barrel pull-in starts only within `entryReachMm` of the mouth and `entryLineHQ10` of the barrel line). `rulesVersion` stays `free-0.15.0`. Reference fixture replays are the JS rules with game options off. If `FixtureTests` fails, the entry window leaked into the reference path and must be fixed, not the fixtures weakened.

## Maneuvers

PR #77 stays unmerged. The reconciled branch is `cursor/maneuver-approval-2ec8`, based on the beta branch. `RideScene.frame` builds the deck with `mechBoardFrame()` when board mechanics are live, then applies `maneuverBoard`. There is one `lastBoard`. Clips are not loaded by the app target; films load `art/production/anim/maneuvers.json` in `ManeuverFilmTests`. Jack has to approve the four moves before any of that merges and before more moves are authored.

## Evidence still missing

Linux package tests from this thread (see `PLAYTEST_REPORT.md` once the run is recorded). ios-native on the beta PR (Mac compile and unit tests; UI tests only if the PR is labelled `ui-tests`). No iPhone session. No human feel verdict.

## Next thread

1. Read the PR CI. If `FixtureTests` or `BarrelFlowTests` fail, fix the cause in the rules or the presentation, and do not delete assertions.
2. Do not merge the maneuver branch.
3. Rebase `qa/gameplay-lab` (PR #66) onto the beta once it is on rc, and run the smoke matrix. Full `LAB=1` is evidence, not a gate.
4. Leave drone camera (#50) and pacing (#45) until the barrel camera on this branch has been looked at. Both edit `RideScene` camera code.
