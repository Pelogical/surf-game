---
name: surf-first-time-player
description: First-time player experience for SURF.EXE. Use when working on onboarding, the first session, first three waves, contextual hints, progressive reveal of HUD/menus/rewards, streak presentation, downtime between rides, or fresh-profile testing.
---

# First-time player experience

Owner: thread "Design the first five minutes" (onboarding state, first session, hints, WaterHUD overlay, score card,
toasts, coach marks). The in-ride HUD, ride-end feedback, audio and haptics belong to the game-feel lead.
Design and audit: `briefs/first-five-minutes.md` (on PR 32's branch until merged).

## Building blocks already in the code

- Engine: `SurfFrontEnd/Onboarding.swift`: lessons move / turn / energy / express; reveals waveScore, payout, streak,
  menu, attributes, quiver, career, shop; local `FirstSessionMetrics`. Tuning and copy: `data/onboarding.json`.
  Saved under prefs key `onboarding.v1`; an old save with rides and no record = veteran (everything open).
- Hooks (PR B, after the takeoff PR): `GameHost.onRideEvent`, curated waves `first_wave`, `second_wave_turns`,
  `third_wave_pump` via `WaveDesign.curated(D, id)` (pin by id, not seed), `FreeOptions.assistQ10` 1536 on the
  first ride (1024 normal), `GameScene.hudReveal` (score, momentumBar, pops) set before a ride.
- Pump events for lessons: `pump_on`, `pump_stroke`, `pump_off`, `pump_frantic`.
- Fresh-profile testing (DEBUG): `-qaProfile NAME -qaReset YES`, `-persona newPlayer|ignores|small|oversteer|arcade|
  surfer|wipeout|skipper [-personaRides N]` (`App/FrontEnd/PersonaDriver.swift`); `capture.sh` SCREENS
  `"journey:PERSONA"` / `"journey:relaunch"` films a full session.

## Principles

- **Surfing within seconds.** Title -> water in one or two taps; no account, settings or long intro first. The
  cinematic takeoff is short; returning players may shorten or skip it without changing start conditions.
- **Teach by doing, one thing at a time.** Introduce a verb where it is the only thing needed and failure costs
  nothing; then ask for it under light pressure; then combine. Never two new things at once.
- **Prompts in the world, not text walls.** One short line or a thumb glyph near where it matters; it leaves when the
  player does the thing (not on a timer) and returns only if they seem stuck.
- **Early success.** The first waves are curated to be forgiving and impressive (bigger assist, readable sections,
  an early taste of a great wave). First failures explain themselves and retry instantly.
- **Progressive reveal.** Momentum bar, score, payouts, streaks, attributes, quiver, career and shop appear as they
  become meaningful. Do not show a zero-value trick pop or a full HUD on wave one.
- **"One more wave" loop.** Minimal downtime between rides; rewards as short overlays; the next takeoff starts fast.
- **Once per player, replayable.** Lessons remembered with settings; skippable for returning players.

## Common mistakes

- Teaching with paragraphs or a modal before the player has touched the water.
- Hiding the fun (big waves, barrels) behind progression for too long.
- Prompts that never leave, or leave on a timer before the player tried.
- Treating veteran saves as new players (old saves must open everything).

## Testing

- Persona journeys from a fresh profile on the simulator (capture and review the whole first session in motion).
- Metrics from `FirstSessionMetrics`: time to first control, rides in first five minutes, lessons completed,
  first-session wipeouts, time between rides.
- A real first-time player on a phone is the final test; ask Jack for a specific short session when a build is ready.

## Field notes

- 2026-12-09: Integration order puts first five minutes at step 6 (after takeoff, forward drive and bigger waves).
