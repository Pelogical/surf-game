# Career, Free Surf loop and progression (WS03)

Owner decisions this follows: 2026-12-08, recorded in the v2 front-end doc ("Locked systems (v2.1)", "Jack's
decisions and the simulated curve", "Board classes and reward density") and `progression_proposal_v2.json`.
Data: `data/progression.json`, `data/campaign.json`, `data/contests.json`. Nothing here draws or plays anything.

## API for the app (WS01 ride side, WS02 screens)

| Need | Call |
| --- | --- |
| Load | `ProgressionRules.load`, `CareerRules.load(campaign:contests:)` (bundle `campaign.json` + `contests.json`) |
| Start Free Surf | `FreeSurfSession.start(at: breakId, profile:, campaign:, practice:)` |
| Wave finished | `session.finish(RideReport(outcome:, scoreMilli:, maneuvers:, barrels:, boardClass:, ridingStyle:), profile: &p, rules:, career:)` returns the score-card data: session points, streak before/after, `change` (grew/held/reset), `payout` (XP, coins, `grants`), `setWaveNext` |
| Missed takeoff / wave let through | `session.skip()` (streak holds) |
| Quit mid-wave | `session.quitMidWave()` (counts as a wipeout) |
| HUD chip | `session.label(rules)` (x1 ... x5), `session.sessionMultiplier(rules)` |
| End Session screen | `session.end(profile: &p)` returns the `Summary` |
| Continue Career | `profile.careerStep(career)`: `.stop(break, nextChallenge, contestCleared)`, `.locked(break, needsLevel, needsClears, inTier)`, `.tourComplete` |
| Contest | `profile.makeHeat(at:career:)`; each frame `heat.advance(to: sec)` (rival rides, horn); per player wave `heat.recordPlayerWave(rawMilli:rules:)` (five judges); `heat.playerMissed()`; HUD: `standings`, `playerNeeds(place: 2)`, `priority`, `secondsLeft`; at the horn `profile.finishHeat(heat, career:, rules:, day:)` |
| Contest board picker | `profile.contestClasses(at:campaign:rules:)` (big-wave stops: gun only) |
| Perfect 10 | `profile.recordScore(_:at:campaign:)` then `profile.payPerfect10(at:career:rules:)` |
| Daily goals | `profile.dailyGoals(day: DailyGoals.dayNumber(Date()), rules:, campaign:)`; progress in `profile.prog.daily` |
| Perks | `profile.activePerks(rules)`, `hasPerk("wave_sense", rules:)` (gameplay switches them on) |
| Rewards to show | `Grant` values in every `Payout.grants`: level, legendLevel, badge, cosmetic, board, packCredit, styleTrial, title, mastery, dailyGoal, challenge, contestClear, contestPrize, perfect10, breakOpened |
| Records | `profile.prog`: `bestStreak`, `bestSessionScoreMilli`, `career.bestHeatMilli`, `career.wins` (trophies) |

`profile.award(outcome:scoreMilli:rules:)` still works for the current results screen (Free Surf, tier 1, no streak).

## Rules as built

- **Pay per wave**: XP = (base + 10/point) x (1 + streak bonus + Style 3%/rank, capped +80%) x tier pay
  (1.0/1.2/1.4/1.6). Coins = (base + 1/point) x (streak mult + Style, capped 2.0x) x tier pay (1.0/1.1/1.2/1.3),
  at most 30 a wave. A wipeout pays its raw points at x1.
- **Streak** (Free Surf only): 5.0+ clean grows a step; clean under 5.0, kick-out, missed takeoff or passed wave
  holds; wipeout, caught inside, barrel fall, quitting mid-wave reset. Session score x1/1.5/2/3/4/5, XP +0..50%,
  coins x1.0..2.0. Every 5th growing wave since the last reset brings a set wave.
- **Levels**: cap 25, 330,850 XP, a token and a level-track item every level; Legend levels after (40,000 XP, 300
  coins, a Legend pack every 5th, badges at 10/25/50/100, no tokens).
- **Career**: tier 1 open; tier 2 needs both tier 1 clears; tiers 3 and 4 need 2 clears in the tier before; plus the
  break's level. 1st or 2nd clears (1st pays +25% and a trophy); a repeat clear pays 25%. First clear gives the
  `contest-<break>` cosmetic. Clearing tier 1 gives the Common midlength; level 13 gives the Common gun.
- **Contests**: 3 seeded rivals drawn by tier from 13 original rivals, heat clock (5 to 8 min), best two waves,
  five judges with high and low dropped, ties broken by best wave then second wave. Priority goes to the back after a
  ride or a miss. Rivals don't react to priority yet (display only).
- **Perfect 10**: prestige only: title, board pack credit, board graphic (awaiting art); all 11 add "Perfect Tour".

## Assumptions made without asking (reversible, all in data)

1. Practice pays half XP and coins and has no streak, goals or challenges.
2. Set waves count grows since the last reset (holds don't break the run), so kick-outs don't cost the set wave.
3. Level 7's "board color scheme" became an Uncommon shortboard design (colour schemes are already free on
   Common to Rare boards).
4. Tier 2 to 4 challenges are drafts written so pacing can be measured (`draftBreaks` in contests.json); Newport
   and Malibu are final for this sprint. The proposal's "41" challenges is 42 by its own per-tier counts.
5. Contest rival strength: tuned so first-try clears land at about 77% (tier 1), 60% (tier 2), 54% (tier 3),
   65% (tier 4) for the modelled player; the big-wave field gets +0.6.
6. Mastery: one rank every 30 clean waves per board class (3 ranks) and riding style (4 ranks), from level 8.
7. Earned pack rewards are stored as credits (`prog.packCredits`) until the economy pack flow opens them.

## Pacing (ProgressionSim, real rules, seed 3; 40-seed median in brackets)

| Player | Lv 5 | Lv 10 | Lv 13 | Lv 19 | Lv 25 | Hours to 25 | Mavericks |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Casual 15 min/day | d3 | d13 | d29 | d79 | d152 (d149) | 38 | d153 |
| Regular 30 min/day | d2 | d6 | d14 | d39 | d74 (d74) | 37 | d75 |
| Core 60 min/day | d1 | d4 | d8 | d20 | d37 (d37) | 37 | d38 |

Proposal targets: level 25 at day 139 / 72 / 38, about 36 hours. Longest gap with nothing new: 22 min in the first
30 minutes, 24 to 36 min in week 1 (casual, regular), 90 to 107 min late game (the proposal's 48 counted riding
style purchases and mastery more densely). The player model is the design one (50 waves/hour, score spread, wipeout
odds) and must be re-fitted with TestFlight data. `PacingTests` gates these bands.

## Wave score scale (2026-12-08, phase 2)

The gameplay rules score a ride in raw points with no ceiling: on the reference sim one clean 2 s Newport barrel
alone is 10.5-19 raw points and two barrels 30-34, so treating raw points as the 0-10 score made any clean barrel a
Perfect 10 and pinned every contest wave at 10. `ride.waveScale` in `data/progression.json` maps raw points onto
the 0-10 wave score (identity to 6.0, a clean barrel about 7.3-8.6, a 10 needs 40 raw points).
`ProgressionRules.Ride.waveMilli(_:)` does the mapping; the app converts once in `PlayerProgress.finish` and every
meta system (XP, coins, streaks, goals, challenges, heats, Perfect 10) takes the wave score. The HUD and results
should show `PlayerProgress.waveMilli(raw)`, not raw points. Re-fit the keys when trick scoring lands.
