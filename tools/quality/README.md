# Quality gates

One registry (`gates.json`) maps each SURF.EXE quality gate to the existing CI job that produces its evidence;
`gates.mjs` evaluates a commit or PR against it and prints `surf.quality-report/1` JSON or a table. Nothing here
merges, uploads, or touches a baseline.

    node tools/quality/gates.mjs --pr 61                       # stage "pr"
    node tools/quality/gates.mjs --sha origin/integration/rc --stage rc
    node tools/quality/gates.mjs --sha HEAD --stage testflight --out report.json
    # CI: Actions > quality-gates > Run workflow (pr number, stage) -> summary + quality-report artifact

Exit 0 = every gate required at the stage passed; 1 = blocked; 2 = could not evaluate (treat as blocked).

## Rules
- A gate passes only on a completed run whose latest attempt has the job concluding `success` and each listed step
  `success`. Skipped, missing, pending, cancelled or failed evidence never passes.
- Evidence from an older commit counts only when the gate's paths are byte-identical (`*.md` ignored); the report
  names the commit, run id and attempt it came from (`inherited: true`).
- At stages `rc` and `testflight`, ios-native evidence must come from a push or dispatch on `integration/rc` or
  `production` (PR runs skip the Release device build and usually the UI tests).
- The jobs API reports a failed continue-on-error step as `success`, so job conclusions are always required.

| Gate | Required at | Evidence | Automation |
| --- | --- | --- | --- |
| compile | pr, rc, testflight | ios-native Compile (+ Release device build at rc) | enforced |
| unit_tests | pr, rc, testflight | ios-native Unit tests, surf-meta, surf-frontend | enforced |
| gameplay_invariants | pr, rc, testflight | swift-core | enforced |
| replay_compatibility | pr, rc, testflight | swift-core fixtures, quality-gates `npm test` | enforced |
| data_assets | pr, rc, testflight | quality-gates validate-data + sprites, release-readiness | enforced |
| native_simulator | rc, testflight | ios-native Simulator UI tests | enforced |
| ui_journeys | rc, testflight | same as native_simulator until per-journey results exist | partial |
| visual_regression | (not yet) | ios-capture on dispatch; no baseline comparison yet | manual |
| performance | (not yet) | budgets pending from the performance thread | not built |
| independent_review | (not yet) | PR review marker below | partial |
| release_readiness | testflight | release-readiness + TestFlight native-evidence gate | enforced |

## Independent review marker
A reviewer that is not the implementing agent records its verdict on the PR (comment or review) for the exact head
commit:

    <!-- surf-independent-review: reviewer=codex verdict=approve commit=<full or 7+ char sha> -->

Reviewers today: Codex's GitHub integration (reviews PRs when marked ready or on "@codex review"; its summary
comment's `codex-review-state:v1` for the head commit is read directly: completed with no unresolved findings passes),
`claude-independent` (a separate Claude session) and `codex` markers. `verdict=changes` fails the gate; a marker for an older commit does not count. A bot account's review of the
head commit (e.g. `chatgpt-codex-connector[bot]`) passes when APPROVED, or COMMENTED with no P0/P1 finding in the
review or its inline comments; CHANGES_REQUESTED or any P0/P1 fails.

All verdicts on the head commit are combined: any fail (a `changes` marker, Codex unresolved findings, a bot P0/P1)
wins over every pass, then any pending; one reviewer's pass never overrides another's requested changes. Checked on
PR 61 @ 7060a9a: Codex passed, claude-independent requested changes, gate = fail.
