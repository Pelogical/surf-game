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
- The thumb-resting position: done in the follow-up below (riding zone).
- Braking oscillates once (2.2 m/s, then 8 m/s catching up) before it settles; wants smoothing.
- The top-turn body is the existing compress/whip/regather with a deeper setup crouch: no new animation variants.
- Audio during the slowdown is not slowed. The barrel camera's known framing issues are untouched.
- Break-specific ride lengths and progression (brief section 7) are not in this branch.

---

# Follow-up: pocket and wave relationship (Jack, 2026-12-10 15:44Z)

Brief: the surfer is carried along near the pocket instead of running ahead of it; no clamps or rubber-banding; the
shoulder's push fades so the breaking section catches up; pumping makes maneuver energy rather than distance; stalling
is a satisfying way to reposition. Reference for neutral: Jack's screenshot, a frame of the earlier hold-back clip with
the board 6.2-6.3 m ahead of the white water on the 6 ft wave (lip at the left fifth of the frame, surfer mid-face,
open face ahead).

## What the coordinates said

- Rules: `gap = st.s - st.foam` (mm down the line). Renderer: the chase camera sits behind the board and its lens
  covers about 6.5 m x wave size behind it, so the white water is drawn only when the gap is inside that.
- Build 5 held the board `pocketDrive.leadMmByWaveMm` (6.5-9 m) ahead and the wave's own push added about 1.5 m:
  resting gaps of 8.0 m (4 ft), 8.5 m (6 ft), 9.0 m (8 ft), 10.0 m (12 ft). Breaking section in frame: 0 % of frames.
- Every ride started 10 m ahead (the wave file's start) and pumping or carving added 0.5-0.9 m more; at 12 ft a
  turning rider sat on the 11 m hard limit 12-15 % of the ride.

## What changed (`data/free.json` `ridingZone`, `FreeOptions.ridingZone`, gameRulesVersion game-1.3.0)

1. **Neutral position.** The drive's lead is 4.2 m (4 ft) to 5.8 m (12 ft). Resting gaps: 5.7 / 6.1 / 6.4 / 7.1 m at
   4 / 6 / 8 / 12 ft. At 6 ft that is the screenshot's 6.2 m.
2. **The shoulder.** The wave's push fades with distance past the lead (`shoulderPushQ10ByAheadMm`: full to 1 m past,
   half at 3.5 m, a fifth at 6.5 m), and the drive's far brake starts 0.8 m past the lead. Nothing clamps the position:
   the 11 m limit is still there and is no longer reached (0 % in every row of the table).
3. **Pumping.** A stroke's drive is speed inside the zone. Past the lead its speed share fades (72 % at 0.6 m, 22 % at
   2.5 m) and the rest goes into the momentum reserve x 1.5. The reserve already feeds turn keep, drive out and tier;
   it now also adds to an assisted turn's power (`powerMomQ10`), which drives spray, camera and slowdown.
4. **Start.** A ride begins at most 2.5 m past the lead instead of 10 m ahead, so the first second is not a brake.
5. **Stall.** Retuned for the closer neutral (`minLeadMm` 2000, `softMm` 1000): holding back parks about 3 m ahead.
6. **Unearned trim points.** With the board nearer the pocket, a longboard resting its thumb earned a cross step.
   `trick_scoring.json trimPocketAssistedMm` 4500 -> 3100: trim moves under the drive need the board stalled into the
   pocket (which is what a noseride is).

A/B: Graphics Lab "Ride near the pocket (off = build 5)" or `-ridingZone NO`.

## Measurements

`RidingZoneTests` (phone thumb reader, WaveGen Newport seed 4242) prints `ZONE|` rows; `tools/playtest-film/measure.py`
reads the filmed clips (distance and speed from the rules, visibility from the rendered pixels).

Filmed clips, 6 ft left unless noted (distance ahead of the white water: mean (10th-90th percentile); board speed;
share of frames with the breaking section in the rendered frame; energy reserve at the end):

