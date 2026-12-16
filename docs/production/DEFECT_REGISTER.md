# Defect and completion register

2026-12-14. Older rows stay in `game/qa/POLISH-LOG.md` (D001–D036). This file is the current production list. Status words match that log. Evidence categories are never mixed: automated, simulator, device, human approval.

## Open or in progress

| ID | Area | Defect | Status | Evidence | Next |
| --- | --- | --- | --- | --- | --- |
| D044 | Animation | layback f323 front thigh protrudes behind torso in compressed pose | open | Linux software diagnostic: `docs/production/approval/waist-review/layback-parts-debug.png` and `maneuvers-before-after.png`; joint notes in `waist-review/README.md` | Revisit front-thigh pose without compromising the layback; re-render and seek owner review |
| D037 | Product | Free-surf beta (four doors, progression paused, Lower Trestles as the offered break) was only on PR #74. rc menus were still the full game. Free movement already composed Trestles waves, so the ride and the menu disagreed | fixing on `cursor/trestles-beta-2ec8` | `ScopeTests` expect `surfBreak(playable: [newport, lower_trestles]) == lower_trestles`. Node product-scope test passed 2026-12-14. App UI test not run (no Xcode) | ios-native compile. Then Jack on device |
| D038 | Waves | Barrels read as sudden. Rules could hold a tube while the drawn lip had not pitched (PR #63 note, Jack on build 5). Anticipation adds a forming look before the throw and an entry window so the pull-in is not early | fixing on the beta branch (`game-2.2.0`) | `BarrelFlow` is read-only except the pull-in gate in `FreeSim.balPull`. Full SurfCore result is in `PLAYTEST_REPORT.md` | Phone: does the lip show before the barrel camera and before the rules say tubed |
| D039 | Animation | PR #77 and PR #76 both own the board frame (`lastBoard`, and maneuver offset vs `mechBoardFrame`) | fixed on the approval branch only; **not merged** | Code order in `RideScene.frame` on `cursor/maneuver-approval-2ec8`. Films if rendered | Jack's visual approval. Do not mass-produce clips |
| D040 | Feel | No recorded play of free movement (rc `afe238d` / TestFlight build 8) in the repo. Compilation of that SHA is not a feel result | open | ios-native 48912943885 success; TestFlight upload run 8 success | Jack's checklist |
| D041 | Camera | Chase, maneuver cam, barrel cam, and the unmerged drone cam (#50) all move `RideScene` camera. Anticipation adds approach and clearance correction. Priority is not proven when they overlap | open | Barrel path on rc forces barrel shot when rules tube or drawn cover. Drone PR claims it yields. Not re-tested together | One camera review after the beta. Do not merge #50 into the same PR as anticipation |
| D042 | Controls | Stance and wave direction must not invert the thumb. Code maps regular/goofy in `ThumbInput` / rig toe-side. Not re-verified against a device this cycle | open | Existing tests on rc. No new device log | First item on the phone checklist: regular and goofy, left and right |
| D043 | Boards | Class multipliers exist in `data/board_classes.json`. Board mechanics derive bank limit and rail rate from them. Whether they feel different is untested by a person | open | `BoardMechanicsTests.testBoardClassesDiffer` (automated pose, not feel) | Phone: shortboard, fish, longboard on the same Trestles seed |
| D027 | Scoring | Barrel banked popup and move line can disagree by a tenth | open | POLISH-LOG, still open | Leave until a scoring pass |
| D028 | Capture | Ride tapes spend a long time trimming before the barrel | open | POLISH-LOG | Capture tooling, not the beta |
| D029 | Menus | World Tour coach can cover the next card. Hidden while career is paused | open | POLISH-LOG | Only when `-fullGame YES` |
| D033 | Economy | POLISH-LOG still says idle rides pay XP. Later rc commits say hands-off pays nothing (#49, #58) | needs a re-read | Those PRs are in `afe238d` | Confirm on a full-game save; beta scope does not pay XP |
| D034 | Career HUD | Challenge banner covers the surfer | open | POLISH-LOG | Full game only |
| D035 | Takeoff | "Next wave" coach lingers into the ride | open | POLISH-LOG | Phone |

## Completion against the beta brief

| Piece | State |
| --- | --- |
| One playable break, Lower Trestles, 8–12 ft open faces | Waves on rc via free movement. Menu names the break only on the beta branch |
| Repeatable varied waves (rights long wall, lefts shorter, hollow variants in `wave_design.json`) | Data on rc. Not judged by a person this cycle |
| Section telegraph before a barrel | Anticipation on the beta branch. Not filmed on a phone |
| One-thumb controls, brake, pump, assisted turns | On rc, default on. Not re-tuned this cycle |
| Board classes feel different | Data and mechanics math. Feel not judged |
| Equipped board graphic and riding style in the ride | Beta branch (`RideView.board`, `ridingStyle`) |
| Fast next wave, session stats, personal bests | Beta branch |
| No shop, career, or coming-soon doors in the beta menu | `buildFreeSurf` is four doors. Conditions chevron opens the picker; with extra breaks off the list is the one surf break |
| Performance maneuvers a player can read | Four clips on the approval branch only. Not in the playable beta until approved and loaded by the app |
| Logo / emblem | Not approved. Do not treat current branding as final |

## Superseded, do not revive

Doheny, manual balance, abstract Flow (decisions brief). PRs #1 #2 #3 #6 as merge targets. The browser prototype on `main` is not the game.
