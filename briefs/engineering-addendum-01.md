# SURF.EXE — Engineering Addendum 01

Source: Production Kickoff 01, section 2, reproduced verbatim. Applies as clarifications to the Consolidated Game Brief (December 4, 2026).


Apply the following clarifications to the consolidated brief.

### Movement and speed

Use a wave-relative coordinate system that separates:

- Progress down the line.
- Position across the face.
- Wave or pocket movement.
- Board travel speed.
- Airborne displacement.

The normalized 0–100 speed value must correspond to a defined travel velocity and drive actual board displacement.

It must not operate like a currency disconnected from motion.

Document the mapping and units. Clearly distinguish track speed from total world-space velocity.

Avoid a second, independent movement system that overrides speed without accounting for the resulting displacement.

The board automatically maintains an appropriate riding line. The player can bend that line smoothly.

There must be no hard gameplay walls or sudden position clamps.

Numeric safety bounds and invalid-state protection are appropriate, but they must not create visible movement discontinuities.

### Timing and spatial consistency

Sections must exist at identifiable positions on the wave.

Their sweet spots must correspond to visible opportunities.

The player's speed and movement affect when they reach those opportunities.

Do not trigger a snap, launch or tube merely because a predetermined elapsed-time marker has been reached while the surfer is elsewhere.

A WaveRecord may contain nominal section ticks for scheduling, but live timing grades must use a consistent spatial and temporal definition.

Implement predictive arrival so players release into a developing section rather than react after passing it.

Document whether timing error is measured at release, predicted arrival or actual arrival, and use one authoritative definition.

Account for the 60 Hz simulation resolution when implementing 50 ms, 110 ms and 200 ms timing windows.

### Maneuver continuity

Author maneuver paths as trajectories relative to the current wave geometry and surfer state.

Never teleport the surfer to an animation's starting coordinates.

Every move must preserve positional continuity at entry and exit.

The proposed lock durations are starting values.

Do not interpret a maneuver lock as a period during which all input is ignored.

Implement input buffering and links during the final 0.2 seconds as specified.

Every maneuver should have a responsive consequence when attempted in an imperfect location, even if the result is smaller or less valuable.

### Barrel gameplay

The barrel is a physical opportunity within the wave's geometry.

Entry follows a loaded bottom turn and low-line release.

Tube depth represents position relative to the barrel mouth and foam ball.

Micro-pumps advance the surfer relative to the moving pocket. Holding slows the surfer and allows the pocket to deepen around them.

Do not create an independent tube meter whose state disagrees with the surfer's visible location.

A simple parameterized implementation is appropriate for graybox testing.

Adaptive crouching, pig-dog posture and rail-grab animation are later features.

### Simulation and replay

Use a fixed 60 Hz authoritative simulation.

Define fixed-point numeric units, integer arithmetic, division and rounding behavior, seeded PRNG behavior, update order and event ordering.

Do not assume JavaScript and GDScript will automatically produce identical results.

Provide known-input PRNG fixtures and deterministic simulation fixtures that can be reproduced in Godot later.

The renderer, camera, effects and audio must read simulation state without modifying it.

Specify how slow motion and hit-stop affect presentation, input timestamps and simulation time.

Replay data must include:

- Simulation version.
- Data version or content hash.
- Break identifier.
- Wave identifier and seed.
- Loadout.
- Relevant gameplay settings.
- Recorded tick-indexed inputs.
- Final result and state checksum.

Preserving old replays requires preserving compatible simulation implementations and data or providing an explicit archival strategy. A version string alone is insufficient.

### Scoring

Treat the Perfect bot's score as a reference, not a proven maximum.

Test for unintended strategies that exceed the intended score ceiling, trivial repeated maneuvers and artificial combo farming.

Distinguish raw performance scores from displayed scores out of ten.

The competitive ranking rules must eventually give players equivalent scoring opportunities regardless of career progress or cosmetic ownership.

### Difficulty

A no-input Newport ride should remain safely attached and ordinarily finish with little or no score.

Advanced breaks may require more active speed management and timing.

Turns never directly cause a fall.

Mistimed turns should ordinarily result in weaker acceleration, a bog or a missed opportunity.

Falls remain possible from serious air landing mistakes, tube clips and being overtaken by the foam, subject to the brief's beginner forgiveness rules.

