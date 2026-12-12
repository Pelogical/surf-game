# Free movement at Lower Trestles (2026-12-11)

Jack's briefs of 2026-12-11: "Core gameplay redesign: freedom of movement" (17:20Z) and "Simplified product direction:
Lower Trestles" (17:30Z). Branch `gameplay/free-movement` (from integration/rc 83f1378, with feel/barrel-cam fd4d8ca
merged in). Everything below is behind one switch, on by default: `FreeOptions.freeMovement`, Graphics Lab "Free
movement at Trestles", launch argument `-freeMovement NO`. Off plays build 7 exactly (rules stamp drops " -free").
gameRulesVersion game-2.0.0.

## What was wrong (audit)

1. **The face was five times longer in the rules than on screen.** FreeSim's face length is 5 x wave height
   (`faceLenQ10` 5120); the drawn face arc is about 1.2 x height. A full climb at 12 ft took 0.95 s while the board
   visibly crossed a much shorter face, so steering felt slow and heavy.
2. **Position against the white water was controlled through board speed.** The pocket drive eased board speed `v`
   toward the speed that holds the lead; the along-line motion was `v x cos(heading)`. Climbing or dropping changes
   `cos`, so every turn up the face fell behind and the drive then fought it. Traversal, forward drive and pocket
   position were one coupled system.
3. **Every section looked hollow.** The renderer pitched a lip on every breaking section (World.section q > 0), so the
   default wave read as a barrel everywhere, and the barrel camera triggered on the drawn lip (RideScene wantB used
   `ts.now.covered`), not only on the rules' tube.

## The model (three layers)

Along-line speed: `s' = v cos + k (carry - cruise max(cos, 0))`, k = assist weight x cutback weight.

- **A, baseline wave drive.** `carry` eases toward `peel + (lead - gap) / carryTau` (clamped peel - 3.0 .. peel + 2.5
  m/s, accel cap 6 m/s2), aimed at where the board will stop when closing on the white water (no overshoot), and
  moves with the peel at once when a section speeds up. A neutral thumb rides near the pocket (6-7 m at 8 ft, 7-7.5 m
  at 12 ft). Past the lead + 3.5 m the shoulder takes drive away. Assistance, not a clamp: it fades in maneuvers
  (`inMoveQ10`), when the board heads back toward the foam (cutback), and inside the barrel.
- **B, face traversal.** The face is crossed `travelQ10` (2048 = 2x) faster; quicker, still progressive steering
  (`turnRate` 16, `steerGainQ10` 180, `steerMaxAng` 230); a soft bottom eases fast drops out in the trough.
  Handedness and ThumbGesture are unchanged.
- **C, pumping and speed.** Board speed above cruise (`peel x 1.1`) moves the board ahead of the carry; the excess
  fades over 2.6 s (faster past the lead). Pumping pays speed out to lead + 4.5 m and banks the rest as momentum.
- **Braking** shrinks the lead to the stall lead (2 m) and cuts cruise: the section catches up and the board parks at
  2.1 m; letting go drives it back out (PlaytestReproTests holdback).
- **Released board** (thumb off > 1 s): cruise x 0.88 and no carry, so an idle ride still ends in the foam
  (Jack 2026-12-09: no timers). A thumb resting on the screen rides the whole wave.
- **Barrel:** free movement switches itself off inside the tube, so the barrel overhaul's rules, pull-in, roof band,
  foam ball and reference face length run exactly as built.

Data: `data/free.json` `freeMovement`. Board classes scale it (`BoardClasses.riding`): turn and steer by turnQ10 /
steerQ10, traversal by (1 + turnQ10) / 2, cruise restore by drive x size fit, excess fade by glide, carry-ahead by top
speed.

## Measurements (automated, Linux, phone thumb through ThumbGesture; not device-tested)

Full-face crossings (25% to 75% of the face), seed 4242, FreeMovementTests FM| table:

