# AGENTS.md — SURF.EXE production rules

Read this before changing anything on the `production` branch.

## Authoritative documents (highest first)

1. `briefs/decisions-brief.md` — the consolidated owner decisions. **It wins over every other document,
   including this one, on any conflict.** Its labels matter: build to *Decided*; ask before building on
   anything listed under "Things Claude is unsure the owner wants".
2. `briefs/owner-direction-2026-12-04.md` — day-by-day record of the owner's direction.
3. `briefs/surf-exe.md` — Consolidated Game Brief, December 4 2026, decisions D1–D15.
   **Status: not in the repository** (see `briefs/README.md`), and the decisions brief records that it is
   unknown whether it still governs anything. Nothing may be described as conforming to it.
4. `briefs/engineering-addendum-01.md` — clarifications to that brief.
5. `briefs/production-kickoff-01.md` — scope and order of the first production package.
6. `briefs/sim-contract.md` — the simulation contract (units, update order, PRNG, replay).

Documents 3–6 predate the owner's change of direction; where they disagree with 1 or 2 they are out of
date. Report any disagreement; do not silently resolve it.

## Platform

- The game is a native iOS app in Swift + SpriteKit (`/game`), played in portrait. Not a web wrapper.
  `ios-wrapper/` is only a stopgap for putting a build on the owner's phone.
- **Native only (owner, 2026-12-08).** Swift is the gameplay source of truth; browser code (`/prototype`, `lab/`,
  `tools/art/pixel-look/*`) is reference only and new gameplay is not added to it. See `briefs/native-production-plan.md`
  and, for branches and file ownership, `INTEGRATION.md`. Every Swift change is compiled and tested by the
  `ios-native` workflow (`game/ci/README.md`).
- The browser prototype in `/prototype` was the tuning bench. The free-carve rules (`prototype/sim/free.js`,
  `data/free.json`) are ported to `game/SurfCore`; `tests/fixtures/free/` is the cross-language contract.
- A change to free-carve results must regenerate `tests/fixtures/free/` (`node tools/make-free-fixtures.mjs`)
  and update `game/SurfCore` in the same commit.
- The Xcode project is generated from `game/project.yml` with XcodeGen and is not committed.
- Bundle ID `com.pelogical.surfexe`. Do not submit anything to App Store Connect without the owner's
  explicit approval.

## Project constraints

- One-thumb free carving: the touch point is neutral, dragging steers, flicks are tricks
  (decisions brief, section 4). A second finger is the hand drag today.
- It should not feel automatic, and the surfer can fall. A soft assist keeps them connected to the wave.
- **Operation One More Wave (owner, 2026-12-09)**: "Easy to surf. Difficult to rip." No interactive lineup or wave
  catching; every ride starts with a short cinematic takeoff on the real wave; one-thumb lateral control; automatic
  forward drive and pocket assistance; momentum is a reserve separate from velocity; rhythm pumping after ~two cycles;
  bigger waves (6-8 ft standard). Decisions brief section 0a. Where old fixtures enforce behaviour this changes, set
  new native baselines instead of preserving the old behaviour.
- Internal TestFlight uploads are approved (`.github/workflows/testflight.yml`); public App Store submission is not.
- Five board classes (owner, 2026-12-08): shortboard, fish, midlength, longboard, gun. Only the class changes how a
  board rides. Starters: shortboard, fish, longboard; midlength and gun are earned. See decisions brief section 0.
- Newport is the starting destination.
- Removed from production: Doheny, manual balance, abstract Flow currency. They stay in the historical
  lab prototype. Ideas listed as replaced in the decisions brief (section 15) are not revived without asking.
- The historical prototype (repo root + `lab/`) and its Vercel deployment are preserved.
  Do not edit, move or delete root `index.html`, `engine.js`, `engine.test.js`.
- The simulation is fixed 60 Hz, integer-only, dependency-free, and must stay
  translatable to Swift line by line. No floats, no `Math.random`, no `Date` in
  `prototype/sim/`.
- Renderer, camera, effects and audio read simulation state and never write it.
- Board displacement comes from speed, with no teleports; maneuvers are trajectories from the current
  state. The decided exceptions in free carving: each animation covers a fixed distance in a fixed time,
  and the surfer cannot get further ahead of the white water than the forward limit.
- Gameplay parameters live in `/data`, not in code. New moves must not need new
  case-specific code.
- Bots submit ordinary inputs only.

## Skills and specialist agents

