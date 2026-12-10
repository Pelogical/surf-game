---
name: surf-forward-drive
description: Automatic forward drive and intelligent pocket assistance in SURF.EXE. Use when working on the pocket-relative speed controller, assist strength by maneuver state, rubber-banding, falling behind or outrunning the wave, wave life and passive-farming prevention.
---

# Automatic forward drive and pocket assistance

Owner: core gameplay lead, thread "Automate forward drive and pocket assist" (PR 30 wave life, PR 36
`gameplay/forward-drive`). Data: `data/free.json` `pocketDrive` (active only with `waveLife` on), `assist`
(near/far band), `waveLife`; options `FreeOptions.pocketDrive`, `assistQ10` (onboarding first wave ~1536, normal
1024), `startMmps` (takeoff, Stoke).

## What Jack decided

- The player should feel carried down the line by the wave, not by a constant world speed.
- A smooth pocket-relative controller keeps a comfortable default position; falling slightly behind gets drive,
  getting far ahead lets the pocket catch up. No visible rubber-banding, sudden acceleration, teleport or leash.
- Assistance is state dependent: strong while trimming; relaxed for an intentional bottom turn (allow low and far),
  cutback (allow redirect toward the foam), top turn (allow through the lip); **off during airs**; in barrels,
  prioritise a viable line through the hollow section; restore smoothly after a maneuver.
- Distinguish intentional surfing decisions from genuine loss of control. No arbitrary heading lock.
- Survival assistance is separate from scoring and rewards; inactivity is not rewarded.

## Controller design

- **Inputs:** break-point velocity and local peel speed, wave height and steepness, face curvature, distance ahead of
  the breaking section, available power, board class, maneuver state, intended direction.
- **Target:** a pocket offset band (not a point). Inside the band apply nothing or little; outside it, apply an
  acceleration proportional to the error with a critically damped response (no overshoot), capped in jerk so the
  change of speed is never visible as a lurch.
- **Act through physics.** Assist changes acceleration (the wave "pushes"); it never moves the board directly
  (`assist` note in free.json). Board displacement always comes from speed.
- **Intent gating.** Use maneuver state and thumb commitment to relax the band; ramp the assist back over a short
  blend window after the maneuver resolves.
- **Barrel exception.** Hand over to the near/far assist ahead of a hollow section; inside the tube, assist the
  viable line (clearance-aware), not the mid-face trim line.

## Common mistakes

- Constant world-space velocity per surfer (looks fine, feels dead; breaks peel variety).
- Assist that cancels pump acceleration or momentum spend (read `st.mom`; pumping is a bonus on top of drive).
- Assist that drags beginners into the barrel because the trim line sits inside it on big waves.
- Rewards for hands-off rides; streak growth from survival alone.
- Tuning only on shortboard at one wave size.

## Measure

- Pocket-relative position over time (mean, spread), forward velocity consistency, max jerk, time-to-recover after
  each maneuver, unintended wipeout rate, hands-off survival time and score, per board class x size
  (`RideBots.swift` DRV| / DRVSIZE| tables, scenario harness).
- Watch clips for any visible lurch at band edges. Numbers do not prove it feels good; Jack judges on device.

## Field notes

- 2026-12-09: PR 36 removed sag for a resting thumb and hands over to the old near/far assist ahead of a hollow
  section. Earned-score floor `progression.json` ride.earnedMinScoreMilli=1000.
- 2026-12-09: Open: big-wave tube falls. A "steer up = intent" latch fixed beginners but broke recorded barrel tapes
  (they wait still in the slot). Needs another intent signal or an in-tube viable-line assist.
- 2026-12-10 (founder playtest, build 5): holding back did nothing because no brake input existed. Now the thumb
  pulled down is `FreeInput.brake`; `free.json` `stall` shrinks the drive's lead, cuts push and adds drag down to a
  stall lead (parks about 3.7 m ahead; under a throwing lip the stall lead is the barrel's pull-in depth). The drive
  must never push against the brake. `FreeOptions.stall` off = build 5.
- 2026-12-10 (riding zone): Jack's neutral reference is 6.2 m ahead of the white water at 6 ft with the lip in frame. `free.json ridingZone` shortens the lead (4.2-5.8 m), fades the shoulder's push, starts rides near the lead and banks pump drive past the zone into the momentum reserve. A resting board sits about 1.5 m past the lead; tune the lead, not the brake. After changing a public struct's layout delete `game/SurfCore/.build` before trusting a local test run (stale objects segfault).
