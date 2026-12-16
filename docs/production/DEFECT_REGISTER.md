# Defect and completion register

2026-12-16. Older rows stay in `game/qa/POLISH-LOG.md` (D001–D036). This file is the current production list. Status words match that log. Evidence categories are never mixed: automated, simulator, device, human approval.

## Fixed this cycle

- D037 (beta menu only on PR #74) and D038 (barrels appear suddenly): fixed in rc by the PR #78 merge (`4bc1b03`). D038 still wants a phone check that the lip shows before the barrel camera.

## Open or in progress

| ID | Area | Defect | Status | Evidence | Next |
| --- | --- | --- | --- | --- | --- |
| D044 | Animation | Layback (`fs_layback_snap`) f323: the front thigh draws up behind the torso in compression | in progress (#86, draft, on the maneuver branch only) | Automated: front hip-to-spine 63.6° → 89.0° at f323, ≥ 80° through compression (`testLaybackFrontHipOpensUnderTorso`). Linux render: the thigh still reads as standing up beside the torso in the close-up | Jack's look at the before/after sheet. Then a screen-space check, not only the joint angle |
| D045 | Barrels | First-time, casual and still-thumb players are thrown in every longer barrel: the updraft lifts a resting thumb into the roof before the mouth (600 ms grace) | proposal (#85, draft) | Automated lab: held-out seeds 0/2 made, 2 thrown; with `trimQ10` 600, 2/2 made. Ripper and barrel-specialist unchanged | Jack decides; then a phone session |
| D046 | Animation | Power carve: the upward drive is hard to read at chase scale, and the capture runs into the foam | open (not started) | Brief, 2026-12-16 | Pose and capture timing on the maneuver branch |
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
| One playable break, Lower Trestles, 8–12 ft open faces | On rc: free-movement waves and a menu that names the break (#78). Not judged by a person |
| Repeatable varied waves (rights long wall, lefts shorter, hollow variants in `wave_design.json`) | Data on rc. Not judged by a person this cycle |
| Section telegraph before a barrel | On rc (#78). Not filmed on a phone |
| One-thumb controls, brake, pump, assisted turns | On rc, default on. Not re-tuned this cycle |
| Board classes feel different | Data and mechanics math. Feel not judged |
| Equipped board graphic and riding style in the ride | On rc (#78, `RideView.board`, `ridingStyle`) |
| Fast next wave, session stats, personal bests | On rc (#78) |
| No shop, career, or coming-soon doors in the beta menu | `buildFreeSurf` is four doors. Conditions chevron opens the picker; with extra breaks off the list is the one surf break |
| Performance maneuvers a player can read | Four clips on #79/#81/#82 only; #81 loads them in rides. Not on rc until Jack approves the moves |
| Logo / emblem | Not approved. Do not treat current branding as final |

## Superseded, do not revive

Doheny, manual balance, abstract Flow (decisions brief). PRs #1 #2 #3 #6 as merge targets. The browser prototype on `main` is not the game.