Project skills live in `.claude/skills/` (index and how cloud threads load them: `.claude/README.md`). Check out
`integration/rc` (or a branch from it) before registering the repository so they load. When you learn something
durable (a technique that worked, a defect seen twice, a tool fact, a decision of Jack's that changes how something is
built), add a dated field note to the matching skill, as `.claude/skills/surf-skill-upkeep/SKILL.md` describes.

## Code Review Rules

Independent review is required for gameplay, camera/rendering, save, economy/monetization and release-engineering
changes; the implementing agent is never the only reviewer (`.claude/skills/surf-independent-review`). Reviewers:

### Rules and determinism
- Simulation stays integer-only and deterministic; flag floats, randomness or wall-clock time in `game/SurfCore` rules.
- A change to default play bumps `gameRulesVersion` (data/free.json); a change to reference results regenerates fixtures.
- Renderer, camera, effects and audio never write simulation state.

### Input and feel
- Test with real phone input semantics (ThumbGesture / PhoneThumb), including natural thumb drift, arcs and lifts.
- New gameplay behaviour has an A/B switch (Graphics Lab or launch argument) so Jack can compare on device.

### Evidence
- A skipped test, a missing artifact or a filtered-out frame range is not a pass. Visual baselines are never replaced
  just because pixels changed.

## Layout

| Path | Purpose |
| --- | --- |
| `/briefs` | Authoritative product and engineering documents |
| `/data` | Versioned gameplay content (JSON) |
| `/tools/wavegen` | Deterministic wave generation and batch validation |
| `/game` | Native iOS game: `SurfCore` Swift rules package and the SpriteKit app (`App`, `project.yml`) |
| `/lab` | Archived copy of the historical browser prototype |
| `/prototype` | Production gameplay experiments (sim, bots, browser graybox) |
| `/tests` | Automated tests and portable fixtures |
| repo root | Live historical prototype entry point (Vercel serves it) |

## Testing expectations

- `npm test` must pass before every commit that touches `/prototype/sim`, `/data`,
  `/tools` or `/tests`.
- `npm run validate-data` must pass before every commit that touches `/data`.
- `swift test --package-path game/SurfCore` must pass before every commit that touches `/game` or the
  free-carve rules or data. Changes to the app also need its simulator tests (`game/README.md`).
- A change that alters simulation results must bump `simVersion` in `data/sim.json`
  and regenerate fixtures with `npm run fixtures`; the fixture diff is part of the commit.
- Report results in four separate categories and never merge them:
  automated tests, mocked interface tests, actual browser tests, actual human/device tests.
- Never claim mobile performance or human gameplay validation that was not measured.
- Bot batches are mechanical validation, not proof of feel. Report failing gates as
  failing; do not tune bot scores or grant bots hidden advantages.
- Tune against development seeds only; report against held-out seeds.

## Milestone gates

- M0 (mechanical validation) targets were defined in the Consolidated Game Brief.
  Until that document is in the repo, batch reports list measured values with no
  pass/fail verdict.
- Do not merge `production` into `main` or change the default deployment without the
  project owner's explicit approval.

## Prohibited scope expansion

Owner decision 2026-12-07: build the full game, career, packs and store included ("Full game: career, packs,
store"). Those three are now in scope; build to the decisions brief and ask about its section 14 items first.
Still do not start: accounts, backend, networking, finished
character art or modelling, large-scale environments, additional playable breaks beyond
Newport and the isolated tube scene, or native app features larger than what has tests.
Do not invent animations, art or content; mark unimplemented content explicitly
(`"status": "unimplemented"` or `"awaiting_brief"`).

If an implementation decision materially changes the creative direction, stop and flag it.

## Reporting requirements

Every delivery report includes: playable URL (a real playable page, not a dashboard),
branch and commit, files changed, architecture decisions, differences from the brief,
provisional tuning, test commands with actual output, failed tests, deployment status,
evidence (fixtures, replays, validation tables), and one recommended next step.

## Versioning rules

- `data/sim.json: simVersion` — semantic version of simulation behaviour.
- `data/manifest.json: dataVersion` — version of gameplay content. The content hash
  (FNV-1a 32 over the canonical JSON of all content files) is computed, not hand-written.
- Replays record `simVersion`, `dataHash`, and embed the full WaveRecord. A replay is
  only guaranteed against the same `simVersion` + `dataHash`; see `briefs/sim-contract.md`
  for the archival strategy.
- WaveRecords carry `generatorVersion`. The selected, ridden and replayed wave are one
  record with one id.
- Small, meaningful commits.
