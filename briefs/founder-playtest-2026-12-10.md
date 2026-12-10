# Founder playtest 2026-12-10: braking, the pocket and assisted top turns

Jack played TestFlight 0.1.0 (5) on his iPhone and reported that the surfing has no relationship with the breaking
wave, feels too manual, and wipes out on top turns near the lip. This is the record of what was reproduced, what
caused each issue, what changed, and what is still open. Branch `gameplay/assisted-top-turn`.

## The build

TestFlight 0.1.0 (5) was uploaded from `integration/rc` d1f9f87 (rules `game-1.1.0`). Nothing has merged into
`integration/rc` since, so none of the reported issues was already fixed there. Open PRs 45 (pacing), 50 (drone
camera), 56 (pump bank), 57 (Surf Style) and 59 (lesson gestures) do not touch them.

## Reproduction (phone input, before any physics change)

`ThumbGesture` (SurfCore) is the phone's thumb reader, moved out of the app so Linux tests feed it touch points in
view points once per 60 Hz tick, exactly as `GameScene` does. `PlaytestReproTests` prints `PLAYTEST|` rows.

| Report | Reproduced on build 5 rules | Cause |
| --- | --- | --- |
| Holding backward never slows me | Thumb pulled 90 pt down for 30 s rides exactly like a thumb held still: 8.4-10.3 m ahead of the white water, tick for tick | **Input.** No brake existed. Vertical thumb travel was only read for the up flick. The pocket drive never saw an intention to slow. |
| Not pressing, I drift forward and never see the lip | Thumb resting: the drive holds 8.4-10.3 m ahead for the whole wave. Thumb lifted: trims 6-9 s, then the foam takes it at 11-19 s | **Physics + camera.** The drive's resting position is 8.4-10.3 m ahead; the chase camera sits about 6.5 m x size behind the board, so the breaking section is behind the lens until the gap is under about 6.5 m. The rules' white water and the drawn white water are the same place (`Xb = foam + LP`): geometry agrees. |
| A right flick near the top wipes out though I am on the wave | 46 of 188 right flicks (3 waves x 5 push strengths x 7 heights x 2 flick speeds) end `fall_lip`, reason "started the turn too late and went over the top", every one from a flick at hQ10 857 or higher | **Physics threshold vs the drawing.** A top turn climbs a fixed reach (check 1.4 m, snap 2.0 m, hack 2.6 m of face) from wherever it starts. Started above about 850 it passes the fall line at hQ10 1085. The lip is drawn at 1024, and the renderer clamps the board to the face (`s = max(0, 1 - hF/65536)`), so the surfer is still drawn on the lip while the rules have him 6 % of the face past it. Crest boundary 1085 (rules) vs 1024 (drawn). Not heading, not prediction. |

## What changed

All of it is game rules only (pocket drive on); the reference rules, JS goldens and capture tapes replay unchanged.
`gameRulesVersion` game-1.2.0.

1. **The brake** (`data/free.json` `input.brakeDeadPt/brakeRangePt`, `stall`). Pulling the thumb down (toward the
   bottom of the screen, back toward the pocket) past 22 pt is the brake, linear to full at 70 pt more. `FreeInput.brake`
   0-127. The pocket drive respects it: its lead shrinks to the stall lead, its forward push fades, the wave's push is
   cut and a stall drag slows the board. The stall fades out above the stall lead, so the board parks about 3.7 m ahead
   of the white water instead of being fed to it; under a throwing lip the stall lead is the barrel's own pull-in depth.
   Braking while covered counts as choosing the barrel. The body sits low, weight back, trailing hand in the face.
   Release and the drive carries the board back out.
