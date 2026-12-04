# Owner direction after first graybox playtest (2026-12-04)

The project owner played the timed-release graybox and asked for a different feel:

- Hold the left or right side of the screen to lean the board; movement should feel unrestricted — carve at the bottom, turn up to the top with speed.
- Large swipes for tricks: swipe up at the top = air, swipe back toward the bottom = rip a turn.
- Pump by tapping quickly.
- Less automatic. Falling off the wave is acceptable when playing badly.
- The speed being carried, from real physics, decides which tier of move is available; max speed unlocks the rarest.
- Barrel camera should eventually look down the line; the current view is acceptable for now.
- "Don't overcorrect" — this is a test run.

## Conflicts with Production Kickoff 01 (recorded, not resolved)

- Kickoff: free steering is permanently removed; one-thumb hold/aim/release. This direction reintroduces steering and allows a second finger.
- Kickoff: turns never directly cause a fall. Here, climbing over the top without a trick is a fall.
- Kickoff: predictive timing against section sweet spots. The free-carve scheme has no timing grade; sections currently only shape the wave.

## What was built in response

A second control scheme, `prototype/sim/free.js` + `data/free.json` (rules `free-0.1.0`), default in the graybox. The timed-release engine, its tests, fixtures, bots and batches are untouched and selectable in developer settings or with `?scheme=timed`. The free scheme has no bots, no replay file and no batch validation yet.

## Second round (same day) — keyboard controls and committed animations

Owner asked for: double-tap Down = turn, double-tap Up = air timed off the lip, double-tap Left = carve back up the face, double-tap Right then hold Right = cutback down and around into the pocket (roundhouse) to set up another turn; hold Down = hand/butt drag that slows; fast Up taps = pump. Turn animations take real time and include carving, differ in length by tier, and must be started about halfway up the face: too late goes over the top, too early turns under the lip for fewer points.

Built as rules `free-0.2.0`. Tricks are data (`data/free.json: tricks`): duration per tier, lead-in fraction and angle, rotation target and direction. All `animationRef` values are null — the "animations" are heading profiles on a placeholder figure.

## Third round — correction to the mapping

Tricks live on the Left and Right arrows, like a skate or snowboard game with the wave face as the left wall of a half-pipe. Double-tap Right = the turn at the top (and, trimming high, a cutback); double-tap Left = the committed carve the other way. Double-tap Down is not a trick; holding Down is still the hand drag. Rules `free-0.3.0`.

## Fourth round — tight turns, stats, held extension

Turns were covering too much ground. Owner wants them in one spot with the animation really shown; tighter with better surfer skill; a speed upgrade; a style upgrade that widens the window for turns. Start the turn about two thirds up, the surfer goes up and finishes it, control returns at the top; holding the second tap drags it out and around for the bottom turn, which needs room. Rules `free-0.4.0`; stats in `data/free.json: surfer, stats`.

## Fifth round — stay connected

Owner: don't let the surfer get too far ahead or detached from the wave; a little more assist forward and back along the line. Rules `free-0.5.0`: `data/free.json: assist`.

## Sixth round — animation catalogue and wave-size gating

Owner: every animation has its own completion time in seconds and distance covered; players choose their animations to build a unique style; massive turns need a big wave (not a 3 ft Newport wave, a 15 ft Hawaiian one).

Rules `free-0.6.0`: `data/free.json: animations.turn` (five placeholder top turns with durationMs, distanceMm, reachMm, minWaveHeightMm), `loadout.turn` (one per speed tier), and a 15 ft test wave `data/waves/big_wave_test.json` filed under the research break.

Deviation to note for review: during a top-turn animation the board's position is driven by the animation (fixed time, distance and reach), not by speed. That is what makes an animation learnable, and it departs from the engineering addendum's rule that speed is the only source of displacement. Position stays continuous at entry and exit.

## Seventh round — stop side-view testing; over-the-shoulder pixel view and the slot

Owner: stop testing in the side view, it will feel too different from the 3/4 third-person over-the-shoulder camera. Should feel like ripping side to side, more connected, with a bounded movement space that does not feel restrictive (reference: a retro pixel-art arcade racer). Remove pumping for now. Turns and carves automatically return you to position in the slot; without enough space you end up in the white water or off the wave. Look: high-quality pixel graphics in that spirit, with visible spray on turns.