| Scenario | Build 5 spacing | Riding zone |
| --- | --- | --- |
| Relaxed neutral trim (thumb resting) | 8.8 m (8.7-9.2), 6.5 m/s, in frame 0 %, energy 26 % | 6.4 m (6.3-6.6), 6.6 m/s, in frame 92 %, energy 26 % |
| Sustained pumping, 22 strokes | 9.5 m (9.0-9.6), 6.6 m/s, in frame 0 %, energy 82 % | 6.8 m (6.6-6.9), 6.7 m/s, in frame 96 %, energy 93 % |
| Holding back (stall), then release | 8.8 m (8.7-8.8), 6.6 m/s, in frame 0 %, energy 24 % | 4.0 m (2.6-6.8), 6.6 m/s, in frame 95 %, energy 27 % |
| Carving run, then relax (return) | 7.4 m (5.8-9.5), 6.5 m/s, in frame 41 %, energy 22 % | 5.2 m (3.9-7.0), 6.6 m/s, in frame 95 %, energy 23 % |
| Pump 8 strokes, then top turn | 9.0 m (7.9-9.7), 7.1 m/s, in frame 9 %, energy 57 % | 6.5 m (5.6-7.1), 7.1 m/s, in frame 95 %, energy 76 % |
| Assisted top turn at two thirds | - | 6.3 m (5.1-7.1), 7.3 m/s, in frame 93 %, energy 34 % |
| Three consecutive top turns | - | 6.2 m (4.2-7.4), 7.8 m/s, in frame 96 %, energy 42 % |
| Stall into the barrel (tube_lab wave) | - | 7.9 m (3.1-11.0), 7.5 m/s, in frame 70 %, energy 37 % |
| 4 ft: trim, turn, stall | - | 4.9 m (2.4-6.4), 7.0 m/s, in frame 87 %, energy 21 % |
| 12 ft: trim, turn, stall | - | 6.1 m (2.6-7.9), 7.0 m/s, in frame 83 %, energy 27 % |

The pumped turn's power went from 0.56 (build 5 spacing) to 0.86 with the same thumb: the strokes were banked as
energy instead of distance. The visibility measure looks for white water behind the board on a left; it is not
meaningful for the mirrored right-wave clips. On the barrel wave the older near/far band still rules ahead of the
hollow section, which is why that clip's distance and visibility are lower.

Input responsiveness is unchanged by this work: the rules step once per thumb sample at 60 Hz, the brake reaches full
weight in about 12 ticks (0.2 s) and releases in about 17, and during the turn slowdown the thumb is still sampled
every rendered frame.

## Not done / open (follow-up)

- Not played on a phone. The neutral spacing matches the screenshot in the Linux render of the same renderer.
- After a run of carves that ends low in the trough, a resting thumb sits 2-3 m ahead and drifts back out slowly
  (the trough has little push). It never reached the foam in the tests, but it may read as "stuck deep".
- Ahead of a hollow section the drive still hands over to the older near/far band (5-8 m) the barrel lines were built
  on, so the spacing there is the old one.
- Peel speed is not adapted to the rider (the wave does not speed up or slow down for the surfer); the zone is made
  entirely from push, brake and start position.
- Break-specific ride length, speed and shape: Newport only, untouched.

## Later the same day

- Jack confirmed (18:43Z) that "holding backward" is the thumb pulled down the screen: the brake gesture stands.
- `ridingZone.catchUpMinQ10` (620): with a thumb on the screen and the board behind its lead, the drive's catch-up keeps
  that share of the wave's push in the trough. The carve-then-relax clip now settles 4.2-4.3 m ahead (was 3.9 m),
  which is the lead itself; the earlier "stuck deep" worry was the board resting at its lead rather than 1.5 m past it.
