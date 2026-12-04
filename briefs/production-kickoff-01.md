# SURF.EXE — Production Kickoff 01
## Architecture, browser graybox and deterministic gameplay foundation

You are the implementation engineer for SURF.EXE, working with the project owner and ChatGPT as the game-design and technical-review partner.

Repository: https://github.com/Pelogical/surf-game

Use the December 4, 2026 Consolidated Game Brief as the authoritative product specification, including decisions D1–D15.

The project owner has approved the transition into production.

We are starting work now, before the owner has access to their personal development computer. Complete as much meaningful implementation and testing as the available cloud environment permits without requiring local software installations.

This is not a research assignment. Begin implementing.

## 1. Creative mandate

SURF.EXE is a one-thumb, 2.5D high-performance arcade surfing game.

The primary gameplay reference is Ski Safari.

Warped Kart Racers informs speed, loading, release, acceleration and satisfying feedback.

Pixel Pro Golf informs career structure and progression.

The game must feel smooth, responsive, accessible and satisfying. It must not feel like a surfing simulator or a collection of isolated physical controls.

The wave creates opportunities. The player chooses and times their response.

Basic riding is automatic.

The player holds, aims, releases, pumps, rotates and stalls.

Newport is the starting destination. Longboarding, Doheny, free steering, manual balance and abstract Flow currency are permanently removed from the production game.

Do not remove these from the historical browser prototype.

## 2. Engineering addendum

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

## 3. Work package A: Repository preparation

Inspect the current repository before making changes.

Record:

- Current default branch.
- Current commit SHA.
- Existing file structure.
- Current deployment configuration.
- Existing tests and their status.

Preserve the existing browser prototype and its working deployment.

Do not overwrite, delete or silently migrate the historical game.

Create a dedicated production branch.

Establish the intended structure:

/briefs
/data
/tools/wavegen
/game
/lab
/prototype
/tests

Purpose:

- /briefs: authoritative product documentation and historical specifications.
- /data: versioned gameplay content.
- /tools/wavegen: deterministic wave generation and validation tools.
- /game: eventual native Godot project.
- /lab: historical browser prototype.
- /prototype: new production gameplay experiments.
- /tests: portable simulation fixtures and verification.

If moving existing files would break the current Vercel deployment, leave the existing entry point intact and archive it safely.

Add the consolidated brief verbatim as /briefs/surf-exe.md.

Add this engineering addendum separately.

Create an AGENTS.md defining:

- Authoritative documents.
- Project constraints.
- Testing expectations.
- Milestone gates.
- Prohibited scope expansion.
- Reporting requirements.
- Versioning rules.

Do not assume approval to merge the production branch or change the default deployment.

## 4. Work package B: Shared gameplay rules

Before building the full wave generator, implement a minimal deterministic rules engine that the browser prototype and validation bots can both use.

The purpose is to avoid building a generator against fictional or duplicated gameplay rules.

Use a dependency-free, portable implementation suitable for eventual GDScript translation.

The browser graybox may use JavaScript modules.

It is acceptable for the browser renderer to be throwaway code. The simulation contract, data definitions and replay fixtures are not throwaway.

Implement:

- Fixed-step simulation.
- Automatic down-the-line movement.
- Actual speed-driven displacement.
- Soft face-position control.
- Loading over the proposed 0.8-second interval.
- Continuous aiming.
- Release timing.
- Carve and snap trajectories.
- Simple aerial launch, rotation and landing.
- Tube entry, depth, micro-pumps and hand-drag.
- Recovery.
- Buffered maneuver links.
- Speed gains and losses.
- Chain and variety scoring.
- Foam progression.
- Ride completion.
- Input recording and replay.

Keep parameters in data files.

Expose simulation events for rendering and feedback, such as:

- load_started
- load_updated
- maneuver_released
- maneuver_grade
- maneuver_landed
- air_started
- air_landed
- tube_entered
- tube_pumped
- tube_exited
- chain_updated
- speed_changed
- wave_finished

