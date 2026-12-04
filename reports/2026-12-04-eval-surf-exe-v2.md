# Evaluation: SURF.EXE, second pass (2026-12-04)

Supersedes the scorecard in `2026-12-04-eval-surf-exe.md` (same day, earlier). Open items from that report are carried forward in section 8.

## 1. Verdict

**GO**, for the simple beta only: the game as it now stands is the pivoted version from this morning (pixel view, one break, one-thumb play), every gate passes and it scores 24/35 with no 1. Adding career, upgrades and a wave ladder to the first beta drops it back to PIVOT (23/35).

## 2. Core loop

Drag one thumb to carve up and down the wave face, flick to commit a turn or air near the lip, get scored on its size and placement and be put back in the slot; go over the top or get caught by the white water and the ride ends; goal is the best score on the wave.

## 3. Scorecard

| Criterion | Simple beta | Beta + career/upgrades | Reason |
| --- | --- | --- | --- |
| Simplicity | 3 | 2 | 2D, few systems, already playable; iPhone wrapper scaffolded. Career, upgrade economy and more waves are several new systems before any player data. |
| Content cost | 4 | 4 | Waves are generated and bot-checked; turn animations still need hand-made sprite sets. |
| Virality | 3 | 3 | One-thumb portrait play matches vertical clips, but the art is placeholder and no clip has been tested. Lower anchor taken. |
| Monetization | 3 | 4 | Retry after a wipeout is a natural hook; purchase reasons (boards, animations, stats) only exist once progression does. |
| Competition gap | 4 | 4 | True Surf is still the one large title: 4.03 from 29,031 ratings, mixed sentiment, last store update May 2026 (Marlvel, Apr 2026; AppFollow, 2026). Complaints repeat: crashes, missions resetting, board prices. |
| Trend timing | 3 | 3 | Evergreen niche, not rising; no new evidence since this morning. One-thumb portrait games remain a steady editorial category (iDrop News, 2026). |
| Creator fit | 4 | 3 | Apple developer account, app record and budget are in place; art is the one weak skill. A progression economy adds a second weak area (balancing with no data). |
| **Total** | **24 / 35** | **23 / 35** | |

Existing-game notes: distance to a TestFlight build testers can judge is roughly 25–40 working days (estimate): sprites and spray, sound, load-in-and-play menu, analytics events, real-phone tuning. Reusable parts: integer rules engine, free-carve rules 0.8, wave generator and bots, 59 tests, pixel renderer in both orientations, animation/stat data model, iPhone wrapper. Sunk cost is not a criterion.

Hard gates: no third-party IP in the build (real surfers, brands not used); budget and skills fit the simple beta; no trend window to miss; niche is not saturated.

## 4. Comparables

| Title | Publisher | Launched | Position / trend | Model | Top complaints |
| --- | --- | --- | --- | --- | --- |
| True Surf | True Axis | 2018 | 4.03 from 29,031 ratings, mixed sentiment 48/100 (Marlvel, Apr 2026); updated May 2026 (AppFollow) | Free, IAP, two monthly subscriptions | Crashes; missions restart when the app closes; boards expensive, "scoring is so out of proportion" (App Store reviews) |
| YouRiding – Surf and Bodyboard | BoardScore | Sep 2022 | ~9.8K iOS installs (AppGoblin, 2026; carried from first pass) | Paid | Controls not sensitive enough; graphics (carried) |
| Alto's Odyssey | Snowman / Noodlecake | 2018 | Still on 2026 one-handed "best of" lists (iDrop News, 2026) | Premium iOS; free with ads on Android | not collected |
| Grand Mountain Adventure 2 | Toppluva | Feb 2025 | 1M downloads in first month (PocketGamer.biz, Mar 2025; carried) | Free to try, paid unlock | not collected |
| True Skate | True Axis | 2012 | ~15K monthly actives (AppGoblin, 2026; carried) | Paid plus IAP | not collected |

## 5. Gaps to exploit

1. **Stability and progress that sticks.** The leader's recent reviews are about crashes and lost mission progress. An offline game that never loses a run is a direct answer.
2. **Maneuver variety.** Named, tiered turns with their own timing (carried from first pass).
3. **Fair pricing.** Board prices remain the most repeated money complaint.

## 6. Sharpen

Keep the first beta to one wave type, score attack and best-score, and measure it. Bring in the upgrade ladder as the second build, once there is a retention number to compare it against.

## 7. Kill switch

Benchmarks: median D1 about 22%, top 10% about 40%; median D7 about 4%, top 10% about 12% (GameAnalytics via InvestGame, Jan 2026). Other 2026 write-ups put the median D1 at 26–27% (Playio, Jul 2026; Segwise, Jul 2026), so treat 22% as the floor, not the target.

- **Before external testers (estimate):** five outside players on phones; rework controls if fewer than three land a turn within three minutes.
- **Kill:** D1 below 22% after two control/feel iterations.
- **Iterate:** D1 22–35%, or D7 below 8%.
- **Scale (add progression, spend budget):** D1 35% or better and D7 12% or better.

TestFlight testers are invited, not acquired, so their retention will read high; in-between thresholds are estimates. Hand off to `tracking-game-metrics` once there are players.

## 8. Assumptions and unknowns

- **App Review risk.** Apps that are a web page in a wrapper are regularly rejected under guideline 4.2, including at least one game (Apple Developer Forums threads, 2019–2026). The game is bundled offline and is not a website, but this is untested for this app. Not verified how strictly it is applied to TestFlight external review.
- The wrapper has never been built on a Mac; nothing has been played on a real phone by an outside player.
- No retention, session or clip data exists. Virality and monetization are judgments from comparables.
- Portrait vs landscape is not decided.
- Complaints collected for True Surf and YouRiding only; download figures are third-party estimates.
- Target markets, Google Play and paid acquisition are not stated.
- The Consolidated Game Brief is still not in the repo.
