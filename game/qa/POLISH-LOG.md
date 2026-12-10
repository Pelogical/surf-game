# SURF.EXE integration polish log

The single living record of the integration and polish phase (started 2026-12-08): every defect found, who owns the fix,
its status, how it was verified, and what still needs a physical iPhone. Owner of this file: the polish/journeys thread.
WS06 reads it for the handoff (`INTEGRATION.md`, `briefs/native-production-plan.md`).

Status words: **open** (found, not fixed), **fixing** (owner has it in a branch), **fixed** (merged into `integration/rc`),
**verified** (fixed and re-checked by a test or a simulator recording named in the row), **phone** (can only be judged on
the iPhone: feel, haptics, audio, real touch, thermals). Evidence types are never merged: automated test, simulator
screenshot/recording, owner on device.

## Journeys under test

| # | Journey | Where | State |
| --- | --- | --- | --- |
| J1 | Fresh profile -> Free Surf -> coins/XP -> level 2-3 -> token -> wear level reward -> buy pack -> equip -> relaunch -> surf | `game/SurfMeta/Tests/SurfMetaTests/JourneyTests.swift` (Linux, real data, save on disk) | written |
| J2 | Quit mid-wave keeps what was earned, resets only the streak | same | written |
| J3 | Riding style unlocked by Style rank, bought, kept across relaunch | same | written |
| J4 | Same as J1 through the real menus in the simulator (title, Free Surf, My Surfer, Shop, pack reveal, back to surfing) | `game/AppUITests/JourneysUITests.swift` on PR 10 (PRs 21, 22) | written; first run failed on front-end state refresh (fixed d0e7cab) and first-time flow (fixed PR 22); rerun pending |
| J5 | Resume Career; equip board / cosmetic / riding style from menus; break change; relaunch | simulator | planned |
| J6 | Corrupt / old-version / interrupted save recovery | WS06 PR 13 (`ProfileStore.loadWithSource`) | WS06 |
| J7 | Earned pack credit opened from the stack; app killed mid-reveal | WS04 economy/polish (`openCredit`) | WS04 |

## Defects