| config | 8 ft climb / drop (s) | 12 ft climb / drop (s) | traverse script outcome |
|---|---|---|---|
| build 7 | 0.63 / 0.60 | 0.95 / 0.85 | 8 ft ends in the foam at 9.3 s |
| x1.5 | 0.42 / 0.45 | 0.64 / 0.69 | completes |
| **x2 (shipping)** | **0.31 / 0.34** | **0.47 / 0.50** | completes, 43 / 34 crossings |
| x2.5 | 0.24 / 0.27 | 0.37 / 0.40 | completes |

Neutral, back-and-forth, S-line, pumping and stall: 0 falls in every config. Gap to the white water (mean): neutral
6.2-7.4 m, S-line 8.2-9.6 m, pumping 8.1-9.5 m (pumping buys ~2 m of space), stall p10 4.0-4.5 m.
Held-out seeds 7 / 1234 / 90001 at 8 / 10 / 12 ft: neutral, traverse, back-forth and S-line never fall, full-face
runs under 1.5 s each way (testShippingGuarantees). x2 is the recommended default: fast enough to cross a 12 ft face
in under half a second; x2.5 starts making S-lines cross the whole face by accident.

Lower Trestles composition (300 seeds per side, TR| rows): rights average 284 m / 41 s, lefts 202 m / 29 s; heights
7.9-11.8 ft; 23% of rights and 30% of lefts have one hollow section, never more; 93-96% of every wave's length is
open face. That is above the 75-90% hypothesis on purpose: Lowers is a performance wave and Jack asked that most waves
never barrel; raise `lowers_*_hollow` weights to move it.

Boards on the same 11 ft right (BOARD| rows): shortboard climbs/drops in 0.39/0.43 s, midlength 0.42/0.48, gun
0.44/0.52, longboard 0.47/0.70; back-and-forth face span shortboard 312, longboard 219; S-line span 609 vs 364.
Differences are measurable but modest; longboard ran into the foam once on the full-face slam script at 11 ft.

## Lower Trestles

- `data/breaks.json` `lower_trestles` (playable; Newport kept for regression and hidden by the scope thread's
  product_scope.json).
- `data/wave_design.json` `openFace.trestles`: rights = `lowers_right` (long rippable wall, linked turn sections),
  `lowers_right_air` (a little wind: crumbling "air park"), `lowers_right_hollow` (south swell: one hollow section
  over the shelf). Lefts = `lowers_left` (vertical off the takeoff, a shoulder = the roundhouse section, an end
  section), `lowers_left_hollow`. Conditions clean overhead, glassy morning, long walls, sunset glass. 8-12 ft.
- The app composes every ride with `WaveDesignConfig.trestles(seed:right:)`; right or left follows the wave setting.
- Backdrop (CPU renderer, World.drawTrestles): sandstone bluffs with sage scrub, the San Mateo Creek gap with reeds,
  the railroad trestle across it, cobblestones at the water's edge. The San Onofre domes are omitted (being
  demolished). The Metal renderer (Graphics Lab only) still draws the old headland.

Research sources: surfertoday.com, stabmag.com (Tanner Gudauskas on Lowers), worldsurfleague.com break guide,
Wikipedia "Trestles".

## Look and camera

- `wave_design.json` `openFace.look` (steep 0.64, reach 0.60, thick 0.90, crumble 0.65) multiplies each section's look
  outside the rules' hollow spans: a flatter, longer face. Crumbling sections spill whitewater down the top of the
  face instead of throwing a dark curl.
- `RideScene.barrelCamOnRulesOnly`: the barrel camera comes in only for the rules' tube or a drawn lip already over the
  rider (the thrown curtain hides a chase camera outside it), never for cover that is only ahead; it cuts straight in
  instead of easing across the back of the wave (agreed with the barrel camera thread).
- `RideScene.chaseScale` 0.72 under free movement: the chase camera sits closer, so the surfer is bigger on the 8-12 ft
  face without being scaled up.

## Barrel: easy in, balance to stay (Jack 2026-12-11 21:07Z)

