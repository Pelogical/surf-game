# Decisions for this production cycle

2026-12-14. Owner decisions stay in `briefs/decisions-brief.md` (sections 0, 0a, 0b win). This file records choices made while integrating, so the next thread can reverse them. None of these are Jack's approval of look or feel.

## Followed

- Release candidate is `integration/rc`, not `main` and not `production`.
- Immediate product is the Lower Trestles free-surf beta from Jack's 2026-12-11 direction (PR #74): four doors, progression paused by flags, content kept, everything usable in beta.
- PR #77 is not merged. No further maneuver clips.
- No TestFlight push, no App Store upload, no paid service, no ads, no real-money code.
- Rendering and animation do not write `FreeSim`. The barrel entry window does change default play, so `gameRulesVersion` is `game-2.2.0` (already in the anticipation commit). Reference `rulesVersion` is unchanged.

## Made here

1. **Cherry-pick onto current rc instead of merging the old PR heads.** `gameplay/free-movement` and `integration/rc` `afe238d` are the same tree (the PR #75 squash). PR #74's merge-base is `83f1378` (one commit before that squash). Cherry-picking #74, #76, and the two `barrel/anticipation` commits onto `afe238d` is the same delta as rebasing those branches. PR #76's GitHub base is still `gameplay/free-movement`; retargeting that PR would show the free-movement history again. A new branch avoids that.

2. **Board mechanics are in the beta candidate, default on**, matching PR #76 (`-boardMechanics NO` is the previous pose). They are presentation-only and tested. They are not a visual approval of the four performance clips. If Jack dislikes the lean, the switch turns it off without a rules change.

3. **Barrel anticipation is in the beta candidate.** Jack's repeated complaint is that barrels appear at once. The branch already separates a read-only phase (`BarrelFlow`: forming, approach, entry, deep, exit, missed) and a forming wave look from the rules, and it delays the assisted pull-in until the rider is near the mouth and the line. That pull-in change is a rules change (`game-2.2.0`). It is included because leaving the telegraph on a side branch keeps the beta showing the sudden barrel.

4. **Maneuver offset is applied after the board-on-the-face frame** on the approval branch only. PR #77 named the `lastBoard` clash. The beta `RideScene` keeps a non-optional `lastBoard` from board mechanics. The approval branch does not declare a second optional `lastBoard`. `maneuverBoard(mechBoardFrame())` runs, then `buildPose`. Playback state resets with the rider so a new wave does not inherit a fading clip.

5. **These open PRs are not in the candidate:** #45 pacing (flag off, draft, "build after next"), #50 drone camera (draft, another camera layer on `RideScene`), #57 surf-style library (not wired into the app; overlaps the maneuver work), #62 perf recorder (useful, stale base `d1f9f87`), #66 gameplay lab (test-only, base is the pre-squash assisted-top-turn branch). Order is in `PR_DEPENDENCIES.md`.

6. **PRs #1, #2, #3, #6 are left open and not updated.** They target `production` or `beta/testflight-ready`. That work is already on `integration/rc` in later form. Merging them would move `production`.

7. **PR #63 is treated as already integrated** via the free-movement merge (`tubePitch`, `BarrelShot` are on rc). The open PR still targets `gameplay/barrel-assist`. Closing it is Jack's or the integrator's call; this cycle did not close it.

8. **ios-native is allowed once** on the beta PR (compile and unit tests). UI tests are not labelled, so the simulator UI suite does not run. gpu-bench, ios-capture, and testflight workflows are not triggered (they are branch- or dispatch-gated).

## Automated control lab follow-up (2026-12-14)

A paired Lower Trestles run is recorded in `PLAYTEST_REPORT.md` and `control-lab-results.jsonl`. Air rotation and barrel drag stay off: neither clearly won on held-out seeds. Sustained turn remains on provisionally, but the gate is **not closed**: the profiles did not produce a power carve, and no casual or first-time profile launched an air. No rules defaults or version stamps were changed. This is automated lab evidence, not human or device validation.

## Targeted automated gesture exposure (2026-12-15)

The follow-up in `PLAYTEST_REPORT.md` exercises held turns, continuous pumps, and up-swipes with incidental drift through `ThumbGesture`, with tuning and held-out seeds, both stances and both Trestles directions. Sustained turn remains provisionally on: all 72 held exposures converted to power carves, while the paired 72 pumping exposures had equal pump counts and no power carves. Air rotation stays off: all 48 controlled incidental-drift exposures applied extra spin when enabled, and landings did not improve. Barrel drag stays off. These are automated-lab results, not human or device testing, and the deliberate scripts are not population accident-rate estimates. No flag default or game-rules version changed.
