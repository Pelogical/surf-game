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
