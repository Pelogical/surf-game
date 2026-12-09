---
name: surf-arcade-design
description: SURF.EXE arcade sports design. Use when deciding what a mechanic, scoring rule, attribute, board difference or ride rule should be, or judging whether a system belongs in the core loop ("easy to surf, difficult to rip").
---

# Arcade sports design for SURF.EXE

The game is a one-thumb, portrait, pixel-art arcade surfing game for iPhone. The governing principle (Jack,
2026-12-09, decisions brief section 0a) is **"Easy to surf. Difficult to rip."** Automate the dull fundamentals
(forward travel, staying near the pocket, catching the wave); give the player the expressive parts (line, rail,
turns, airs, barrels, linking, style).

## Where the truth lives

1. Newest explicit word from Jack (thread messages, then `briefs/decisions-brief.md` section 0a, then section 0).
2. `briefs/decisions-brief.md` older sections; `briefs/owner-direction-*.md` for history.
3. `AGENTS.md` and `INTEGRATION.md` for rules of work and file ownership.
Anything labelled *Proposed* is not decided. Section 14 items need asking before building on them.

## The design test for any system

Ask, in order, and write the answers in the PR:
1. Which of the eight emotional beats does it serve? (anticipation of the next wave, drop-in excitement, building
   speed, power and commitment in a maneuver, reward from clean execution, excitement at a good section,
   accomplishment, wanting another wave). None -> it does not belong in the normal loop.
2. Does it ask the player to manage something dull (speed upkeep, lineup position, distance from the foam)?
   Automate it.
3. Does it add a control? Depth comes from timing, position and execution on the same one-thumb gesture, never from
   more buttons or gesture combinations.
4. Can a first-timer enjoy it on wave one, and can a 300-ride player still improve at it? If only one of the two,
   split assistance (survival) from reward (scoring) rather than making it harder for everyone.
5. Would a real surfer recognise it? If not, is the departure deliberate and documented?

## Production methods

- **Separate survival from reward.** Assistance keeps the rider alive (forward drive, pocket assist, forgiving
  wave life); scoring, coins, XP and streak growth come only from genuine execution. Idle riding may survive a
  forgiving wave but earns nothing meaningful (`progression.json` ride.earnedMinScoreMilli, PR 36).
- **Contextual maneuvers over gesture lists.** The intent "I have speed, there is a section, I attack it" should be
  read from wave position, heading, input amplitude/timing, momentum and section type. New moves come from data
  (`data/moves.json`, `data/trick_scoring.json`), not new case code (AGENTS.md).
- **Momentum is a reserve, velocity is a position tool.** Velocity keeps the rider viable and is mostly steady;
  momentum builds slowly, is hard to lose, is spent on big maneuvers, and drops meaningfully only on real mistakes.
- **Board classes change the character of a ride, never whether you can surf.** Five classes (shortboard, fish,
  midlength, longboard, gun); express differences through turn radius, rail bite, stability, glide, pump
  efficiency, recovery, air potential and wave-size fit (`data/board_classes.json`, multipliers in Q10).
- **Attributes expand expression, not access.** Technique opens demanding maneuvers; Style opens animations without
  making the base surfer look bad; Stoke is being redesigned (set frequency, launch speed, critical sections) and low
  Stoke must never mean boring waves. Air and Nerve are not being built.
- **0-10 judging stays.** Reward execution, timing, position, power, variety and flow; never reward the assistance
  itself or repetitive meaningless movement (spam, zero-value trick pops).
- **Every option needs its own verb.** A new trick, board or section that plays the same as an existing one is
  content padding; cut it or give it a distinct use.

## Common mistakes

- Preserving an inferior mechanic because it is already built or because old fixtures enforce it. Set new native
  baselines instead (AGENTS.md).
- Inactivity timers or forced wipeouts to end idle rides (Jack rejected this; wave life must come from physics).
- Letting assistance quietly score points, pay coins or grow streaks.
- Hard locks (heading locks, rails on the face) to keep the rider forward. Use assistance plus physical recovery.
- Making upgrades a requirement for good waves or a decent-looking surfer.
- Building content outside scope: new breaks, accounts, backend, paid assets (AGENTS.md "Prohibited scope").

## Quality bar

- A first-timer is surfing within seconds and understands left/right on the thumb without reading.
- Ordinary trimming is pleasant; ripping is visibly and measurably harder and pays far more.
- Each board class has a short "this board is for..." sentence that a player could feel in one wave.
- Every scoring rule has a farming test (hands-off, spam, repeat-one-move) that earns little.

## Testing

- Scenario harness (`SurfCore/Scenarios.swift`, branch `polish/scenarios`; dispatch `swift-core.yml`, report between
  SCENARIO-REPORT-BEGIN/END) for hands-off, beginner, lateral, pump, spam personas.
- Shared bots `SurfCoreTests/RideBots.swift` (PR 36) for board x wave-size tables.
- Feel is judged on the phone by Jack. Bots are mechanical validation only; report the four result categories
  separately (AGENTS.md "Testing expectations").

## Related skills

surf-forward-drive, surf-physics-tuning, surf-touch-controls, surf-game-feel, surf-first-time-player,
surf-wave-generation, surf-gameplay-testing.

## Field notes

Dated, one or two lines each, newest last. Add through the `surf-skill-upkeep` process.

- 2026-12-09: Jack after build 3 on iPhone: interactive lineup removed, waves too small, forward speed needed too much
  attention, pocket not forgiving, momentum too twitchy. Treat as product problems, not bugs.
- 2026-12-09: Pumping is a bonus (extra acceleration and trick power), never a survival requirement.
