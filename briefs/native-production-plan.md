# SURF.EXE native production plan

Owner decision, 2026-12-08: **SURF.EXE is a native iOS game only.** The browser prototypes are reference
implementations, not a second product. Swift is the production source of truth for gameplay. This file is the
inventory of what is approved but not yet native, the porting backlog, and the rules for working from here.
It ranks below `decisions-brief.md`; where they disagree, the decisions brief wins and the disagreement is reported.

## Status words (used everywhere from now on)

| Word | Meaning |
| --- | --- |
| **Approved** | The owner said yes to it, in his words, with a date. |
| **Decided** | The owner chose it, but has not seen it built. |
| **Prototype** | Built only in the browser (`tools/art/pixel-look/*`, `prototype/`, `tools/*`). Reference only. |
| **Spec** | Written down (doc or `data/*.json`) with no running code. |
| **Native (written)** | Swift exists but has not been compiled by CI or on the owner's Mac. |
| **Compiled** | Builds in the `ios-native` workflow (Xcode on a GitHub Mac). |
| **Tested** | Its unit or simulator tests pass in `ios-native`. Simulator tests are mechanical, not proof of feel. |
| **Owner-verified** | The owner played it on his phone and said it is right. Nothing else counts as feel validation. |

## Where things are today (2026-12-08)