Built as rules `free-0.7.0` (`data/free.json: slot`, tighter `assist`, `pump.enabled: false`) and `prototype/app/render_ots.js`, a procedural pixel-art over-the-shoulder renderer drawn at 384x216 and scaled with nearest-neighbour. The side view remains selectable (`?cam=side`, developer settings). All art is procedural placeholder, original to this project.

## Eighth round — priorities

Owner: priority one is a game you load into and play, with a menu as light as Ski Safari's. A fuller Pixel Pro Golf-style menu and setup comes later. Beta budget up to $1,500 a month if it produces real validation. Career, character upgrades and progression to bigger waves stay important to him for retention and for shareable clips, but are not priority one. Animations should take their stance and style from how real surfers ride; real names, likenesses and brands are not to be used without a licence (see the evaluation report's hard gate).

Built: title screen with one tap to start a Newport wave (a different wave each ride from a small rotation), end card with score, best score saved on the device, and one tap to go again. Scene picker, control notes and replay tools moved behind developer settings.

## Round 9 — one thumb, speed that makes sense (rules free-0.8.0)

Owner, after playing on a phone: movement "isn't great quite yet"; wants one-thumb play (touch point is neutral,
drag either way to go up or down the wave, harder the further you drag, on a curve); the speed meter should make
sense: charge through a wide turn to climb, gain speed dropping from top to bottom. Asked portrait vs landscape.

Done: one-thumb `FreeInput` (drag steers a target heading, power curve 1.8, flick right/left/up = turn/carve/air,
second finger = hand drag); `steer` and `charge` blocks in `data/free.json`; face gravity 3200 -> 5200; meter shows
live speed with a marker for carried speed; renderer adapts its buffer to portrait or landscape (rotate hint removed).
Orientation is not decided; both work so the owner can compare.

## Round 10 — native iOS, AI-built

Owner: "im going full scale development all in on ios development", not a web wrapper; approved starting with the
Swift rules core. Recorded conflict: kickoff and `briefs/godot-handoff.md` name Godot; the owner's decision replaces it.
Done: `game/SurfCore` (Swift port of the free-carve rules), golden fixtures in `tests/fixtures/free/`, CI workflow
`swift-core`. The Capacitor project in `ios-wrapper/` is a stopgap for personal device testing only.

## Round 11 — art bar

Owner shared a portrait pixel snowboarding screenshot as "the perfect example" of graphics and character model, and
"the minimum" for players to care about their character. Recorded as `art/style-target.md`. The Penpot icon and
title screen made earlier today (block figure) are below this bar.

## Round 12 — globe spot-select and paid unlock

Owner wants a spinnable globe for choosing surf spots, with some spots locked and the paid version offered when a
locked spot is selected. Details in `art/style-target.md`. This belongs with the later menu/career phase the owner
described ("load in and play" first); it also introduces the first stated monetisation model: a paid upgrade that
unlocks spots.

## Round 13 — packs, gear and stats

Owner wants packs (surfboards rarest; boardshorts, rare hair and head accessories, fins that affect performance a bit),
normal surf gear first and novelty items later, in-game coins eventually, and a clear model for surfer stats + board
setup + fin setup + cosmetics. Recorded with a proposed model in `briefs/progression-and-gear.md` (not approved, not built).

## Round 14 — boards

Owner defined the board system (four classes, selectable tails and noses, generated Epic/Legendary boards, "first to
get that combo" notice, colours customisable but graphics fixed) and asked for Penpot art of boards, characters and
cosmetics in the style target. Boards done as a first pass (`briefs/boards.md`); characters and clothing not started.
This settles one open decision in the research doc: colours are free to change, so colourways are not collectible items.

## Rounds 15-19 (see `briefs/decisions-brief.md` for the consolidated state)

Round 19 decisions: portrait; coins are sold in the store and spent on a daily refreshing cosmetics store and on packs
(one standard pack, one more expensive boards-only pack); tails and noses do not change performance, board class does;
pumping (going back and forth) gives a little boost; the flats cost a lot of speed unless you pump; caught by the white
water = ride over; a forward limit so the surfer cannot outrun the wave, set far out to leave room for carves and cutbacks.

Built as rules `free-0.9.0`: `data/free.json: flow` (pump strokes and chain), `flatsDragQ10` 6 -> 13, `limit.aheadMm`
16000 (a position cap, which departs from the engineering addendum's no-clamp rule at the owner's request). JS and
Swift updated together; fixtures regenerated. iPhone wrapper locked to portrait.