| ID | Area (1-12) | Found | Defect | Owner | Status | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| D001 | 7 economy | code review of merged SurfMeta + PR 10 | Level-track and contest pack rewards land in `prog.packCredits` but nothing can open them (no API, front end `packStack` returns `[]`) | WS04 (API `openCredit`), WS02 (stack UI) | fixed | openCredit in SurfMeta; MetaAdapter opens the stack through it (PR 10) |
| D002 | 8 collection | PR 10 `MetaAdapter` | Outfit and owned riding styles kept in UserDefaults (`frontEnd.outfit.v1`, `frontEnd.ownedStyles.v1`), not in the SurfMeta save: not backed up, and the rider in the water never sees the outfit | WS02 | fixed | outfit and styles in the SurfMeta save; MetaAdapter no longer writes UserDefaults (PR 10) |
| D003 | 7 economy | PR 10 `MetaAdapter` | Shop uses a provisional price table and rotation, not WS04's `StoreRules` | WS02 | fixed | shop priced from StoreRules (PR 10) |
| D004 | 7 economy / 11 reliability | PR 10 `MetaAdapter` | Bought packs open through `openPackDrops`, not `buyPack(requestId:)`: a double tap or a kill mid-reveal is not protected | WS02 | fixed | buyPack/openCredit with requestId (PR 10) |
| D005 | 6 career | PR 10 `MetaAdapter` | Career screen is a placeholder ("arrives with the Career update") although `CareerRules` is merged | WS02 | fixed | Career page live on CareerRules (PR 10) |
| D006 | 4 camera / 5 menus | integration/rc 93bc760 simulator title screenshot | Old title page: the hero sprite overlaps the "NEXT: MALIBU LVL 2" and "LVL 1 0/240 XP" lines | WS02 (replaced by front end v2, PR 10) | fixed | old title replaced by front end v2 (PR 10) |
| D007 | 2 session flow | integration/rc lineup "seated" screenshot | Lineup "wave coming" view is a flat 6-band sunset gradient over teal water: reads as a placeholder, not the approved ocean look | WS01 (takeoff PR 12 redraws the lineup in the approved look) | fixed | lineup redrawn in the approved look (PR 12/27); seen in capture-rc freeSurf stills |
| D008 | 3 barrel / 4 camera | barrel review "exit" frame | Barrel exit frame washes almost fully white; the +68.2 popup and rider are low-contrast | WS01 (ride view PR 11 replaces this barrel view) | fixed | new barrel exit (PR 11) is not washed out; seen in integration-rc barrel stills |
| D009 | 6 scoring HUD | barrel review frames | Two scores on screen in the barrel: top-left ride score stays 0.0 while the centre popup shows 11.5 | WS01 / WS02 HUD | fixed | one scale: tube counter from RideJudge.tubePreviewMilli (PR 12); re-check in barrel stills |
| D010 | 12 build | capture/preview build of takeoff 69cbc4f | `RideCues.allSfx` calls `.union` on an array literal: does not compile in Xcode (Linux CI doesn't build App/) | WS01 | fixed | Set<String>(...).union (PR 12) |
| D011 | 7 economy | merging PR 10 with integration/rc 703fece | PlayerProgress.finish conflict: PR 15's 0-10 wave scale vs PR 10's session/heat payout on raw points | WS02 with WS03 | fixed | pay and judge from the 0-10 wave score (PR 10) |
| D012 | 12 CI | ios-capture 48143869075 | publish job fails when the Mac job fails before producing a review artifact (download-artifact errors) | polish thread | fixed | publish skips when there is no review artifact (this PR) |
| D013 | 5 Menus | capture/preview stills (FE 9a053c4) | Menu: TOUR badge overlaps CONTINUE CAREER; career subtitle wraps and "FALLING" is clipped | WS02 | fixed | WS02 c034eed; verified in capture/preview stills (ios-capture 48174759889) |
| D014 | 5 Menus | capture/preview stills (FE 9a053c4) | Menu: SHORTBOARD label under the board is clipped by the MY SURFER/SHOP row | WS02 | fixed | WS02 c034eed; verified in capture/preview stills (ios-capture 48174759889) |
| D015 | 5 Menus | capture/preview stills (FE 9a053c4) | Shop weekly drop: purple drop tag draws over the 2nd line of SUNBURST SHORTBOARD | WS02 | fixed | WS02 c034eed; verified in capture/preview stills (ios-capture 48174759889) |
| D016 | 8 Styles | capture/preview stills (FE 9a053c4) | Style tab: trial note "FREE TRIAL, 1 SESSION" runs off the row edge under EQUIP | WS02 | fixed | WS02 c034eed; verified in capture/preview stills (ios-capture 48174759889) |
| D017 | 5 Menus | capture/preview stills (FE 9a053c4) | Quiver: class chips and board names too small to read on a phone | WS02 | fixed | WS02 c034eed; verified in capture/preview stills (ios-capture 48174759889) |
| D018 | 11 CI | capture/preview stills (FE 9a053c4) | capture tapes did not finish on FE v2 (front end intercepted capture launch); WS02 f99db98 skips the front end for replays, recheck | polish thread | fixed | WS02 f99db98; 3 of 3 tapes filmed in ios-capture 48174759889 |
| D019 | 4 Camera/HUD | ios-capture 48174759889 ride stills | Ride HUD score at top-left is clipped by the top edge / status bar (not inside the safe area) | WS01 | fixed | 9:16 crop keeps the top (PR 26) |
| D020 | 4 Visual | ios-capture 48174759889 ride stills | Ride HUD and score card use a plain monospace font, not the menus pixel font; looks like two games | WS01 | fixed | HUD in the pixel font (PR 28) |
| D021 | 1 Scoring | ios-capture 48174759889 ride stills | Repeated trick shows a popup "GRAB AIR +0.0"; a zero-value repeat should read REPEAT or be hidden | WS01 | fixed | REPEAT instead of +0.0 (PR 12) |
| D022 | 6 Scoring | ios-capture 48174759889 ride stills | Ride-complete card lists zero lines (KICK OUT 0.0, CLAIM 0.0); hide them or explain them | WS01 | fixed | score card lists only moves that scored (PR 12) |
| D023 | 4 Visual | ios-capture 48174759889 ride stills | Barrel ride: "+13.0" yellow popup in the tube while the ride scores 6.7 (raw points vs 0-10 scale, see D009) | WS01 | fixed | tube counter on the 0-10 judged scale (PR 12) |
| D024 | 5 Menus | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | Quiver class chips: FISH/GUN large, SHORTBOARD/MIDLENGTH/LONGBOARD tiny (each shrinks alone) | polish thread | fixed | short names (SHORT, MID, LONG) and one text size for the row (this PR) |
| D025 | 2 Session flow | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | Surfing HUD shows "STREAK X1" before any streak exists | polish thread | fixed | x1 hidden (this PR) |
| D026 | 1 Authenticity | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | No-input Free Surf ride trims on the face for 15 s+ with the score frozen at 1.2 and no foam chasing; an idle surfer should get caught or the wave should close out | WS01 | fixed | pocket drive: idling earns nothing, the wave ends naturally (PR 36) |
| D027 | 6 Scoring | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | Barrel BS: banked popup "+6.5" while the move line reads "RAIL GRAB +6.7" a frame later | WS01 | open | minor; rounding or two sources |
| D028 | 4 Camera | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | Ride tapes spend 20+ s trimming before the barrel; for marketing clips cut to the highlight (marks file has the tube start) | polish thread | open | capture.sh: optional HIGHLIGHT trim |
| D029 | 5 Menus | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | World Tour coach "FINISH TOP 2 IN THE CONTEST..." sits over the next break card for 4.5 s | WS02 | open | transient; fades on touch |
| D030 | 11 QA harness | capture-rc (ios-capture 48331150623, integration/rc d401a5a) | Screens for one QA save show different levels (LV 6 menu, LV 9 tour) because each launch rolls 30 new waves | polish thread | fixed | first screen seeds, the rest reuse the save (this PR) |
| D031 | 11 QA harness | onboarding thread, PR 32 UI tests | Every -qaProfile save shares one profile.backup.json, so a -qaReset player inherits the last QA player's progress (J4 saw 6 coins) | WS03 onboarding | fixed | a reset also deletes the backup and unreadable files (PR 32) |
| D032 | 3 Takeoff | ios-native 3366bde stills takeoff-cutscene-2..5 | Cutscene stills already show the riding HUD | takeoff thread | reviewed | test timing: stills 2-5 land after the 2.65 s cutscene; in motion the HUD appears only at the hand-off |
| D033 | 6 Economy | ios-native 3366bde 4-score-card | A no-touch ride (KICK OUT 0.0) still pays +15 XP +1 coin; Jack's rule is that idling earns nothing | WS01 | open | gameplay/idle-pays-nothing (unearned base 0/0); J4 first-wave assert flips to coins == 0 in the same PR |
| D034 | 5 Menus | ios-native 3366bde j6-02-heat | Career heat: the NEWPORT challenge banner covers the surfer for the first seconds of the heat | WS03 | open | minor; move up or fade at hand-off |
| D035 | 2 Session flow | native-takeoff-first-and-second-wave.mp4 | "The next wave is already on its way" coach stays over the bottom third through the next takeoff and ~1 s into the ride | takeoff thread | open | minor; fade before the hand-off |
| D036 | 5 Menus | Phase E review G4 (Prefs.swift, Sheets.swift, StoreCareerPages.swift) | FULL SESSION takeoff chip ("sit in the lineup") still offered after the lineup was removed; behaves like ARCADE | polish thread | fixed | option removed; old saves read as ARCADE (this PR) |

## Needs the iPhone (cannot be judged in the simulator)

- Feel of the one-thumb steering, pumping and flick tricks; takeoff tap/hold timing.
- Haptics (the simulator has none) and the synthesized audio mix on the phone speaker and in headphones.
- Frame pacing and heat on a real device over a 20-minute session (CI numbers are simulator numbers).
- Safe areas and the Dynamic Island on Jack's model; text legibility at arm's length.

## Capture mode (marketing footage)

Planned: `game/App/Capture/**`. A tape = wave record + surfer options + one input per 60 Hz tick (+ stance, direction,
board, outfit, style). The rules are deterministic, so replaying a tape at a fixed 1/60 s step gives the same ride, frame
for frame. Launch arguments `-captureTape NAME` (replay a bundled tape) and `-recordTape YES` (save each ride's tape).
`game/ci/export-9x16.sh` crops a simulator recording to 1080x1920.