- `ridingZone.hollowFarAheadMm` (2200): ahead of a hollow section the older far brake starts that far past the lead.
  On the tube_lab wave the board still runs to 10.6-11 m while lining up, because the barrel's own pace line sets the
  speed there; left alone (barrel entry and exit still succeed).
- The turn camera and the pocket pull-back fade out with the barrel shot's weight (agreed with the barrel camera
  thread, which owns the barrel half of `RideScene.camera()`).

## Independent review of PR 61 (2026-12-10, report in the project files under reviews/)

Changes requested: 1 high, 2 medium, 2 low. All five addressed; gameRulesVersion game-1.3.1.

1. **High, brake stuck on after an up flick.** The flick moved the brake's neutral to the top of the flick, so the
   thumb's return to rest read as a full pull down. The brake is now measured from where the thumb rests
   (`Pointer.restY`), which no flick moves. Test: `testAnUpFlickAndTheReturnToRestNeverBrakes`.
2. **Medium, steering arcs and drift read as brake.** Dead zone 22 -> 28 pt, widened by 45 % of the thumb's sideways
   travel (`brakeArcMilli`), and the rest point follows the thumb at 2 % per tick while inside the dead zone
   (`brakeRecentreMilli`). A 90 pt steer with a 35 or 50 pt arc and 40 pt of drift over 10 s all read 0; a deliberate
   pull still brakes. Test: `testSteeringArcsAndSlowDriftNeverBrake`. Still needs Jack's thumb.
3. **Medium, brake held into a barrel fell.** A stall alone no longer makes the barrel the player's (steering does):
   under the lip the wave holds a braking board at the pull-in depth, covered and clear of the foam ball, unscored
   until the player steers. At the stall lead the drive carries the board again, so a section that speeds up does not
   run a braking board down. Brake held from the takeoff, no steering: completed on all four test waves, no fall,
   closest 0.5-1.0 m ahead (was a fall on tube_lab and newport-s34, and -91 mm on newport_rep).
   Test: `testHoldingTheBrakeAllRideNeverFalls`.
4. **Low:** the buffered-swipe countdown is paired with its original `if` again.
5. **Low:** the setup's commit tick no longer runs the first swing step after physics.

Full Swift suite after the fixes: 135 tests, 0 failures, 9 skipped.

### Gameplay lab and second review follow-ups (game-1.3.2)

- Cutbacks near the white water rebound off it (`ridingZone.reboundMm` 1300, `reboundTicks` 20, `reboundFloorMm` 350):
  inside that distance the cutback's swing is cut short and redirected to the drive line instead of running back into
  the foam. ZONECUT table: 6 of 36 cutback-then-still rides ended in foam before, 0 of 36 after.
- `pocketDrive.unchosenEntryAng` went 100 to 40 in 7060a9a and back to 100 in game-1.3.3: at 40 the gameplay lab's
  barrel specialist (brakes ahead, steers to the line) was never paid, because its entries counted as not chosen. The
  carving rider's barrel falls this was meant to stop are fixed properly by the assisted barrel (branch
  gameplay/barrel-assist), not here.
- Brake reading: the rest point follows drift only inside half the dead zone (a slow deliberate pull brakes),
  `brakeArcMilli` 350, a sideways flick's wrist arc moves the rest point with it (a curved flick then a still thumb
  read brake 39), and the remembered climb (`upT`) is cleared when a maneuver commits, so the next flick reads the
  board's heading now.
- A brake pulled straight after a sideways flick (cutback, then stall) reads: only the tail of the flick's own arc
  (half the dead zone at most) moves the rest point (re-review of 7060a9a).
- Merge with integration/rc (PR 56, pump banking past the pocket): with the riding zone on, the zone's own curve does
  the banking; its far end now reaches 0 (`pumpSpeedQ10ByAheadMm` last key [2500, 220] to [2000, 0]), so 2 m past the lead a stroke
  adds no speed and all of it is banked, which is what PR 56's test asserts. Without the zone PR 56's rule applies as
  merged. game-1.3.4.