2. **Assisted top turn** (`assistedTurn`). A right flick while climbing is "top turn here", not "reverse now":
   - *Intent*: the flick is judged from the line the board was on when the flick began (the thumb steers the nose down
     during the 4-6 ticks a flick takes; that used to turn an intended top turn into a cutback). A quick thumb reversal
     of 75 or more while climbing above hQ10 880 is the same intent without a flick.
   - *Setup*: below the height where the loadout's turn would peak at the lip, the board keeps its line up the face
     (steering paused, body compressing) and commits when it gets there, when the climb stalls, or after 40 ticks.
   - *Execution*: the reach is capped so the peak never passes hQ10 990. A turn started high is a tighter turn at the
     lip, never a fall. Crest sweep: 46/188 falls manual, 0/188 assisted.
   - *Recovery and exit*: unchanged regather, boost down the face, then steering is the player's again.
   - *Power* (`trPower`, presentation only): carried speed, approach steepness, how close to the lip it hits.
3. **Camera and time** (`data/maneuver_camera.json`, `SurfRide/ManeuverCam.swift`). Through the swing the camera moves
   in, drops toward the water and swings shoreward looking up at the surfer, then eases back. Game time dips in the
   middle of the swing only (sine bump from 20 % to 85 % of the swing): x0.82 for a weak turn down to x0.42 for a
   powerful one. The rules still step one tick per thumb sample, so input, board, wave, spray and camera stay in step;
   audio is not pitch-shifted yet. Setup and recovery run at full speed. Spray, haptic and punch take the turn's power
   through `FeelDirector`.
4. **Pocket in frame.** Far ahead of the white water the chase camera eases back (at most 3.5 units x size) so the
   breaking section stays at the edge of frame.

## A/B on the phone

Graphics Lab (three-finger long press): "Assisted top turns (off = build 5)", "Thumb down = brake", "Turn camera and
slow-mo", "Keep the pocket in frame". Each from the next ride. Launch args `-assistedTurns NO` etc.

## Architecture: maneuver phases

| Phase | Where it lives now |
| --- | --- |
| Manual approach | `FreeSim.physics` (thumb steering) |
| Intent detection | `step`: flick (with `upT` memory) or reversal (`revLo`) |
| Assisted setup | `st.setupT/setupH`, event `turn_setup` |
| Committed execution | `startTrick` + `moveStep` swing, reach capped, `trPower` |
| Impact | `trick_hit` at mid swing (spray, haptic, slowdown peak) |
| Recovery | regather (`trT > trSwing`), body extends |
| Exit | boost down the face (`driveT`) |
| Manual control restoration | `takeoverSteer` during the boost, full after |

The phases are data on `FreeState`, so the body (`RideAdapter.maneuverBody`), camera (`ManeuverCam`) and feel read one
source. Extending to other maneuvers means giving each an intent test, a setup target and a cap: bottom turn (setup =
drop to the trough), cutback (setup = run to the shoulder), air (the existing `airWait` is already a setup), floater,
barrel entry (setup = stall to the pull-in depth, which the brake now does by hand).

Surf Style (PR 57): the equipped top-turn animation should pick the expression inside these phases. The rules keep one
fair trajectory per tier; a variant (snap, vertical snap, layback, fins-free hack, rail carve) supplies pose keys per
phase and may change swing time within a fair band. Not wired yet.

## Not done / open

- **Nothing here has been played on a phone.** Every clip is the native Swift rules and renderer on Linux, driven by
  scripted touch points through the phone's thumb reader. Feel, thumb comfort of the pull-down brake and the slowdown
  need Jack's hands.
- The thumb-resting position is unchanged (8.4-10.3 m); the pocket is brought into frame by the camera and reached
  with the brake. Shortening the drive's lead is the alternative if this still feels detached.
- Braking oscillates once (2.2 m/s, then 8 m/s catching up) before it settles; wants smoothing.
- The top-turn body is the existing compress/whip/regather with a deeper setup crouch: no new animation variants.
- Audio during the slowdown is not slowed. The barrel camera's known framing issues are untouched.
- Break-specific ride lengths and progression (brief section 7) are not in this branch.
