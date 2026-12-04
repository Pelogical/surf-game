# AGENTS.md — SURF.EXE production rules

Read this before changing anything on the `production` branch.

## Owner overrides (read first)

The project owner has changed direction since the kickoff documents were written. These are recorded in
`briefs/owner-direction-2026-12-04.md` and win over the constraints below where they conflict:

- Free steering is back: the game is one-thumb free carving (`prototype/sim/free.js`, `data/free.json`).
- The shipped game is a native iOS app in Swift + SpriteKit (`/game`), not Godot. The rules must stay
  translatable line by line to Swift; `tests/fixtures/free/` is the cross-language contract.
- A change to free-carve results must regenerate `tests/fixtures/free/` (`node tools/make-free-fixtures.mjs`)
  and update `game/SurfCore` in the same commit.

## Authoritative documents (highest first)

1. `briefs/surf-exe.md` — Consolidated Game Brief, December 4 2026, decisions D1–D15.
   **Status: not yet in the repository.** It must be added verbatim by the project owner
   (see `briefs/README.md`). Until it is, nothing in `/data` or `/prototype` may be
   described as conforming to it.
2. `briefs/engineering-addendum-01.md` — clarifications to the brief.
3. `briefs/production-kickoff-01.md` — scope and order of the first production package.
4. `briefs/sim-contract.md` — the simulation contract (units, update order, PRNG, replay).
   This is the document the Godot port is written against.
5. `briefs/godot-handoff.md` — native handoff plan.

If two documents disagree, the higher one wins and the disagreement is reported, not
silently resolved.

## Project constraints

- One-thumb input only: hold, aim, release, tap, hold-in-air, hold-in-tube.
- Basic riding is automatic. The wave creates opportunities; the player times responses.
- Newport is the starting destination.
- Permanently removed from production: longboarding, Doheny, free steering, manual
  balance, abstract Flow currency. They stay in the historical lab prototype.
- The historical prototype (repo root + `lab/`) and its Vercel deployment are preserved.
  Do not edit, move or delete root `index.html`, `engine.js`, `engine.test.js`.
- The simulation is fixed 60 Hz, integer-only, dependency-free, and must stay
  translatable to GDScript line by line. No floats, no `Math.random`, no `Date` in
  `prototype/sim/`.
- Renderer, camera, effects and audio read simulation state and never write it.
- Speed (0–100) maps to a defined track velocity and is the only source of board
  displacement. No position clamps or teleports; maneuvers are trajectories from the
  current state.
- Gameplay parameters live in `/data`, not in code. New moves must not need new
  case-specific code.
- Bots submit ordinary inputs only.

## Layout

| Path | Purpose |
| --- | --- |
| `/briefs` | Authoritative product and engineering documents |
| `/data` | Versioned gameplay content (JSON) |
| `/tools/wavegen` | Deterministic wave generation and batch validation |
| `/game` | Native iOS game: `SurfCore` Swift rules package; app target to come |
| `/lab` | Archived copy of the historical browser prototype |
| `/prototype` | Production gameplay experiments (sim, bots, browser graybox) |
| `/tests` | Automated tests and portable fixtures |
| repo root | Live historical prototype entry point (Vercel serves it) |

## Testing expectations

- `npm test` must pass before every commit that touches `/prototype/sim`, `/data`,
  `/tools` or `/tests`.
- `npm run validate-data` must pass before every commit that touches `/data`.
- A change that alters simulation results must bump `simVersion` in `data/sim.json`
  and regenerate fixtures with `npm run fixtures`; the fixture diff is part of the commit.
- Report results in four separate categories and never merge them:
  automated tests, mocked interface tests, actual browser tests, actual human/device tests.
- Never claim mobile performance or human gameplay validation that was not measured.
- Bot batches are mechanical validation, not proof of feel. Report failing gates as
  failing; do not tune bot scores or grant bots hidden advantages.
- Tune against development seeds only; report against held-out seeds.

## Milestone gates

- M0 (mechanical validation) targets are defined in the Consolidated Game Brief.
  Until that document is in the repo, batch reports list measured values with no
  pass/fail verdict.
- Do not merge `production` into `main` or change the default deployment without the
  project owner's explicit approval.

## Prohibited scope expansion

Do not start: career implementation, shop, accounts, backend, networking, finished
character art or modelling, large-scale environments, additional playable breaks beyond
Newport and the isolated tube scene, or a native Godot project larger than what has tests.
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
