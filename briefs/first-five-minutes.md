# First five minutes (Operation One More Wave, workstream 03)

Owner: the new-player lead (thread "Design the first five minutes"). Tuning lives in `data/onboarding.json`; the
engine is `game/SurfFrontEnd/Sources/SurfFrontEnd/Onboarding.swift`; the app side is `game/App/FrontEnd/**`.
Decisions brief section 0a governs ("surfing within seconds, teaching through play, minimal downtime between rides").

## 1. Audit of the fresh-profile journey on integration/rc (2026-12-09, before this work)

Evidence: the J4 fresh-player journey stills (`/mnt/project-files/previews/2026-12-09/journey-fresh-player-to-surfing-again.png`,
JourneysUITests on integration/rc), Jack's TestFlight build 3 notes (section 0a), and a read of the front-end code.
Evaluated as someone who knows nothing about SURF.EXE.

| # | Finding | Severity | Fix | Where |
| --- | --- | --- | --- | --- |
| A1 | First ride starts in the interactive lineup: watch swells, wait, hold to pop up. Unreadable on the phone (Jack). | high | cinematic takeoff | takeoff thread |
| A2 | The first-wave lesson panel's first line is "DRAG UP TO CLIMB, DOWN TO DROP". The control is sideways (thumb left climbs, right drops), so the very first instruction is wrong. | high | lesson copy from data, sideways demo | PR A |
| A3 | The panel cycles three gestures (drag, flick, pump) every 3.2 s on wave 1: three concepts at once, none confirmed. | high | one lesson per wave, cleared when done | PR A |
| A4 | First score card: "KICK OUT 0.0  +40 XP +3 ©". A 0.0 is the first number a new player sees; XP and coins mean nothing yet. | high | first card shows "YOUR FIRST WAVE" and seconds on the face; score from wave 2, pay from wave 3 | PR A |
| A5 | The in-ride HUD shows a frozen "0.0" top left and a SPEED bar from the first second, plus SESSION/BEST/STREAK X1 in the corner after one wave. | medium | front-end numbers wait for their reveal; in-ride HUD reveal flag (`GameScene.hudReveal`) | PR A / game-feel thread |
| A6 | Pause on wave 1 offers board classes, Change Break, My Surfer, Settings, End Session: a full menu before the player can surf. | medium | Pause is Resume / Settings / Skip Tips / End until the beach opens | PR A |
| A7 | After End Session the menu shows Career, Tour, Shop "NEW DROP", My Surfer and a pack badge at once. | medium | Career and Shop doors say when they open; open after the energy lesson / 6 and 8 waves | PR A |
| A8 | No way to skip or replay the tips; HINTS OFF only affected coach marks. | medium | Pause > SKIP TIPS, Settings > SHOW HINTS AGAIN, HINTS OFF hides lesson lines | PR A |
| A9 | "THE NEXT WAVE IS ALREADY ON ITS WAY" coach mark covers the first card. | low | shown from the second card | PR A |
| A10 | The first wave is whatever the time-seeded lineup deals: can be small, a closeout, or a set that wipes a beginner. | high | curated `first_wave` / `second_wave_turns` / `third_wave_pump` (wave-design thread) | PR B |
| A11 | Forward speed needs managing from the first second; a hands-off rider has no success path. | high | automatic forward drive, first-ride assist 1.5x | core gameplay thread + PR B |
| A12 | Nothing measures time-to-first-wave, first input, first maneuver, retries or interruptions. | medium | local first-session metrics, persona runs | PR A |
| A13 | No reproducible fresh-profile run that can be relaunched mid-session (`-freshProfile` keeps nothing). | medium | `-qaProfile NAME -qaReset YES` now covers front-end state; persona driver | PR A |
| A14 | Studio intro plays on every cold launch (a tap skips it). | low | keep for now (brand moment, ~3 s, skippable); revisit after Jack's playtest | open |
| A15 | Settings > TAKEOFF still cycles ARCADE / FULL SESSION / PRACTICE, which the cutscene makes obsolete. | low | takeoff thread to remove or repurpose | takeoff thread |

## 2. The first session as built

Studio intro → title → one tap → wave 1 (takeoff cutscene, plays whole) → card → wave 2 → ... The player never sees a
menu until they open it (Pause > End Session) or the beach opens. A relaunch before then goes straight back in.

| Wave | Lesson (`lessons`) | Shown when | Cleared by | Gives up after |
| --- | --- | --- | --- | --- |
| 1 | MOVE: "SLIDE YOUR THUMB LEFT AND RIGHT TO CLIMB AND DROP", thumb swings | 1.2 s after control | a 28 pt swing each way | 3 waves |
| 2 | TURN: "CLIMB TO THE LIP, THEN FLICK RIGHT TO TURN", climb then flick | 2.5 s | any scored turn (not a bottom turn) | 3 |
| 3 | BUILD ENERGY: "SMALL STEADY SWEEPS TO PUMP FOR SPEED", quick small sweeps | 3.0 s | rhythm pumping recognised (`pump_on`) | 3 |
| 4+ | EXPRESS: lip / air / barrel / streak, one line a wave | 4.0 s | an air, a barrel, a tier-2 move or a clean 6.0+ | 4 |

A lesson the player shows before it is offered is never taught (no praise for something they were not asked to do).
One line at a time, low on screen, never takes a touch; a short mint success line when it is done.

| System (`reveals`) | Opens |
| --- | --- |
| Wave score on the card | from wave 2 |
| XP and coins on the card | from wave 3 |
| Streak (HUD and card) | the first time it rises, with "CLEAN WAVES OF 5.0+ GROW IT. A WIPEOUT RESETS IT" |
| My Surfer / attributes | first level-up (about wave 3-4: 240 XP), "MY SURFER IS OPEN" |
| Beach menu, Pause's full options, board chips, Career | energy lesson done or given up, or 6 waves |
| Shop | 8 waves |

First meaningful reward: level 2 at 240 XP (skill point + a common cosmetic from `progression.json` levelTrack), which a
completing player reaches on wave 3-4, about 2-3 minutes in. No reward numbers were changed.

## 3. Fresh-profile test mode and metrics

- `-qaProfile NAME -qaReset YES`: fresh meta save and fresh front-end prefs/onboarding under that name; relaunch without
  `-qaReset` to continue. `-persona NAME [-personaRides N]` plays it with ordinary touches (DEBUG only).
- Personas: newPlayer (follows the line), ignores, small, oversteer, arcade (gamer, not surfer), surfer (surfer, not
  gamer), wipeout (first wave), skipper; relaunch = `journey:relaunch` in capture.sh (two waves, kill, reopen).
- Metrics (local only, in the save and the DEBUG state string `obm=`): seconds from first launch to title tap, first
  wave, first input, first turn, first clean wave, first reward, tips done; rides, wipeouts, retries, interruptions,
  relaunches, skipped. No network, no identifiers. A TestFlight build could show them on a debug page later.
- Films: `ios-capture` with `screens: "journey:newPlayer journey:ignores journey:relaunch"`.

## 4. Open items

- PR B (after the takeoff PR merges): GameHost ride events (control given, maneuvers, pump on, air, barrel), curated
  waves by id, first-ride assist (FreeOptions.assistQ10 1536), first takeoff unskippable, `hudReveal` for the momentum bar.
- Lesson copy depends on the control mapping; the core lead will warn before lateral controls change.
- Physical device: thumb feel of the 28 pt swing threshold and the demo timing can only be judged on the phone.
- Real new players through TestFlight (brief 3.10) after Jack's own playtest.
