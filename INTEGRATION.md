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
