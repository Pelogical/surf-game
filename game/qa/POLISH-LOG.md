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
| J4 | Same as J1 through the real menus in the simulator (title, Free Surf, My Surfer, Shop, pack reveal, back to surfing) | `game/AppUITests/JourneysUITests.swift`, stacked on PR 10 | planned (needs PR 10's wired front end) |
| J5 | Resume Career; equip board / cosmetic / riding style from menus; break change; relaunch | simulator | planned |
| J6 | Corrupt / old-version / interrupted save recovery | WS06 PR 13 (`ProfileStore.loadWithSource`) | WS06 |
| J7 | Earned pack credit opened from the stack; app killed mid-reveal | WS04 economy/polish (`openCredit`) | WS04 |

## Defects

| ID | Area (1-12) | Found | Defect | Owner | Status | Verified by |
| --- | --- | --- | --- | --- | --- | --- |
| D001 | 7 economy | code review of merged SurfMeta + PR 10 | Level-track and contest pack rewards land in `prog.packCredits` but nothing can open them (no API, front end `packStack` returns `[]`) | WS04 (API `openCredit`), WS02 (stack UI) | fixing | |
| D002 | 8 collection | PR 10 `MetaAdapter` | Outfit and owned riding styles kept in UserDefaults (`frontEnd.outfit.v1`, `frontEnd.ownedStyles.v1`), not in the SurfMeta save: not backed up, and the rider in the water never sees the outfit | WS02 | fixing | |
| D003 | 7 economy | PR 10 `MetaAdapter` | Shop uses a provisional price table and rotation, not WS04's `StoreRules` | WS02 | fixing | |
| D004 | 7 economy / 11 reliability | PR 10 `MetaAdapter` | Bought packs open through `openPackDrops`, not `buyPack(requestId:)`: a double tap or a kill mid-reveal is not protected | WS02 | fixing | |
| D005 | 6 career | PR 10 `MetaAdapter` | Career screen is a placeholder ("arrives with the Career update") although `CareerRules` is merged | WS02 | fixing | |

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
