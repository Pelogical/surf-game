# Performance maneuver animation (Jack, 2026-12-12)

Working record for the "Performance Surfing Animation Production Sprint". The deliverable is the clips in the game,
not this page; this is the reference the clips were built from and how they hook in.

## How it works in the game

- Clips: `art/production/anim/maneuvers.json` (bundled with the `anim` folder). Engine: `SurfRide/ManeuverAnim.swift`,
  hooked at the end of `RideScene.buildPose` (body) and after `boardFrame()` (extra board yaw/roll/pitch). Presentation
  only: `ManeuverAnimTests.testPresentationOnlyAndDeterministic` replays the same ride with and without clips and
  requires identical rules state.
- Timing comes from the rules (no animation clock): assisted setup = preparation (t -1..0), swing `trT/trSwing` =
  compress, initiate, peak, release (0..1), regather = recover and return (1..2). The regather is after the whip
  (Jack's turn sequence), and a clip is never longer than the move, so it never takes control away.
- Space: rig stance space (x nose, y toes, z up). Regular/goofy share a clip through the rig's toe-side sign (front
  foot never swaps); frontside and backside are separate clips. Feet stay on the deck (tested).
- Styles: `styleVariant` maps each riding style to a variant (clean, low, power, relaxed) that scales amplitude, arms,
  board attitude and timing lag. Cosmetic only; no progression or scoring change.
- Feel: the existing beats stay in charge (data/feel.json turn: trick_started = rail engage haptic + sfx, trick_hit =
  spray fan at the apex, trick_scored = release haptic, sound, camera punch). Clips add tail spray at their peak keys,
  so clip-backed moves throw more water than an ordinary check turn.

## Controls (no new inputs)

| Move | Existing input and rule | Clip |
| --- | --- | --- |
| Backside vertical snap | right flick climbing (top turn), backside, any tier | `bs_vertical_snap` |
| Layback snap | right flick climbing at max speed tier (rules: "layback hack"), frontside | `fs_layback_snap` |
| Frontside power carve | left flick (counter-clockwise carve), frontside | `fs_power_carve` |
| Backside pigdog | barrel, backside (barrel_poses.json BS grab/lean/hold, open and tight) | barrel stance data |

Frontside snap below max speed, cutback/roundhouse, floater, airs and the backside carve still use the procedural body
until their clips are made (Batches A-D).

## Phase breakdowns (from coaching material and public footage, described in words; nothing traced)

- Backside snap: compress on the climb with eyes up on the lip; at the lip the head and lead shoulder open first
  toward the beach, the front arm swings down the line, hips follow, the back foot drives the tail through (tail
  release, spray off the lip); the back arm goes up for balance; regather low after the board has redirected, then
  extend and drive. Reference styles: Medina's backside, Florence's committed rail.
- Frontside layback snap: approach steep, weight onto the back foot on the pad, front foot steers the nose down;
  lay the body back on the heel side, back hand toward the water for support, front arm up and forward, tail thrown
  out; sit back up over the board in the regather. Sources: American Surf Magazine "How to do a layback snap", Hawaiian
  South Shore maneuvers series part 7. Reference styles: Reynolds, Florence.
- Frontside power carve: compact and still off the bottom, weight to the back leg at the top, head and front arm
  lead the turn so the midsection twists, back arm follows, compressed back leg extends to release at the end. Source:
  Shane Beschen, "The Frontside Carve" (Stab). Reference styles: Ewing, Fanning.
- Backside pigdog: feet on the wave side of the stringer, rear knee dropped in toward the front foot, hips low,
  back laid into the face, leading arm forward as a guide toward the exit (never in the wall), trailing hand low or
  on the outside rail; slow with the seat and leg, not an arm in the wall. Source: Jordy Smith in "Your backside
  tuberiding is likely all wrong" (Stab), Jamie O'Brien and Joan Duru backside barrel technique (Stab).

This first pass did not include a frame-by-frame study of video: the breakdowns come from coaching articles. A
footage study pass (viewing only, no frames kept or used in the game) is the next step for the full library.