| Branch | What | Native state |
| --- | --- | --- |
| `production` | Native app: free-carve rules (`SurfCore`), one-thumb input, style-test-01 wave, sprite-tool rider, lineup, sprint A barrel, sprint B wave art, studio intro, debug overlay | Compiled on the owner's Mac (Dec 4-5); now compiled and tested by `ios-native` |
| `beta/testflight-ready` (PR #2) | Icon, privacy manifest, export compliance, `SHIPPING.md`, studio intro | Native (written); first CI compile in progress |
| `game/progression` (PR #3, draft) | `SurfMeta` (levels, tokens, coins, inventory, quiver, packs, campaign, save), title pages QUIVER / SURFER / PACKS | SurfMeta tested on Linux; app side Native (written) |
| `art/base-look` | Approved wave (`v3/wave4.js`), v4 board-physics rider and camera, v5 biomechanics, riding styles, barrel clearance, trick library animations, wave-catching spec and reference sim | Prototype / Spec |

## Inventory: approved or decided, not yet native

Ranked inside each area. "Source" is the reference implementation or spec to port from.

### A. Wave and water
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Approved wave look: one dithered 11-tone ocean ramp, up-face flow, spill vs pitch lip, impact foam, ripples, headland, wake, contact shading | **Approved** 2026-12-07 | `tools/art/pixel-look/v3/wave4.js` | No. App draws the older style-test-01 wave (`WaveRenderer.swift`) |
| Wave geometry spec: X down the line, Y up, Z shoreward; four separate motions; per-section lifecycle; overhang-capable mesh, not a heightfield | Decided (owner spec 2026-12-07) | `v3/wave3d.js`, spec in thread | No (app computes a 2D face profile) |
| Peel speed `6.0*sqrt(H/3)`; camera pulls back as waves grow | **Approved** 2026-12-07 | `v3/wave4.js` | No |
| Whole-scene pixel grid (130 x 282 art px at 3 pt), rider on the same grid, ink outlines on foam | Decided (pixel look v2) | `tools/art/pixel-look/` | No (app is 2 pt per art px) |
| Whitewater hidden behind the rider on this camera; never scroll textures in travel direction | Decided | `wave4.js` | Partly (app has swappable white-water tiles, not approved) |
| Continuous board spray scaling with speed; spray on turns; lip spray | Decided / Approved | `v4/surfer.js` | Partly (lip and trick spray exist) |
| Break types (point, reef, beach) changing lip throw | Prototype | `v5/world.js` | No |

### B. Rider, board and animation
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Board-first rider: board physics on the face, rider pose built from board state; regular = left foot forward; FS/BS from stance + wave direction | Decided (overhaul brief 2026-12-08) | `v4/surfer.js`, `world.js` | No. App plays sprite-sheet moves |
| Biomechanics: weight over loaded foot, compression from g-load, rear knee tuck, shoulders/head lead, trailing hand | Decided (brief 2026-12-08), owner review of v5 pending | `v5/surfer.js` | No |
| Directional animations, four cases (regular/goofy x left/right), mirrored worlds | Decided | `v4`, `v5` | Partly (sprite set mirrored) |
| Riding styles: 9 original archetypes, body expression only, no physics/score edge | Decided; v5 measured | `v5/styles.js`, `data/riding_styles.json` | No |
| Trick library: 45 tricks, 28 animated FS+BS (57 moves, 428 cells), 9 still need rules | Animations **approved** 2026-12-07 on the old wave; owner then said keyframed moves look bad on the new wave | `tools/art/sprites/poses.mjs`, `data/trick_library.json` | No (app has the original 15-move set) |
| Rider look: current 3-tone rig (`rig.mjs`); port rig2 pattern layer to it | **Approved** (current model chosen 2026-12-07) | `tools/art/sprites/` | Partly (rig sheet in app; pattern layer not) |
| Cosmetics as procedural patterns on the rig, Legendary = palette cycling, 96-item catalogue | **Approved** 2026-12-07 (5 rarity looks) | `art/cosmetics/catalog.json` | No |
| Surfboard drawn under the rider; orientation follows the slope; board classes ride differently | Decided | `v4/surfer.js`, board script | No (`boardClassesRide` unimplemented) |
| Wipeouts: over the top, caught by white water, barrel falls | Decided | app + v5 | Partly |

### C. Camera
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Chase camera lower, further back, down the line, ~25% wider | Decided (2026-12-08) | `v4/surfer.js` | No (app has the Dec 4 pull-in camera) |
| Dynamic barrel camera: anticipatory curved entry, searched spot in the hollow with sight-line checks, adaptive FOV, follows out through the mouth, light and spit on exit | Decided; v5 built | `v5/tube.js` | No (app has sprint A's swing-in barrel view) |
| Lineup / catch camera keyframes A, B, C | Spec | `briefs/wave-catching-spec.md`, `data/wave_catching.json` | Partly (lineup view exists) |

### D. Barrel
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Clearance under the lip vs body heights (open, barrel, tight, cover-up, no room); 1 world unit = 2 ft | Decided; v5 built | `v5/tube.js`, `geo.cjs` | No |
| Line choice, closeouts, lip-contact wipeouts, auto-tuck, sweet spot ~35 deg, BS rail grab, nose 15 deg | Decided / **Approved** (2026-12-05 studies) | `v5/tube.js`, sprint A | Partly (sprint A barrel) |
| Barrel scoring (deep, long, clean ~20x a big turn), no points if you fall | Decided | sprint A | Yes (sprint A); numbers provisional |

### E. Wave selection, catching, paddling, pop-up
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| No paddle-out in Free Surf; TAP to paddle, HOLD to pop up; hold-to-pop auto-paddle is the Free Surf default | **Decided** 2026-12-08 | `tools/wave-catching/sim.mjs`, `data/wave_catching.json` (art/base-look d026a05) | No (app has tap-to-paddle lineup) |
| Wave choice by visuals; Stoke boosts catching; per-break wave generator | Decided / Spec | same | No |
| Contests = wave choice under a heat clock | Decided | same | No |

### F. Modes, streaks, career, progression
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Continuous Free Surf: no results screen, no paddle-back between waves, overlay, auto next wave, session totals | **Decided** 2026-12-08 | menus v2 doc | No (app has results screen) |
| Streaks: defining Free Surf feature; clean < 5.0 or kick-out keeps without growing; wipeout resets to x1 | **Decided** 2026-12-08 | menus v2 doc, `progression_proposal_v2.json` | No |
| Career: stop cleared by a top-2 contest finish (perfect 10 becomes a challenge); 5 regions with difficulty gates; Mavericks lvl 25 | **Decided** 2026-12-08 (regions/packages still open) | menus v2 doc, `data/campaign.json` (old rule) | Partly (SurfMeta campaign uses the old level + perfect-10 rule) |
| Levels, tokens, Technique/Stoke/Style, coins | Decided | `SurfMeta`, `data/progression.json`, proposal v2 (cap 25 + Legend) | Native (written) on PR #3; numbers need the v2 proposal |
| Independent score / XP / coin multipliers | Decided | proposal v2 | No |
| Riding style packages unlocked by Style, bought with coins | Decided | `data/riding_styles.json` | No |

### G. Quiver, inventory, packs, store, menus
| Item | Owner status | Source | Native today |
| --- | --- | --- | --- |
| Quiver: one equipped design per class; midlength earned at Tier 1, gun at lvl 13 (proposal) | Decided / proposal | `SurfMeta`, proposal v2 | Native (written) |
| Packs (standard + boards-only), duplicates pay back, published odds | Decided | `data/packs.json` | Native (written) logic; no UI |
| Store: coins, packs, rotating weekly drop most prominent, No Ads, all-breaks pass that does not bypass Career | Decided 2026-12-08 | menus v2 doc | No |
| V2 menu architecture: no tab bar; main menu with avatar + board and 4 doors (Career, Free Surf big; My Surfer, Shop); 2-tap return to surfing | **Decided** 2026-12-08; v2 doc awaiting review | menus v2 doc + flow board | No |
| Detailed menu avatar (~3x the gameplay sprite) | Decided | menus thread | No |
| Studio intro | **Approved** 2026-12-05 | `App/StudioIntro.swift` | Yes |

## Porting backlog (priority order)

Each item is one or a few PRs, each compiled and tested by `ios-native` before review. Owner checkpoints are the
points where a TestFlight or simulator recording goes to Jack before the next item builds on it.

| # | Item | Why this order | Done when |
| --- | --- | --- | --- |
| P0 | `ios-native` CI; compile `beta/testflight-ready` and `game/progression`; fix compile errors | Nothing else can be trusted until it compiles | All three branches green |
| P1 | Data contract: Swift `Codable` models + a Linux test that decodes every file in `data/manifest.json` (incl. `riding_styles`, `trick_library`, `wave_catching`, `breaks`) | Single source of truth; schema drift fails in a 1-minute Linux job | Decode test green |
| P2 | Wave geometry core in Swift: the `wave3d`/`wave4` model (sections, lifecycle, peel by size, lip throw by break type), pure and tested | Everything (rider, camera, barrel, catching) sits on it | Golden fixtures from `wave4.js` reproduced |
| P3 | Wave rendering: port the approved `wave4` look to SpriteKit (pixel buffer or Metal shader), whitewater hidden behind | The approved art direction | Simulator screenshots match the prototype frames; owner checkpoint |
| P4 | Board physics + rider pose (v4/v5) behind the existing one-thumb input; four stance/direction cases; board drawn | The core feel change the owner asked for | Recorded rides replay; 4-case screenshots; owner checkpoint on phone |
| P5 | Chase camera (v4) and dynamic barrel camera + clearance (v5) | Depends on P2-P4 | 9 v5 scenarios as simulator recordings |
| P6 | Wave catching: SurfCore rules from `sim.mjs` (fixed point, regenerate fixtures), tap/hold input, camera A/B/C | Gate to every ride | Golden fixtures pass in Swift |
| P7 | Continuous Free Surf session + streaks + overlay (no results screen) | The decided main mode | UI test surfs 3 waves in a row without a results screen |
| P8 | Riding styles + trick library on the new rider (moves with rules first; 9 `needs_rules` wait) | Needs P4 | Each move has a test and a recording |
| P9 | Progression numbers v2 into `data/progression.json`; Career (top-2 rule, regions, contests) in SurfMeta | Needs owner answers on open items | SurfMeta tests |
| P10 | V2 menus: title, main menu, My Surfer, Quiver, Shop, Career map; menu avatar | Needs doc approval | UI-test journeys with tap counts |
| P11 | Packs and store UI, cosmetics pattern layer + palette swap, StoreKit (sandbox only) | Needs P10 | Simulator store flow; no live purchases |
| P12 | Breaks beyond Newport (data + backdrops) | Content after systems | Per-break screenshots |

## Single source of truth

- **Gameplay code**: Swift. `game/SurfCore` (deterministic rules, no UIKit), `game/SurfMeta` (profile, economy,
  career, store logic), `game/App` (SpriteKit, input, camera, rendering, audio). New gameplay is written in Swift
  first. JavaScript is not updated to match.
- **Gameplay numbers**: `/data/*.json`, bundled into the app, listed in `data/manifest.json`, checked by
  `npm run validate-data` and the Swift decode test (P1). Wave definitions, break tables, board classes,
  progression tables, packs, store, riding styles, trick library, wave catching, asset specs all live here.
- **Art**: generated by `tools/art/*` into `/art`; the app bundles from there.
- **Browser code** (`index.html`, `lab/`, `prototype/`, `tools/art/pixel-look/*`): kept as reference and as the
  source for porting. Historical tests stay. The existing free-carve fixtures stay the cross-language contract
  until the free-carve rules move to Swift-only (then fixtures are generated from Swift).

## Work that proceeds without the Mac

All of these produce files that the app reads directly; none need Xcode to make.

| Track | Output, ready for native | Thread |
| --- | --- | --- |
| Production art, cosmetics, board collections | `art/` sheets + `catalog.json` in the palette-swap format | art library |
| Detailed menu avatar | sprite sheet at ~3x, same palette | menus / art |
| Surf break environments | backdrops per break, `data/breaks.json` | art |
| Animation assets | rig poses as sheets + manifest | art |
| Sound effects and music | `.caf`/`.m4a` + `data/audio.json` cue table | (new) |
| Trick detection and scoring spec | `data/trick_library.json` rules + fixtures | art / gameplay |
| Career structure, economy and progression simulations | `data/*.json` + a Node or Swift-on-Linux sim report | menus |
| Board physics definitions | `data/equipment_classes.json` per class | gameplay |
| Store inventory | `data/packs.json`, `data/store.json` | menus |
| App Store preparation | metadata, screenshots from CI, privacy answers (no upload without approval) | shipping |
| Marketing infrastructure | captures from CI recordings | marketing |

## Development standards

1. Native iOS is the only production platform. No new gameplay features only in the browser.
2. A feature is validated by compiling and testing it in `ios-native`; Swift is never left uncompiled for more than
   one PR.
3. PRs are small and stacked on `production`, one system each; every PR lists its status words.
4. Approved behaviour is protected by tests (recorded rides, screenshots, fixtures) before it is changed.
5. Integration tests between systems (catching -> ride -> streak -> rewards) run as simulator UI tests.
6. Every report keeps automated, simulator, and owner-on-device results separate and never merges them.
7. Nothing is uploaded to App Store Connect without the owner's explicit approval.
