---
name: surf-touch-controls
description: One-thumb touch controls for SURF.EXE. Use when changing ThumbInput, steering curves, flick and trick recognition, dead zones, input filtering, pump gesture detection, hand drag, or control consistency across stance, direction and camera.
---

# One-thumb touch controls

Owner: core gameplay lead ("Automate forward drive and pocket assist") for input interpretation; pump detection
belongs to "Refine pumping and momentum". Code: `game/App/ThumbInput.swift` (port of `prototype/app/input.js`);
every number in `data/free.json` `input` (and `steer`, `release`, `charge`).

## Decided rules

- One thumb. Wherever it lands is neutral. The player thinks mostly about **side-to-side** movement; forward travel is
  automatic. No tap-to-pump, no side-hold, no extra buttons (decisions brief s4, s0a).
- Drag distance maps to turn strength on a power curve. A clearly larger, faster swipe is a trick (turn, carve, air);
  a flick must be distinctly bigger than a steering correction so turns never fire by accident.
- Holding through a turn drags it out (cutback/roundhouse). Airs are timed off the lip; smooth movement into an air
  also works.
- Rhythmic back-and-forth: plain steering at first, recognised as pumping after about two complete, well-timed
  cycles, with **no input delay** at any point. Frantic spam is not rewarded.
- The same gesture feels the same regular or goofy, left or right, frontside or backside. Camera changes never
  invert controls. Second finger = hand drag (ignored inside the barrel).

## Production methods

- **Screen-space intent, wave-space effect.** Read the thumb in screen space (what the player sees as up/down the
  face), convert to wave-relative intent once, in one place, using the current wave direction and stance. Test all
  four combinations (regular/goofy x left/right) for every change.
- **Record input per sim tick.** Touches arrive asynchronously; queue them and consume them on the fixed 60 Hz step
  so a short flick is never lost or counted twice.
- **Filter for intent, not latency.** Small dead zone around the landing point; light smoothing on steering only;
  flick detection on a short window of velocity and travel. Never delay the first steering response to wait for
  classification: steer immediately, upgrade to a trick or pump when evidence arrives.
- **Hysteresis everywhere a state changes** (pump on/off, trick armed, neutral re-centre) so jitter does not flicker.
- **Re-anchor neutral** when the thumb lifts and lands again; a resting thumb is neutral, not "steer zero with sag"
  (PR 36 removed sag for a resting thumb).
- **Expose tuning in data** and the debug overlay (`DebugOverlay.swift`: travel, flick travel, last flick).

## Common mistakes

- Reading the board heading instead of the thumb to detect pumping (the pump thread detects from thumb steer extremes
  with `minSteerSwing` hysteresis; sweeps larger than `maxSteerSwing` are turns).
- Interpreting the end of a big turn swipe as an opposite-direction flick.
- Steering that inverts when the barrel camera swings or the wave goes left.
- Input that only works with large thumb travel (players use small motions on small phones).
- Simultaneous-gesture requirements; long holds the player cannot discover.

## Testing

- Recorded traces and capture tapes replay real input through the same path (`game/capture/tapes`, built by
  `node tools/capture/make-tapes.mjs`; rebuild when free fixtures change).
- Scenario harness personas (hands-off, beginner, lateral, pump, spam, oversteer) and `-persona` launch args for UI
  journeys. Measure: time from touch to first visible change (target 1-2 frames), pump recognition time (cycles and
  seconds), false trick rate during ordinary steering.
- Thumb feel is device-only: give Jack 2-3 specific gestures to try on each build that changes input.

## Field notes

- 2026-12-08: Jack confirmed one thumb, touch point neutral, drag to steer, flicks = tricks, back-and-forth = pump.
- 2026-12-10: the thumb reader is `SurfCore/ThumbGesture.swift` (the app's `ThumbInput` wraps it). Test with
  `PhoneThumb` (SurfCoreTests) so rides use touch points, not hand-written `FreeInput`. Lifted on the phone is
  steer 0, thumb 0. Brake = thumb pulled down past `brakeDeadPt`.
- 2026-12-10: a flick takes 4-6 ticks to register and the thumb steers during them, so judge the flick's context
  (climbing or not) from a few ticks earlier (`st.upT`), or an intended top turn becomes a cutback.
