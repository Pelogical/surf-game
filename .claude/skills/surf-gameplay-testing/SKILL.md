---
name: surf-gameplay-testing
description: Gameplay testing and QA for SURF.EXE from a cloud thread. Use when proving a gameplay change works (Linux Swift tests, scenario harness, bots, deterministic replays, simulator capture tapes, CI screenshots and videos, journey tests, defect logging, or before/after comparisons).
---

# Gameplay testing from the cloud

Cloud threads have no Mac, no Swift toolchain and no simulator locally. All native evidence comes from GitHub
Actions on `Pelogical/surf-game` (public repo: hosted runners are free). QA owner for the integrated build: thread
"Polish integrated SURF.EXE via simulator journeys" (defect log `game/qa/POLISH-LOG.md`).

## The toolbox

| Need | How | Time |
| --- | --- | --- |
| SurfCore / SurfRide unit tests, tables, frames (Linux) | `gh api -X POST repos/Pelogical/surf-game/actions/workflows/swift-core.yml/dispatches -f ref=BRANCH` | ~2 min |
| SurfMeta (career, economy) | `surf-meta.yml` | ~2 min |
| Compile + unit tests + UI tests on iOS simulator | `ios-native.yml` (PRs touching game/data/art; add `ui-tests` label for UI tests) | ~20 min, shared slow queue |
| Ride motion clips from scripted tapes | `ios-capture.yml` (dispatch with inputs tapes/screens; `wave_life=off|on|both`) | ~20 min |
| Screens/videos without artifact download | published to orphan branches `qa/screens/<branch-dashes>`, `qa/screens/pr-N` (`attachments/ui/manifest.json`) | `git fetch origin qa/screens/X && git switch --detach FETCH_HEAD` |
| Frames from Linux snapshot tests | `python3 tools/ride-snapshots/pull.py <run-id> <dir> [scale]` | after swift-core |
| Scenario harness (hands-off, beginner, lateral, pump, spam...) | `SurfCore/Scenarios.swift` + ScenarioTests; report between SCENARIO-REPORT-BEGIN/END in the swift-core log | ~2 min |
| Bots across boards x sizes | `SurfCoreTests/RideBots.swift` (DRV| / DRVSIZE| lines) | ~2 min |
| JS reference / fixtures | `npm test`, `npm run validate-data`, `node tools/make-free-fixtures.mjs`, `node tools/wavedesign/validate.mjs` | local |

CI artifacts cannot be downloaded from cloud sessions (blob host blocked): read `qa/screens/*` branches and job logs
(`gh api repos/Pelogical/surf-game/actions/jobs/JOB/logs`).

## Method

1. **Write the claim first** ("hands-off rider survives the standard wave but earns < 1.0"). Pick the scenario and
   metric that would falsify it.
2. **Same inputs before and after.** Use identical seeds, curated wave ids, board class, stance, attributes and input
   tapes on `integration/rc` and on the branch; link both `qa/screens/...` branches in the PR.
3. **Quantify** (velocity consistency, pocket offset, pump recognition time, momentum gain/decay, recovery time,
   unintended wipeouts, ride duration, maneuver opportunities, score spread, camera clipping frames, frame time) and
   **watch** the clips at normal speed, plus slowed copies for analysis.
4. **Report in four separate categories**: automated tests, mocked interface tests, browser tests, device tests.
   Never merge them; never claim device feel or performance from the simulator.
5. **Log defects** in `game/qa/POLISH-LOG.md` (next D-number, owner thread, evidence link) and route them to the owner
   by message instead of patching another owner's hot file.

## CI etiquette

- A new push cancels the running iOS job on that branch: batch pushes. Root `*.md` and `.claude/**` changes do not
  trigger Mac CI.
- Push scratch frames to a no-PR branch (e.g. `gameplay/snapshots`) so you don't cancel a PR's iOS run.
- `push` with a path filter may not trigger on a brand-new branch: dispatch instead.
- Capture tapes must be rebuilt (`node tools/capture/make-tapes.mjs`) when free fixtures change.

## Common mistakes

- Treating green bots as proof of fun; tuning bots instead of the game.
- Comparing clips recorded on different seeds or boards.
- Forgetting the five board classes and both stances/directions.
- Declaring done from stills; animation must be judged in motion.

## Field notes

- 2026-12-09: `-skipTakeoff YES` for no-touch tests; QA launch hooks `-qaProfile/-qaReset/-qaRides N/-qaScore`.
- 2026-12-10: films without a Mac: `PLAYTEST_FILM=/dir swift test --filter PlaytestFilmTests` writes RideScene frames
  and state per frame; `tools/playtest-film/compose.py DIR OUT.mp4` adds the thumb panel. Local Swift: `sudo -n dockerd &`,
  `docker run --rm -v $PWD:/w -w /w swift:6.0 swift test --package-path game/SurfCore` (full suite about 14 min; delete
  `.build` after changing a public initializer or the link fails).
- 2026-12-10: a passing bot suite hid three founder-reported defects. Reproduce owner reports through `PhoneThumb`
  and sweep the gesture (push, height, flick speed) before touching physics; log the `fell` reason.
- 2026-12-10: `RidingZoneTests` prints `ZONE|` rows (distance ahead by wave size and thumb script, zone on/off); `tools/playtest-film/measure.py DIR...` measures filmed clips, including whether the breaking section is in the rendered frame.
- 2026-12-10: Founder reports (game/App/Playtest, SurfCore PlaytestReport): in internal builds Jack shakes the phone
  (or holds two fingers on a menu) and shares surfexe-report-<id>.zip. `python3 tools/founder-report/report.py summary
  ZIP` reads it; `fixture ZIP --outcome-not fall_lip ...` makes a SurfCore regression test (Tests/SurfCoreTests/Reports,
  run by PlaytestReportTests); `tape ZIP` makes a capture tape that films the reported wave on the reported options.
  A report embeds the whole WaveRecord and every FreeOptions field (by reflection): a new option is recorded for free but
  must be added to `PlaytestReport.Options.freeOptions()` to replay, or the fixture test fails on it.
