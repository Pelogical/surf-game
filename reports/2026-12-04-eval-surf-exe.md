# Evaluation: SURF.EXE (2026-12-04)

## 1. Verdict

**PIVOT.** The core loop has a real gap to aim at, but the plan as briefed (native 3D build, nine breaks, career, an animation catalogue) is more than a solo creator with no art pipeline can ship. Ship the pixel over-the-shoulder version with one break first.

## 2. Core loop

Lean left and right to carve up and down the wave face, commit a timed turn or air near the lip, get scored on its size and placement and be put back in the slot; go over the top or get caught by the white water and the ride ends; goal is the best score on the wave.

## 3. Scorecard

| Criterion | As planned | Pivoted | Reason |
| --- | --- | --- | --- |
| Simplicity | 2 | 3 | Planned build needs 3D characters and many systems. The pixel 2D version already runs in a browser. |
| Content cost | 3 | 4 | Waves are procedural with an automated bot check; every animation and break still needs hand-made art. One break and five turns cuts that. |
| Virality | 3 | 3 | A turn with spray in a sunset pixel scene is readable in a muted clip; nothing proves it is more than ordinary. Go Surf was store-featured in 75+ countries on visual style alone (RAWG listing, accessed Dec 2026). |
| Monetization | 4 | 3 | Animation loadouts, stats and boards are natural purchase reasons and a wipeout is a natural retry hook. On web portals it is ads only at first. |
| Competition gap | 4 | 4 | One dominant title, True Surf (5M+ Android downloads, 4.0 from ~25K ratings; grand-screen.com, Jun 2026), with repeated complaints: repetitive, few recognised maneuvers, grind and pricing, crashes. Other surf titles are tiny (YouRiding ~5–10K installs; AppGoblin, 2026). |
| Trend timing | 3 | 3 | Evergreen niche, not rising. Mobile game downloads fell 12% in H1 2026 (Singular, 2026). Board sports can still break out: Grand Mountain Adventure 2 passed 1M downloads in its first month (PocketGamer.biz, Mar 2025). |
| Creator fit | 3 | 4 | Real surf knowledge and fast iteration are strengths; art is the weak skill, fixable with a sprite tool at pixel scale, not at 3D scale. |
| **Total** | **22 / 35** | **24 / 35** | |

Existing-game notes: distance to a shippable MVP for the pivoted version is roughly 30–45 working days (estimate). Reusable parts: integer rules engine, free-carve rules, wave generator and certification bots, 57 automated tests, pixel over-the-shoulder renderer, animation and stat data model. Sunk cost is not a criterion: the timed-release scheme and its bots are kept only because they are free to keep.

## 4. Comparables

| Title | Publisher | Launched | Position / trend | Model | Top complaints |
| --- | --- | --- | --- | --- | --- |
| True Surf | True Axis | 2018 (iOS listing copyright) | 5M+ Android downloads, 4.0 (25,426 ratings); still updated May 2026 (AppFollow) | Free, IAP, two monthly subscriptions | Gets repetitive; tricks are "simply about rotating"; slow grind and expensive boards; crashes and broken missions (App Store reviews; Marlvel audit Apr 2026) |
| YouRiding – Surf and Bodyboard | BoardScore | Sep 2022 | ~9.8K iOS installs, ~290 monthly actives, steady (AppGoblin, 2026) | Paid, $5.99 | Controls not sensitive enough; graphics need work (App Store reviews) |
| Alto's Odyssey | Snowman / Noodlecake | 2018 | 29.1M Android installs, ~89K monthly actives, $10K+ est. monthly revenue (AppGoblin, 2026); $1M in first 8 months (Sensor Tower, Oct 2018) | Premium on iOS; free with ads and IAP on Android | not collected |
| Grand Mountain Adventure 2 | Toppluva | Feb 2025 | 1M downloads in a month, 1.5M by May 2025 (PocketGamer.biz; Games Press) | Free to try, paid unlock | not collected |
| True Skate | True Axis | Oct 2012 | 606.7K iOS installs, ~15K monthly actives, under $10K est. monthly revenue (AppGoblin, 2026) | Paid plus IAP | not collected |

## 5. Gaps to exploit

1. **Maneuver variety.** The leader's players say every trick is a rotation. Named, tiered turns with their own timing is the direct answer.
2. **A reason to keep playing.** Repetition and "no motivation" recur. Selectable animations and stats give a build-your-style loop without a grind wall.
3. **Fair pricing.** Grind and board prices are the leader's most repeated complaint.

## 6. Pivot

Ship the pixel over-the-shoulder game as the product, not as a prototype for a 3D one: one break (Newport) on generated waves, five top-turn animations as sprite sets, one air, score attack with a daily wave. Web first, then mobile wrappers. Defer the native 3D build, the other eight breaks, career, and barrels.

## 7. Kill switch

Benchmarks: median D1 about 22%, top-10% about 40%; median D7 about 4%, top-10% about 12% (GameAnalytics via InvestGame, Jan 2026). Paid acquisition on Tier-1 hybrid casual starts to work near 18% D7 (Game Growth Advisor, Mar 2026).

- **Before launch (estimate, not sourced):** five outside players on phones. Kill or rework controls if fewer than three land a turn within three minutes.
- **Kill:** D1 below 22% after two iterations.
- **Iterate:** D1 22–35%, or D7 below 8%.
- **Scale:** D1 35% or better and D7 12% or better.

Thresholds between the cited benchmarks are estimates. Hand off to `tracking-game-metrics` once there are players.

## 8. Assumptions and unknowns

- Budget, target stores, target markets and paid acquisition are not stated; scored as a small solo budget with no paid acquisition.
- No retention, session or clip data exists for this game. Virality and monetization scores are judgments from comparables.
- Download and revenue figures are third-party estimates; small differences are noise.
- Complaints were collected for True Surf and YouRiding only.
- The Consolidated Game Brief is not in the repo, so its planned scope is taken from the kickoff document.