Do not implement the full career, shop, accounts or backend.

## 5. Work package C: Playable browser graybox

This is the highest-priority visible deliverable.

Build a new browser experiment separate from the old physics laboratory.

Include:

### Scene 1: Newport

One representative performance wave with:

- An open wall.
- A bowl.
- A ramp-like lip.
- A crumbling section.
- An end closeout.

The player should perform turns and basic aerials.

### Scene 2: Tube experiment

An isolated hollow performance wave used to test:

- Bottom-turn entry.
- Low-line release.
- Tube depth.
- Micro-pumping.
- Holding to stall.
- Pocket pace changes.
- Clean exits and clips.

This is a research scene, not a declaration that all Pipeline production content is complete.

### Controls

No permanent visual buttons or joystick.

Support:

- Press and hold to load.
- Continuous vertical drag to aim.
- Release to execute.
- Short taps to pump.
- Hold in the air to rotate.
- Release to prepare for landing.
- Tap inside the tube to micro-pump.
- Hold inside the tube to slow down.

Desktop testing:

- Space represents touch.
- Up and Down adjust aim.
- R restarts.

Use pointer events and track pointer identity.

Handle touch cancellation, focus loss, screen resizing and rapid taps correctly.

Support landscape phone browsers.

Test two selectable control interpretations:

A. Continuous analog aim with soft contextual zones.

B. Discrete low, middle and high targets with smooth transitions.

Also provide adjustable soft-track generosity in a developer-only settings panel.

The normal gameplay experience must remain clean.

### Presentation

Do not spend time producing finished character art.

Use simple, readable shapes and a low-poly wave.

However, prioritize:

- Clear crest and trough.
- Visible wave curvature.
- Readable incoming sections.
- A recognizable barrel opening.
- A consistent, down-the-line camera.
- Visible acceleration.
- Smooth maneuver trajectories.
- Simple directional spray.
- Clear landing feedback.

Do not use debug text as a substitute for showing the wave's shape.

Include an optional timing ring and diagnostic overlay.

Provide a direct playable browser link if deployment is available.

Do not confuse a deployment dashboard with a playable URL.

## 6. Work package D: Data foundation

Create first-draft versioned JSON definitions based on the consolidated brief.

Include:

- Breaks.
- Wave sections.
- Moves.
- Move modifiers.
- Combo recipes.
- Career tours.
- Events.
- Equipment classes.
- Cosmetic categories.

All nine breaks may exist as data.

Only Newport and the isolated tube scene should be implemented as playable environments during this work package.

Each move definition should support:

- Stable identifier.
- Family.
- Unlock condition.
- Valid or preferred section types.
- Load range.
- Timing window.
- Speed requirement.
- Speed cost.
- Speed return.
- Duration.
- Path definition.
- Animation reference.
- Modifiers.
- Link eligibility.
- Scoring.
- Camera and effect references.

Do not fabricate completed animations, art or content.

Mark unimplemented content explicitly.

Provide schema validation and cross-reference checks.

Data definitions must be extensible without adding case-specific logic for every new move.

## 7. Work package E: Wave generation and bots

After the shared riding rules exist, implement the first version of the wave-generation tool.

Use the WaveRecord invariant:

The selected wave, ridden wave and replayed wave share one persistent identity and definition.

Generate:

- Variable wave heights.
- Correlated groups where appropriate.
- Section lengths.
- Section shapes and opportunities.
- Sweet spots.
- Timing windows.
- Hollow-section pace changes.
- End closeouts.

Ensure section spacing takes account of actual maneuver preparation, arrival time, execution and linking.

Do not assume every generated sequence is surfable simply because nominal sweet-spot ticks are separated.

Implement three bots using the same rules engine as the player:

- Perfect.
- Expert.
- Novice.

Bots must submit ordinary player inputs.

They must not modify speed, position, scores or simulation state directly.

The Expert and Novice bots should operate with explicit, seeded timing-error models and defined read accuracy.

