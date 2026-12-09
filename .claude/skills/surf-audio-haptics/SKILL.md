---
name: surf-audio-haptics
description: Audio and haptics for SURF.EXE. Use when adding or mixing sound effects, music, ambience, the ocean bed, AHAP haptic patterns, intensity scaling, voice limits, audio session behaviour, or licensing records for sounds.
---

# Audio and haptics

Owners: game-feel lead (mix, haptics, ride sounds); WS05 assets (`art/production/audio/**`, `art/production/haptics/**`).
Runtime: `SurfAudio` in `game/App/FrontEnd/MenuAudio.swift` (cues, tracks), ride feedback through
`GameScene.play(_:)` and FeelDirector (`data/feel.json`, PR 34); barrel haptics in `BarrelHaptics`.
Assets: `art/production/audio/audio.json`, `.../music`, `.../sfx`; haptics `art/production/haptics/*.ahap` +
`haptics.json` (event -> pattern map). Audio is fully synthesized today (`art/production/LICENSES.md`).

## Sound design targets (One More Wave 4.10-4.11)

- Distinct sounds for: incoming wave, paddling, pop-up, rail engage, trimming, pumping, speed build, bottom turn,
  snap, carve, spray, air release, landing, barrel entry, barrel interior, barrel exit, whitewater, wipeout, ride
  complete. The player should hear the difference between quiet trim, generating speed, hitting a section and being
  inside a barrel.
- The ocean is the bed of the mix. Music complements, never drowns the wave; music and SFX volumes are independent.
- Original or properly licensed free assets only, every source recorded.

## Haptic hierarchy

| Level | Events |
| --- | --- |
| Light, sparse | first touch, rail engage, pump stroke (once per cycle), small turn end |
| Medium | pump recognised, momentum milestone, takeoff done, floater, clean landing |
| Strong | big snap/gouge end, barrel pull-in and exit, heavy landing, wipeout, important reward |

No continuous haptics just because the rider moves. One haptic per event, scaled by the event's power; respect the
haptics setting everywhere (including barrel haptics).

## Production methods

- **Variation:** 2-3 takes or a synthesis seed per event, slight pitch/rate wobble, layered intensity (body +
  transient + spray tail) chosen by power.
- **Mix discipline:** a global voice limit and per-sound rate limit; quieter mix for frequent sounds; duck music for
  big moments and menus; ambience loops per condition (`ocean_muffled_loop` inside barrels).
- **Audio session:** `.ambient` with `.mixWithOthers` so the player's own music keeps playing; pause on
  interruption/background and resume cleanly; one `AVAudioEngine` with pooled players, no per-play allocation on the
  main thread.
- **Haptics:** Core Haptics AHAP with intensity/sharpness parameters set from the beat power; prepare engines ahead;
  handle engine reset/stopped callbacks.
- Regenerate with `python3 tools/art/production/build_all.py`; revert unchanged non-deterministic `.caf` output
  before committing.

## Common mistakes

- Identical effect on every repeat at full volume (pumping becomes a machine gun).
- Haptics that ignore settings or fire twice from two systems.
- Music that masks the surf; reward stingers that interrupt the loop.
- Sounds downloaded without a licence record.

## Testing

- Unit tests for event -> cue/haptic mapping (FeelTests). The simulator plays audio in captures but has **no
  haptics**; haptic and loudness judgement is device-only (Jack). Give him 3-5 specific things to feel per build.
- Listen to a full multi-wave session capture: does anything become irritating?

## Field notes

- 2026-12-09: New synthesized SFX in PR 34: rail_engage, landing_heavy, barrel_enter, kick_out, ocean_muffled_loop;
  haptics rail_engage, pump_on, momentum_up, kick_out.
- As of 2026-12-08 nobody had heard the audio or felt the haptics on a device.
