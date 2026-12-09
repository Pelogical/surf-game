# Integration: release-candidate branch, ownership and merge rules

Owner of this file and of the integration branch: the native engineering / QA workstream (WS06).
Plan and backlog: `briefs/native-production-plan.md`. Native CI: `game/ci/README.md`.

## Branches
- **`integration/rc`** is the release-candidate branch. Every workstream PR targets it. It started as
  `game/progression` (PR #3, which sits on `beta/testflight-ready`, PR #2, which sits on `production`) plus the
  `ios-native` workflow. It must stay green in `ios-native` (Mac) and `surf-meta` / `swift-core` (Linux).
- Work branches: `gameplay/<topic>` (WS01), `ui/<topic>` (WS02), `career/<topic>` (WS03), `economy/<topic>` (WS04),
  `art/production-assets` (WS05), `ci/<topic>` (WS06). Branch from `integration/rc`, rebase on it before review.
- `production` and `main` are not touched. Merging `integration/rc` into `production`, and any TestFlight or App Store
  Connect upload, waits for Jack's explicit approval.

## Operation One More Wave (from 2026-12-09): leads, shared-system owners, integration order

Brief: Jack's "Operation One More Wave" (decisions brief section 0a). Four leads plus supporting threads; WS06
(this thread) integrates. The file table below still applies for anything not named here.

| Shared system | Owner (thread) | Others |
| --- | --- | --- |
| Input interpretation, steering, movement physics, forward drive, pocket assist, scoring, gameplay events (`FreeSim`, `ThumbInput`, `RideAdapter`, scoring) | **Core gameplay lead**: "Automate forward drive and pocket assist" | everyone else proposes changes through it |
| Pump detection, momentum reserve (`Rhythm.swift`, momentum fields in `FreeSim`, `data/free.json` keys `pump*`/`momentum*`) | "Refine pumping and momentum" | rebases on the core lead's FreeSim changes |
| Takeoff cutscene; lineup removal from Free Surf and Career (`GameScene` takeoff/lineup paths, `Ride/Takeoff*`) | "Replace lineup with takeoff cutscene" | |
| Wave geometry, wave sizes, procedural sections (`Wave*`, `data/waves/**`, `data/section_types.json`, `data/breaks.json`) | **Wave lead**: "Design procedural Newport waves" | wave-life physics stays with the core lead |
| Onboarding state, first session, contextual hints (`game/App/FrontEnd/**` onboarding, hint text) | **New-player lead**: "Design the first five minutes" | |
| Animation state, camera, VFX/spray, audio, haptics, HUD look (`RiderAnimator`, `RideView`, camera, `Effects`, `Feedback`, `MenuAudio`, `RideCues`) | **Game-feel lead**: "Direct game feel, animation and audio" | gameplay emits events; feel consumes them |
| CI, TestFlight, `project.yml`, specs, integration | WS06 | |

Rules for hot files: `FreeSim.swift`, `data/free.json`, `GameScene.swift`, `RideView`/camera, `MenuAudio`.
- One open PR per hot file at a time where possible; the next one rebases on `integration/rc` after the merge.
- `data/free.json`: add keys, do not rename or retune another owner's keys in the same PR.
- New behaviour behind a `data/` flag or option first (like `FreeOptions.waveLife`) so it can be compared and reverted.
- Before/after: film the same capture tapes (`game/capture/tapes`, `ios-capture` workflow) on `integration/rc` and on
  the branch; link both `qa/screens/...` branches in the PR.

Integration order (each merges when green, then the next rebases):
1. PR 30 wave life (core) -> 2. PR 31 pumping and momentum -> 3. lineup removal + cinematic takeoff ->
4. forward drive + pocket assist + lateral controls (core) -> 5. bigger waves + procedural sections ->
6. first five minutes -> 7. feel/animation/camera/audio passes (continuous, small PRs, after 3).
Independent work (wave generation tools, onboarding copy, audio assets, capture tapes) proceeds in parallel.

CI budget: PRs run compile + unit tests; add the `ui-tests` label only when a PR changes the ride or menus. Batch
integration pushes. Internal TestFlight uploads happen after a coherent green batch (push to `release/testflight`).

## File ownership (edit only your own; anything else goes through the owner)
| Area | Owner |
| --- | --- |
| `game/SurfCore/**`, `tests/fixtures/**`, `tools/wave-catching/**` | WS01 gameplay |
| `game/App/` ride side: `GameScene`, `GameSession`, `ThumbInput`, `Wave*`, `Rider*`, `Barrel*`, `Lineup*`, `Effects`, `Feedback`, `PixelCanvas`, `DebugOverlay`, new `game/App/Ride/**` | WS01 |
| `data/{board_classes,sim,free,section_types,presentation,trig_q10,lineup,wave_catching,breaks,trick_library,equipment_classes,moves,combos,move_modifiers}.json`, `data/waves/**` | WS01 |
| `game/SurfFrontEnd/**`, `game/App/FrontEnd/**`, `MenuScreens`, `GameFlow`, `GameViewController`, `PlayerProgress`, `Settings`, `StudioIntro` | WS02 menus/UI |
| `game/SurfMeta/` career side: `Career`, `FreeSurf`, `Campaign`, `Rules` (progression), `tools/progression-sim/**`; `data/{progression,campaign,career_tours,contests,events}.json` | WS03 career |
| `game/SurfMeta/` economy side: `Packs`, `Store`, `BoardCatalog`, `RidingStyles`, `Monetization`, `Collection`, `Economy`; `data/{packs,store,board_catalog,monetization,collection,cosmetic_categories}.json`, `tools/economy/**` | WS04 economy |
| `art/production/**`, `art/sprites/**`, `art/cosmetics/**`, `tools/art/**` | WS05 art/audio/haptics |
| `.github/**`, `game/project.yml`, `game/ci/**`, `INTEGRATION.md`, `AGENTS.md`, `data/manifest.json`, `briefs/native-production-plan.md` | WS06 |

Shared files, additive only: `game/SurfMeta/.../Profile.swift` (new fields optional with defaults so old saves load;
WS03 and WS04), `data/riding_styles.json` (WS01 owns body-expression fields, WS04 owns unlock and price fields).
New packages or resources in `project.yml`: put the exact lines in your PR description and WS06 adds them, or edit
`project.yml` in your PR and say so; WS06 resolves conflicts.

## Interfaces between workstreams
- WS01 -> WS02: `GameScene` exposes start(session config: break, board class, board design, stance, wave direction,
  mode), pause, resume, end, and a ride-finished callback carrying the ride summary (score, tricks, barrel, wipeout).
- WS03 -> WS02/WS01: `FreeSurfSession` (streaks, totals), `CareerRules` / heat sim; they consume ride summaries only.
- WS04 -> WS02: catalog, store, packs, quiver APIs in SurfMeta; StoreKit and ads stay protocols + local mocks.
- WS05 -> all: asset ids in `art/production/manifest.json`; code refers to ids, not paths.
- Board class ids: `shortboard`, `fish`, `midlength`, `longboard`, `gun`.

## Merge rules
1. Small PRs, one system each, into `integration/rc`. Draft until CI is green.
2. `ios-native` must compile and pass for anything touching `game/`, `data/` or `art/`. Linux package tests must pass.
3. WS06 merges (squash) once green and conflict-free; a later breakage is reverted, not patched over.
4. Every PR description says, per feature: implemented / compiled / tested / owner-approved (status words in the plan).
5. No new paid services, assets or credits. No real-money transactions, no live product ids.