Jack on the first films: the view from behind down the barrel "is what we've been missing"; switch to it automatically
when the wave is going to barrel (no clipping through the wave); make pulling in super easy; the challenge is
controlling side to side against the upflowing barrel trying to flip you over.

- Rules: `free.json` `freeMovement.barrel` (gameRulesVersion game-2.1.0; only with free movement + assisted barrel).
  - Pull-in: with a thumb down, from 7 m past a throwing barrel's mouth the wave's carry takes the board to 42% deep and
    eases it to the barrel's line. Every covered stretch is the rider's barrel (no "unchosen" entries).
  - Balance: covered, the water running up the wall lifts the board (60 HQ10/s growing 45/s each second to 280, gusts
    of +-70 every 1.3 s); the neutral line-holding spring keeps 30% of its strength. Over the roof band for 0.6 s =
    thrown over with the lip. Leaning down the face runs out of the barrel early (safe, pays less).
  - BarrelBalanceTests (12 hollow Trestles waves, phone thumb): pulled in 12/12 for every script; resting thumb rides
    7 out, thrown on 5 (at ~3.0 s); a thumb that works against the lift rides 12/12 (mean 3.1 s, ~1.9x the points of
    resting); leaning down exits at ~1.8 s; leaning up is thrown 12/12 at ~1.5 s.
- Camera (free movement): the barrel shot is the view from behind (no look-back swing); it comes in when the carry starts
  pulling the rider in, the drawn lip is over them, or the rules have them covered, cuts instead of sweeping across the
  curtain, and holds 1.5 s through the lead-in so it does not flick out and back.
- Jack 2026-12-12 00:18Z: "the barrel should close from the other side, it should just catch up behind you. The white
  water turns into barrel and folds in behind you." Cause: the renderer threw the lip over the whole next hollow section
  (start..start+30 m) ahead of the rider before the white water got there. Under free movement the drawn barrel now
  spans only from the white water to the rules' barrel length (`RideAdapter.barrelFromFoam`), so it grows out of the
  white water and comes over the rider from behind; nothing pitches ahead of them.
- Independent review 2026-12-12 (PR 75 at a809534): a rider pulled in from a high line entered above the roof band and
  the hard-margin check threw them on the first judged tick, even pushing down (20 of 21 hollow waves in its probe).
  Fixed in game-2.1.1: while settling in (first 1.25 s) the wave brings the board down to a third of the band above the
  barrel's line, and under the balance the hard margin never throws on its own (the 0.6 s grace always runs first).
  BarrelBalanceTests now: high line in then balancing 12/12 made; high line in then resting 12/12 made; resting thumb
  thrown 2/12 (was 5/12); leaning up thrown 12/12; no fall before 2 s covered except leaning up.
- Not done: no on-screen cue for the lift beyond the board's height (pose lean, HUD, sound are the feel work); numbers
  are untested on a phone.

## Prototypes

`openFace.prototypes`: A = proto_open (open face, crumbling, no barrel), B = proto_dynamic (one hollow section),
C = proto_advanced (bigger, varied; its personality has two hollow slots, but the filmed seed came out with no
hollow section, not yet traced). FreeMovementFilmTests films each with the same combo and
S-line thumbs. Recommendation: B's mix is what the Trestles rights use; A is what most lefts feel like.

## Known limitations

- No device play yet. Every number above is the simulation through the phone's input reader.
- Independent visual QA (2026-12-11, before the camera fix): open items are back-and-forth at 2x reaching only mid-face
  on 8 ft, the neutral thumb settling low in the trough after a cutback, the blocky crumbling lip and thin unbroken
  crest, rights vs lefts only partly distinct, the trestle/bluffs drawn beyond the crest from some angles, and an
  unexplained light sprite near the lip.
- The crumbling whitewater is a first pass (blocky).
- Fast drags read as flicks still chain carves into the foam (all configs, including build 7).
- Board differences are modest; tune `board_classes.json` after device play.
- Metal renderer: no Trestles backdrop or crumbling spill.
