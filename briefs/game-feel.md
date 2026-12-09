# Game feel (WS04, Operation One More Wave)

Owner: thread "Direct game feel, animation and audio". Branch `feel/feedback-bus` (stacked on PR 31's
`pump/rhythm-momentum`, retargets to `integration/rc` when it merges). Numbers: `data/feel.json`.

## Architecture: one moment, every channel

Before this pass each channel reacted on its own: `RideCues` mapped events to sounds and haptics, `Feedback` mapped the
same events to impact taps and a camera zoom, `BarrelHaptics` and `Wipeout` played their own haptics, and the spray in
the approved riding view followed the board's turn rate. Findings:

- The camera zoom (`CameraKick`) was applied to the old `WaveRenderer`, which is hidden in the approved view: **turns,
  landings and barrel exits had no camera reaction at all** on TestFlight.
- Barrel pull-in, barrel exit and wipeouts played **two haptics** each (the pattern from `RideCues` and the tap from
  `BarrelHaptics` / `Wipeout`).
- Haptic patterns always played at full strength; the haptics.json rule "scale by power" was never applied.
- `BarrelHaptics` and the impact taps ignored the player's haptics setting.
- Every sound had one player, so a second spray cut the first off, and every repeat was identical.
- Spray scaled with turn rate alone, so a small correction at speed threw much the same spray as a power turn.

Now `SurfRide/Feel.swift` (`FeelDirector`, tested on Linux) turns each rules event into a **beat** with a power 0..1
(tier 35 %, speed against the board's cap 35 %, wave size 15 %, momentum 15 %) and each beat into one **response**:
sounds (with a small pitch wobble), at most one haptic (intensity-scaled), a camera punch, a spray burst and the HUD pop
rank. `GameScene.play(_:)` is the only place ride feedback is played. Barrel haptics stay with `BarrelHaptics` (sound
only from the director), wipeout taps stand in only when there is no pattern player.

## Turn timing (brief 1.11, 4.6)

From the rules' own maneuver clock (`st.trT`, `trSwing`, `trDur`), so nothing strong fires before the board turns:

| Rules event | Beat | What happens |
| --- | --- | --- |
| `trick_started` | rail engage | body compresses into the rail (deeper for bigger tiers), back foot loads, soft `rail_engage` sound; light haptic only above power 0.55 |
| `trick_hit` (half swing) | whip | spray fan off the tail and outside rail, size by power (none below 0.15) |
| `trick_scored` (end of swing) | release | the impact: tiered haptic (`turn_end_t*`, `snap_hit`, `power_carve`) at 0.4-1.0 intensity, spray sound by tier and power, camera push-in above power 0.35 (up to 5.5 %), a little shake only above 0.8 |
| regather (`trDur - trSwing`) | (body) | stays low for a beat, then extends through the legs with weight forward: the drive away |

Measured on the Linux rules (FeelTests.testRealTurnTimeline, a top turn at trim speed): load tick 366, fan 375,
impact 386; compression 0.87 in the whip, 0.42 at the end of the regather. That turn's power is 0.21 (tier 0 at trim
speed), so it gets no camera push and a small fan: ordinary turns stay quiet and big ones stand out.

## Haptic hierarchy (brief 4.12)

Nothing continuous while simply riding (the barrel texture is the one deliberate exception). One haptic at a time:
inside 90 ms after a stronger one, a weaker one is dropped.

| Rung | Moment | Pattern | Intensity |
| --- | --- | --- | --- |
| quiet | pump stroke (recognised rhythm, once per cycle) | `pump` | 0.30 |
| quiet | strong turn loads the rail | `rail_engage` | 0.25-0.45 (power >= 0.55 only) |
| quiet | kick-out | `kick_out` | 0.35 |
| light | pumping rhythm recognised | `pump_on` | 0.40 |
| light | momentum passes 50 % / 85 % (re-arms below 8 %) | `momentum_up` | 0.35 / 0.50 |
| medium | turn release (small to big) | `turn_end_t0..3`, `snap_hit`, `power_carve` | 0.4-1.0 by power |
| medium | air launch | `air_takeoff` | 0.45-0.85 |
| strong | landing | `air_land_clean` | 0.55-1.0 (matches the launch) |
| strong | barrel pull-in, exit, fall | BarrelHaptics (presentation.json) | as before |
| strong | wipeout | `wipeout_over_top` / `wipeout_whitewater` | 1.0 |

