# SURF.EXE production status

Updated 2026-12-16. Facts below were read from the repo and GitHub Actions. Evidence types are kept apart: automated (tests, lab bots), Linux render, simulator, device, human.

Release candidate: `integration/rc` at `2148464`. `main` is the old browser prototype. `production` is `73f69ba` (December 6 snapshot); do not merge into it.

## What `integration/rc` is

| Commit | What it is |
| --- | --- |
| `4bc1b03` | PR #78 merged (Jack approved 2026-12-15): Lower Trestles free-surf beta, four-door menu, board mechanics, barrel anticipation, `gameRulesVersion` `game-2.2.0` |
| `8e9b14e` | App icon: the board (Jack's pick, 2026-12-15), drawn by `tools/art/icon/make-icon.py` |
| `2148464` | `BarrelScreenshotUITests` shoots the old tell overlay with `-freeMovement NO` (#78 turned the overlay off under free movement, Jack 2026-12-12) |

ios-native on `2148464` (push, with simulator UI tests): [49618899098](https://github.com/Pelogical/surf-game/actions/runs/49618899098) success, all 28 UI tests.

## Latest build uploaded

- TestFlight 0.1.0 (9) from `release/testflight` at `2148464`, testflight run [49631816539](https://github.com/Pelogical/surf-game/actions/runs/49631816539), 2026-12-15, uploaded at Jack's request. Internal testers only. The export warned that uploads need the iOS 27 SDK from April 2027.
- No play verdict on build 9 is recorded in the repo yet.

## Open work (none of it on rc)

| PR | Branch | Contents | State | Evidence |
| --- | --- | --- | --- | --- |
| #79 | `cursor/maneuver-approval-2ec8` | Four maneuver clips (approval package) | Draft. Carries rc `2148464`. **Blocked on Jack's approval of the four moves** | Linux tests green; ios cancelled for Mac capacity, re-run requested |
| #81 | `cursor/gameplay-closure-2ec8` | Contextual maneuvers, power carve capped below the lip, sustained turn; app loads the clips (`-maneuverClips`, default on) | Stacked on #79. #83 merged into it 2026-12-16 | Linux tests and ios green on `c786460` |
| #82 | `codex/maneuver-review-a1` | Refined clips, draw-order fix, pixel checks | Draft, stacked on #81 | Linux tests green; ios re-run requested |
| #84 | `claude/maneuver-clips-rules-proof` → #81 | Test: clips leave every rules event (tick, type, points) unchanged | Open | Linux tests and ios green |
| #85 | `claude/barrel-beginner-trim` → rc | Proposal: a resting thumb holds the barrel line (`trimQ10` 300 → 600, `game-2.3.0`) | Draft. **Not for merge without Jack** | Automated lab only |
| #86 | `claude/d044-layback-front-hip` → #82 | Layback front hip opened in compression (D044, partial) | Draft | Automated + Linux render; not visually solved |

Lab verdicts (automated lab only, #83): sustained turn on, air rotation off, barrel drag off. No rules version changed by them.

## Hard rules for this cycle (Jack, 2026-12-16)

No merges to `production`, no TestFlight or App Store upload without Jack, no distribution workflow, no ads, purchases, paid services or new dependencies, `macos-15` arm runners only. #79 and #82 content stays off rc until Jack approves the four moves. Controls stay exactly as they are. Rendering never writes the simulation. Rule changes bump `gameRulesVersion` and fixtures in the open.
