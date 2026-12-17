# SURF.EXE: pulling the release candidate on your Mac

Living document, kept up to date by the integration workstream (WS06). Runbook updated 2026-12-08; production state 2026-12-14 is in `PRODUCTION_STATUS.md` and `docs/production/HANDOFF.md`. The table in section 2 is the 2026-12-08 snapshot (Newport-only). Current rc is free movement at Lower Trestles (`afe238d`). The beta candidate adds the four-door free-surf menu on `cursor/trestles-beta-2ec8`.

## 1. Get it running (about 10 minutes)

```sh
cd ~/Projects/surf-game
git fetch origin
git switch integration/rc          # first time: git switch -c integration/rc origin/integration/rc
git pull
brew install xcodegen              # skip if already installed
xcodegen generate --spec game/project.yml
open game/SurfExe.xcodeproj
```

In Xcode, pick the **SURF.EXE** scheme and your iPhone, then press Run. Signing is automatic with team 3V8DT3XBH6,
as before. To run the same checks as CI first, use `game/ci/README.md`, section "Run the same thing on a Mac".

Launch arguments for testing (Product > Scheme > Edit Scheme > Arguments):
- `-freshProfile YES`: play without loading or saving your profile
- `-skipIntro YES`: skip the Created Good intro
- `-oldRidingView YES`: switch back to the previous riding renderer, to compare it with the new v5 look
- `-classicMenus YES`: the old text menus and results screen instead of front end v2

Your profile is saved in the app's Application Support folder as `SurfExe/profile.json`, with a last-good copy in
`profile.backup.json`.

## 2. What's in this build

Status words: **Implemented** (code written), **Compiled** (builds in CI), **Tested** (automated tests pass in CI;
simulator only), **Owner-approved** (you played it and said yes). Feel, haptics and performance on a phone are only
known once you've played it.

| Area | Status | Notes |
| --- | --- | --- |
| Board classes: shortboard, fish, midlength, longboard, gun ride differently (SurfCore) | Tested | PR 5; Linux rules tests + Mac compile/unit/UI on ci/batch-1 |
| Career: top-2 contest clear, 0-10 wave scale, earned free packs, journeys | Tested | PRs 9, 15 |
| Collection, packs, shop, riding styles; earned packs, style trials; money code present but dormant | Tested | PRs 7, 17; no real-money purchases anywhere |
| Production art, audio, haptics; in-water cosmetics on the rider | Compiled | PRs 8, 19; looks need your eyes on device |
| Save integrity (backup, corrupt and newer saves set aside) | Tested | PR 13 |
| Performance: launch, riding CPU/memory tests; app size in CI summary | Tested | PR 14 |
| Seeded capture mode, cross-system journeys, QA log | Tested | PR 18; `game/qa/POLISH-LOG.md` |
| Privacy manifest check | Tested | PR 16 (`release-readiness` workflow) |
| Release device build (unsigned, what an archive compiles) | Compiled | green on integration/rc 93bc760 after packages declared iOS 16 (ec35109) |
| Front end v2: title, main menu, Free Surf loop (score card, next wave automatically), My Surfer, Shop, Career | Tested | PR 10; simulator journeys in CI |
| New v5 riding view (lighter than the old one: ~135% vs ~157% sim CPU, 59 vs 63 MB) | Tested | PR 11 |
| Takeoff and wave catching (lineup, judge, cues), 0-10 judged scale on popups and score card | Tested | PR 12 |

Latest simulator screenshots: branch `qa/screens/integration-rc` (refreshed by every integration push).
| Owner-approved | none yet | everything above waits on you playing it |

## 3. Decisions made without you (all reversible)

| Decision | Why | Where |
| --- | --- | --- |
| Native CI on GitHub's hosted Macs (free for this public repo), simulator only, unsigned | Build and test while you're away | `.github/workflows/ios-native.yml` |
| `integration/rc` as the one branch to pull; `production` untouched until you approve | Keep `production` as your known-good | `INTEGRATION.md` |
| Your 2026-12-08 decisions recorded as section 0 of the decisions brief | One source of truth for every workstream | `briefs/decisions-brief.md` |
| Vercel previews switched off for `integration/rc` and branches cut from it (`vercel.json`); `main` still deploys the prototype | Dozens of PR branches hit the free plan's 100 deployments a day, and previews of the old browser prototype aren't useful now | `vercel.json` |
| Saves keep a last-good backup; a broken or newer-version save is set aside, never deleted | Never lose progress | PR 13 |

## 4. Known issues and what to look at first

Every defect, its owner and its state: `game/qa/POLISH-LOG.md`. What to try first on your phone:

- Free Surf takeoff: tap to paddle, hold to pop up (PR 27). Try the timing first; it is provisional.
- Feel, haptics, audio mix, heat and frame pacing have only been checked in the simulator.
- All feel numbers (steering, takeoff timing, barrel) are provisional until you've played them.

## 5. Not done, on purpose

- No App Store Connect upload, TestFlight build or signing in CI: that needs your approval (`game/SHIPPING.md`).
- No real-money purchases or live product ids: the store runs on earned coins only.
- Newport is the only playable break.
