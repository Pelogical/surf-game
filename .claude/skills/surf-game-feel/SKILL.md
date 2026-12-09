---
name: surf-game-feel
description: SURF.EXE game feel and maneuver feedback. Use when making a turn, pump, air, landing, barrel or wipeout feel powerful (event-to-response mapping, intensity scaling, hit-pause, camera punch, spray, HUD pops, timing of feedback).
---

# Game feel and maneuver feedback

Owner: thread "Direct game feel, animation and audio" (camera outside takeoff, VFX/spray, audio mix, haptics,
in-ride HUD look, ride-end feedback). Gameplay emits events; feel consumes them. Renderer, camera, effects and audio
read simulation state and never write it (AGENTS.md).

## Architecture to build on (PR 34, `feel/feedback-bus`)

- `SurfRide/Feel.swift` **FeelDirector** + `data/feel.json`: one gameplay event -> a **beat** with power 0..1
  (weights at time of writing: trick tier .35, speed .35, wave size .15, momentum .15) -> one coordinated response:
  sound(s) with rate wobble, one intensity-scaled haptic, `RideScene.punch` camera, `RideScene.sprayBurst`
  (fan / lip / landing), HUD pop rank.
- `GameScene.play(_:)` is the only ride-feedback player. Do not trigger haptics or sounds from anywhere else.
  Barrel haptics stay in `BarrelHaptics`.
- Notes and device checklist: `briefs/game-feel.md` (on the PR 34 branch until it merges).

## The turn rhythm (decided, every turn)

**Build momentum -> compress -> engage rail -> whip -> brief regather -> extend and drive away.** The pause sits
*after* the swing, never in the middle. Haptic and small camera effect land at the end of the turn, stronger for
more powerful turns. After letting go the board holds its heading briefly. Input for the next trick is accepted as
the current one ends (linking).

## Production methods

- **Scale everything by one power value.** A small redirect and a full-rail snap must differ in spray count, spray
  speed, sound layer, haptic intensity/sharpness and camera punch. One flat value for all is the most common feel bug.
- **Anchor effects to the art.** Spray leaves the rail on the side that is engaged, from the tail at release; lip
  spray comes off the actual lip; landing spray at the board contact point. Effects that float off the rider look cheap.
- **Particles obey water.** Spray arcs and falls back, mist fades, nothing pops out of existence; splashes only where
  board meets water.
- **Camera reacts, HUD never shakes.** Use squared-trauma shake that decays per frame with the largest event winning
  (max, not sum), a short zoom punch for big moments, and ease by `1 - exp(-k*dt)` so 60 vs 120 Hz behave the same.
- **Hit-pause and slow motion are rewards.** Reserve them for barrel pull-in (decided slow motion) and the biggest
  landings; keep them short and only if the frame rate is steady.
- **One reward text at a time.** At most the small trick pop plus one headline; queue the rest as sound, counter bump
  or edge flash. Never show repeated zero-value trick feedback. Pops must not cover the surfer or barrel geometry.
- **Show state on the thing it changes.** Momentum building should read on the rider and board (stance, spray,
  wake) and in the bar's smooth fill, not as numbers.
- **Restraint.** A powerful maneuver needs the right two or three effects at the right moment, not five unrelated ones.

## Common mistakes found so far

- Camera kick applied to a renderer that is not on screen (old view) so the approved view got no reaction.
- Double haptics (barrel and wipeout fired from two places).
- Haptics not intensity-scaled; haptics ignoring the settings toggle.
- One voice per sound, so rapid events cut each other off; no voice or rate limit, so pumping becomes a machine gun.
- A visible pause in the middle of the swing (reads as lag).
- Rewarding pump spam with feedback that sounds like success.

## Quality bar

- With sound off and eyes on the rider only, an observer can say which of trim / pump / small turn / big snap /
  air / barrel is happening.
- The strongest moments (big snap, landing, barrel exit) are clearly above everything else in sound, haptic and camera.
- Ordinary trimming is calm: no continuous haptics, no constant pops, the ocean audible.

## Testing

- Linux: `FeelTests` (dispatch `swift-core.yml` on the branch; ~2 min) for event -> beat -> response tables.
- Simulator motion: `ios-capture` tapes (`game/capture/tapes`, e.g. turns-bs, airs-fs, barrel-newport-fs/bs,
  loop-after-fs) on `integration/rc` and on the branch; compare the published `qa/screens/<branch-dashes>` clips.
  Judge animation in motion at normal speed, plus a slowed copy for analysis, never from stills alone.
- Device: haptics and thumb feel cannot be judged in the simulator. Give Jack a short, specific device checklist
  (three to five items) with the build number.

## References

- `briefs/decisions-brief.md` s4 (turn rhythm, haptics, floater, lip spray), s0a.
- `/mnt/project-files/knowledge/claude/SURF.EXE camera and animation brief.md`.
- Pattern sources reviewed 2026-12-09 (ideas only, nothing installed): Xyloforge/claude-game-skills
  `game-detail-bar` sections 1-2 (MIT); bindaksu/gamedev-skills `gamedev-game-feel-designer` (MIT).

## Field notes

- 2026-12-09: Audit fixed in PR 34: camera kick on hidden renderer, double haptics, unscaled haptics, BarrelHaptics
  ignoring settings, one voice per sound.
