# Barrel mechanics (Jack's "Barrel Experience Overhaul", 2026-12-10, sections 3 and 5)

Owner: thread "Fix pocket braking and assisted top turns" (FreeSim tube rules). Camera, poses, audio: the barrel camera
thread. Geometry: the wave thread. Recordings and the gameplay lab: QA.

## Why both supplied clips ended in fall_tube (section 5)

Not justified by the rider's position. Under the build 5 rules any steering above 12/127 inside the barrel made it
"active": a safe band of +-190 HQ10 round one line, narrowing to +-80 (8% of the face) in 2.5 s, 0.45 s of grace
outside it, and a steady drift up the wall. The carving rider in both clips (8 ft Newport, 11 ft double barrel) carved
down for about 2 s, crossed the LOW edge at 0.31-0.34 of the face and fell with "the lip landed on you", 2.4-3.4 m from
the white water and nowhere near the foam ball. A resting thumb had the opposite problem: "passive", pushed out after
0.35 s, unscored. There was no middle ground. QA's tick trace: /mnt/project-files/qa/barrel-overhaul/tube-trace-7a4ae8e.txt.

## The assisted barrel (section 3)

`FreeOptions.assistedBarrel` (default on; off = the build 5 band rules; launch arg `-assistedBarrel NO`, Graphics Lab
switch "Assisted barrel"). Numbers in data/free.json `barrelAssist`; rule stamp game-1.4.0.

- Entry: with a thumb on the screen every covered stretch is the rider's barrel and is scored. Stalling (thumb down)
  ahead of a hollow section parks the board where the lip covers it. A lifted thumb the whole way is carried and spat
  out unscored, as before.
- Neutral thumb: eased to the sweet line; pulled in to 42% of the barrel's depth, then drifted out at 1 m/s. An
  ordinary barrel needs no input and lasts 2-3 s.
- Deeper: the brake works against the drift. A part brake parks deep and safe; a full brake's stop point is inside the
  foam ball, so everything held back for seconds (3.5 s or more in the test waves) is too deep and falls.
- Exit: a line below sweet (steer down the face) runs out toward the mouth.
- Risk that remains: the roof (above the band for 0.7 s, or far above it at once; not judged in the first 40 ticks or
  while a committed turn finishes) and the foam ball. Nothing falls for being low.
- Reward: the pot was already depth x time x wave size; `tube_exited` now reports the average depth and the judge
  scales the barrel's value by it (`trick_scoring.json` tube.depthPermilleByQ10; deep_tube_spit needs spitMinDepthQ10).

Not modelled yet: "too slow" as its own risk; a closeout inside the barrel (a section that ends lets the rider out).
All numbers are provisional until a phone playtest.

## Evidence (phone thumb reader, BarrelAssistTests, BARREL| rows)

8 scripts x newport 6 and 8 ft, barrel_first 8 ft, double_barrel 11 ft x seeds 10, 11, 70001, old rules against new.
New rules: neutral, stall-in, run-out and carver never fall; high-line falls ("high") on 10 of 15 rides; a full brake
held throughout fell once (foam, after 4 s). Old rules on the same scripts: 0.3-0.8 s barrels, unscored. Judged ride
score at seed 11 (8 ft Newport / 8 ft barrel_first / 11 ft double barrel): neutral 3.98 / 3.71 / 4.71, part brake
7.88 / 7.21 / 8.92, full brake 10.00 / 9.33 / 10.00.

Tests that changed on purpose: testRelaxedPlayersAreNotEatenByBarrelsTheyDidNotChoose keeps "no pay" for the old rules
and allows a resting thumb a basic score (under 4.0) under the new ones; testHoldingTheBrakeAllRideNeverFalls keeps
"never falls" for the old rules and for a part brake, and allows a full brake only a foam-ball fall after 2 s covered.

`sim.tubeView` gives the camera and renderer the barrel per tick (depth, roof, danger, exit, closing rate), read-only.

## Follow-ups from review and the gameplay lab (game-1.4.1)

- The old-rules control scores exactly as before: `depthQ10` is only reported under the assisted barrel (Codex and
  the independent reviewer).
- Gameplay lab on 62f30ac: roof falls rose from 125 to 331 of 5,670 rides, mostly riders carving up into the lip with
  56 to 90 of 127 up-steer, unaware of the barrel. Now the roof only takes a rider pushing up with `roofSteer` (96) or
  more; with less the board is eased back under the roof. BARREL| table: a 60 pt lean up completes, a 130 pt push up
  falls in 0.7 s (10 of 15 rides; the rest had no barrel).
- A line above sweet no longer buys depth (`lineInMmpsPerHQ10` 0): depth is the brake's job.
- A right flick under the lip (reviewer: thrown 24 of 24) now completes in the table's flick-inside script.
- `takeoffTicks` exists but is 0: barrel_first waves cover the rider within a second by design.
- Still open from QA: perfect 10s are more common for the lab's completionist profile (4 to 37 of 630 on 62f30ac);
  at 11 ft a half brake holds depth but does not make the barrel last longer than a neutral one.

## Carving without flicks scored nothing (game-1.4.3; 1.4.2 was the first draft of this PR)

QA's Newport Tour journeys (2026-12-11) found that lab players who steer but never flick scored 0 on every wave
without a barrel. Cause: the judge only counted a bottom turn when a flick had re-armed the rules, and no top turn
existed without a flick. `RideJudge` now reads rail turns off the face-height swing under the assisted rules
(`trick_scoring.json` `rules.drawnCarve`): a steered climb of at least 260/1024 of the face to 600 or higher scores
rail_carve / down_carve / power_carve by speed once the board comes back down, and the turn at the bottom scores a
bottom turn. A resting thumb, a line-holding beginner and a rhythm pumper draw none. Measured (Linux, bots, no
device): a carver's wave judges 3.0 to 4.5 at 6, 8 and 11 ft (it was 0 without a barrel); one flicked snap alone is 3.5.
After review and the lab: the steer must reverse within the swing (a thumb parked off-centre earns nothing), and a
drawn carve is worth its own value only (it neither links with, sets up, nor breaks the run of flicked moves; the lab's
completionist had gone from 37 to 101 perfect 10s in 630 waves).
The numbers are provisional. The Tour's tier 1 field still needs tuning against judged rides (career thread).