Document their knowledge of upcoming sections.

Use separate development seeds and held-out evaluation seeds.

Do not tune solely against a fixed collection of test waves.

Run the initial Newport and tube test batches.

If the rules engine supports the remaining break definitions adequately, extend the automated validation to all nine data-only breaks.

Report the consolidated brief's M0 targets, including:

- Perfect-bot finish rates.
- Novice-bot finish rates.
- Expert-to-Novice score ratios.
- Timing distributions.
- Speed distributions.
- Maneuver counts.
- Tube outcomes.
- Unplayable seeds.

A bot test is a mechanical validation tool, not proof of game feel.

Do not force the reported numbers to pass by manipulating bot scores or granting hidden advantages.

If a gate fails, report the actual results and explain why.

## 8. Testing requirements

At minimum, test:

1. Identical inputs produce identical simulation results.
2. Replay reproduces the original final score and checksum.
3. Actual progress increases with travel speed.
4. Maneuvers enter and exit without teleportation.
5. No-input Newport rides ordinarily finish.
6. Short taps generate appropriate speed gains.
7. Holding loads a move.
8. Changing aim changes the trajectory.
9. Incorrect timing produces weaker results.
10. Successful release creates visible acceleration.
11. Wrong-section maneuvers remain responsive.
12. Air rotation and landing inputs work.
13. Tube pumping changes visible pocket position.
14. Holding in the tube produces a stall.
15. The foam can overtake a slow surfer.
16. Input buffering and links work.
17. Touch cancellation cannot leave a permanent held input.
18. Camera and effects do not change simulation outcomes.
19. Repeated maneuvers receive the intended variety penalty.
20. Wave and move data references are valid.

Separate automated tests, mocked interface tests, actual browser tests and actual human/device tests in your reporting.

Do not claim mobile performance or human gameplay validation unless it has actually been measured.

## 9. Prepare for Godot

Create a concise production handoff document covering:

- Recommended Godot project structure.
- Simulation module boundaries.
- Coordinate conventions.
- Numeric units and fixed-point arithmetic.
- PRNG specification.
- Gesture state machine.
- Wave geometry interface.
- Animation trajectory contract.
- Camera director interface.
- Replay format.
- Data-loading strategy.
- Cross-language parity tests.
- Initial asset requirements.

Do not require Godot to be installed to complete this preparation.

Do not choose a specific engine version without checking the current stable release when the actual project is initialized.

Do not create a large untested native project merely to demonstrate progress.

## 10. Execution order and stopping rules

Work in this order:

1. Inspect and preserve the existing repository.
2. Establish production documentation and shared data contracts.
3. Implement the minimal simulation.
4. Produce the playable browser graybox.
5. Run gesture, movement and replay tests.
6. Implement the wave generator and bots against the same rules.
7. Prepare remaining data definitions and native handoff documentation.

Use small, meaningful commits.

Prioritize a playable graybox over completing the full catalogue.

Do not begin career implementation, networking, finished character modeling or large-scale environment development.

If an implementation decision materially changes the creative direction, flag it instead of silently redefining the game.

If you cannot complete a work package in the available environment, complete the preceding verifiable work and identify the blocker.

## 11. Required delivery report

Return:

### Playable build

- Direct playable URL.
- Exact branch and commit.
- Instructions for desktop and touchscreen testing.
- Known limitations.

### Engineering report

- Files created or changed.
- Architecture decisions.
- Differences from the consolidated brief.
- Provisional tuning choices.
- Test commands.
- Actual test outputs.
- Failed tests.
- Deployment status.

### Evidence

- Screenshots or recordings of the graybox where the environment permits.
- Representative replay files.
- Deterministic test fixtures.
- Wave-validation tables.
- Examples of generated WaveRecords.

### Next step

Identify the single most important issue for the project owner to evaluate through gameplay.

Recommend the next implementation task based on evidence, not on a desire to add more features.

The project owner and ChatGPT will review your work before the next major production package.

Begin implementation now.