All of it respects the haptics setting. **None of this has been felt on a phone**: the simulator has no haptics.

## Audio (brief 4.10, 4.11)

- Three voices per sound and a 0.94-1.06 playback-rate wobble: repeats overlap and differ.
- New synthesized sounds (audio.py, original, no samples): `rail_engage`, `landing_heavy` (power > 0.7),
  `barrel_enter` (the lip folding over: a hollow whoomp), `kick_out`, `ocean_muffled_loop`.
- Barrel mix: while covered the open ocean drops to a quarter, the muffled ocean and roar come up, white water and rail
  hiss drop, and session music ducks to 35 %; it closes in over ~0.15 s and opens out over ~0.35 s on the exit.
- Rail hiss now says what the surfer is doing: speed x (0.45 trimming, +0.2 in a committed turn, +0.15 with full
  momentum).
- Music is already independent of effects (Settings > MUSIC, 0 turns it off); Free Surf music sits at half level.
- The simulator recordings carry no sound: the mix needs a listen on the phone.

## Camera (brief 4.4-4.9)

The approved view's camera (RideScene.camera, from the v5 prototype) already does chase framing, the slow pull-back
with speed and momentum (PR 31), the air pull-back, the wipeout widen and the geometry-searched barrel camera. This
pass adds the event reactions it was missing: a punch (push-in easing out, optional small shake) for powerful turn
releases, landings and the barrel exit. A weaker punch never cuts a stronger one short. No hit-stop or slow motion was
added outside the barrel's existing slow motion.

## HUD (brief 4.13)

- Pop rank from what the move added to the wave score: under 0.7 small (16 pt, 0.8 s), normal (22 pt, 1.1 s), from
  2.0 or tier 3 big (28 pt gold, scale-in, `score_pop` sound, 1.7 s). Repeats cut by the variety rule show "REPEAT" dim.
- Pops sit in the sky band (74 % up the screen), and under a barrel's lip they move up beside the pot.
- `GameScene.hudReveal` (score, momentumBar, pops) lets the onboarding flow hide parts for a new player's first rides.

## Performance (brief 4.15)

Bursts are capped by a particle budget (900 alive, `feel.json spray.maxParticles`); a fan is 18-110 particles, a
landing 40-120. Voices are created lazily (max 3 per sound). No new textures.

## Focused device checks for Jack (5-10 minutes)

1. Haptics: do three small check turns, then pump until the bar is past half and throw the biggest turn you can. The
   small ones should be soft taps and the big one a clear thump with a push-in of the camera. Too weak / too strong?
2. Pumping: after two rhythmic strokes you should feel a soft double pulse (rhythm recognised), then a light tick each
   stroke. Annoying or helpful?
3. Barrel: pull into one barrel with sound on. The ocean should close in and muffle, and open out on the exit. Is the
   exit satisfying, and is the barrel too loud or too quiet?
4. Sound over ten waves: does any sound get irritating (spray, rail hiss, pump)?
5. Landings: land one air. Does it feel heavier than a turn?

## Decisions made independently (reversible, all in data/feel.json)

- Turn impact at the end of the swing (release), the spray fan at the half swing; never before the turn.
- Ordinary turns get no camera reaction; the camera only reacts above power 0.35.
- Barrel haptics remain BarrelHaptics' (strongest events in the game, as WS05 set them).
- Momentum milestones are haptic only (no sound) to keep the soundscape calm.
