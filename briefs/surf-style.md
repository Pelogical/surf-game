# Surf Style, animation collection and progression

Owner brief 2026-12-10 ("SURF.EXE — Surf Style, Animation Collection and Progression"). Workstream: thread "Build Surf
Style animation progression". This file is the engineering record: audit, what was built, contracts, open decisions,
phased roadmap. Build 4 integration and the Build 5 pacing / drone camera work are untouched: nothing here is wired
into the app yet, and `RideScene.surfStyle == nil` (the app's value) draws the old pixels exactly (tested).

## 1. Audit (integration/rc 3d3befb)

| Area | What exists | Verdict |
| --- | --- | --- |
| Gameplay maneuvers | FreeSim: top turns (check / snap / big hack, wraps), cutbacks, carves, floaters, airs (pop / air / big spin), barrels, pumping (Rhythm). `trName`, `trKind`, `trT/trDur`, `airT/airTicks`, `pPhase`, `inTube` expose the phase. Top-turn loadout `free.json loadout.turn` changes the rules (distance, reach, score). | Solid. It is the maneuver layer; Surf Style must not touch it. |
| Rider animation | No keyframed animations in the native game. The rider is a procedural code rig (Rig.swift) posed every frame from the board's motion (RideScene.buildPose), a compress/whip/regather body for committed turns (RideAdapter.maneuverBody), the pump cycle (pumpPose) and data-driven barrel stances (BarrelStance, art/production/anim/barrel_poses.json). | Good base. Gap: one body per maneuver, no variants, no wipeout / celebration / kickout body. |
| Riding styles | 9 archetype packages (riding_styles.json, Styles.swift): whole-body expression numbers (stance width, compression, arm activity, flow...). Bought with coins after Style rank (SurfMeta RidingStyles.swift, store). Body expression only, no physics. | Keep as the "base posture" layer. Surf Style moves sit on top. |
| Trick library art | 28 trick moves FS+BS keyframed in the browser prototype (tools/art/pixel-look, poses.mjs) | Reference only (native-only rule); the owner said the keyframed moves "look bad" on the wave. Not ported. |
| Cosmetics / collection | 172 wearables, packs, shop, rarity looks (Collection/Packs/Store.swift) | Reused: same rarity ladder (common → legendary). Moves stay out of packs and the shop. |
| Progression | Level/XP, Career, challenges, daily goals, mastery, streaks (SurfMeta) | Reused: RideReport feeds Surf Style unlocks. |
| Replays | CaptureTape: deterministic 60 Hz input tapes, recorded from the player (`-recordTape`) or scripted; CaptureDirector replays frame-exact; capture UI tests film 9:16. Drone camera (camera/drone, Build 5). | Strong foundation for highlights. No in-app replay, highlight pick, export or share yet. |
| Breaks | Newport (playable) + tube_lab research scene. Composer (WaveDesign) with conditions and curated waves. | Break personalities need new generator data; owned by the wave lead. |
| Studio | Pelogical/surfexe-media: original procedural mannequin + rig (cg_mannequin, cg_pose IK solver), markerless motion reconstruction (MediaPipe, retarget with foot pinning), rights register. | Interop built (section 5). Footage-derived motion cannot enter the game (rights). |

## 2. Surf Style system (built)

- **Maneuver vs animation.** The rules decide what happens (which maneuver, when, line, speed, score). A Surf Style
  move decides how the body expresses it: keyframed targets over the maneuver's own phase, blended onto the procedural
  pose. `SurfStyleTests.testStyleNeverTouchesTheRules` rides the real rules with and without a showcase loadout and
  asserts identical rule state every tick.
- **14 slots:** cruise, pump, bottom_turn, top_turn_fs, top_turn_bs, carve (cutbacks + carves), air, barrel_fs,
  barrel_bs, longboard, takeoff, celebration, kickout, wipeout. In-game hooks exist for 10 (RideAdapter.styleMoment);
  longboard, takeoff, celebration and kickout are `preview_only` until their ride moments exist (longboard needs a
  noseride/trim state in the rules; celebration/kickout need the post-ride beat; takeoff needs the cutscene's settle).
- **Board contact:** feet never leave the deck (longboard moves walk them along it); the pelvis is pulled inside leg
  reach after every overlay (StyleDeck.keepReach). Tested for every frame of every move.
- **Distinct silhouettes:** `testEveryMoveIsItsOwnSilhouette` fails any move whose hips, knees, chest and head stay
  within 0.05 body heights of its slot's standard (arm-only variants fail), and any two moves in a slot that are too
  alike.
- **Data:** `data/surf_style.json`, authored by `tools/surf-style/library.py` (60 moves: 14 standards + 46 to earn,
  3 of them made on the studio rig). Vocabulary is the barrel stances'.
- **Collection (SurfMeta SurfStyle.swift):** owned / equipped per slot / counters / reveal queue, saved in
  `PlayerProfile.surfStyle` (optional, old saves load). Unlocks are `count` (lifetime, small numbers) or `feat` (one
  great ride). No coins, no packs, no store (tested). Starting surfer has every standard equipped; a typical first
  session unlocks 2+ moves; ~80 mixed rides unlock most commons/uncommons and some rares, no legendary (legendaries
  are feats like a perfect 10).
- **Previews:** `StylePreview` (SurfRide, public) renders a looping card of any move through the same buildPose the
  game uses, with the slot's staged board motion; the collection screen can use it directly as a texture.

## 3. Animation library (v1)

Per slot 3–5 moves; examples: Soul Arch / Low Stalk / Hands Behind (cruise), Piston / Windmill / Long Glide (pump),
Hand Drag / Long Lean / Coiled Spring (bottom turn), Arm Throw Hack / Layback Snap / Fins-Free Whip / Quick Check
(FS top turn), Backhand Hack / Crouch Snap / Tail Lay (BS top turn), Point the Way / Full Rail Lay / Figure Eight
(carve), Indy Tuck / Stalefish / Tweaked Method / Look Back (air), Wall Drag / Tall and Calm / Lock-In Squat (FS
barrel), No-Grab Crouch / Hand on the Wall / Deep Lock (BS barrel), Cross-Step / Hang Five / Drop Knee (longboard),
Late Drop Crouch / Casual Stand (takeoff), Double Shaka / Point to the Sky / Take a Bow / Air Guitar (celebration),
Arch Out / Flick Over (kickout), Windmill Flail / Starfish / Cannonball (wipeout).

Needs rules, not animation (kept out of Surf Style on purpose): air reverse, alley-oop, full rotations, superman /
board-off airs, real noseride scoring. Those change what the board does; they belong to the maneuver layer.

## 4. Collection and equipment interface (design, not built)

My Surfer → Surf Style: 14 slot rows (icon + equipped move looping), tap a slot → a carousel of that slot's moves as
looping StylePreview cards (locked ones play too, dimmed, with "3/10 snaps" progress), rarity edge colour, Equip.
Frontside/backside toggle on two-sided slots. "New" dot from `seen`. Unlock reveal: after the ride overlay, a full
card plays the move twice (slow then real time) with a rarity flash and haptic, then "Equip now" / "Later". Only
milestone-style full screens for epic+ (owner rule: rewards as overlays, full screens for milestones).

## 5. Studio interop (built)

Contract: `tools/studio-interop/CONTRACT.md` (skeleton, rotations, coordinates, timing, root motion, board, foot
contact, phases, blending, stance, FS/BS, rendering, rights). Exporter `tools/studio-interop/export_clip.py` drives the
studio's own mannequin and IK solver (bpy 5.3 wheel, runs in a cloud thread) for three hand-keyed originals: bottom
turn, frontside snap, grab air (`data/studio_clips/`). `StudioClip.swift` retargets them; they play as moves
`studio_bottom_turn`, `studio_snap_fs`, `studio_grab_air`. Results (`StudioInteropTests`): mean upper-body error 5–6 cm
on a 1.78 m rider (pelvis frame), leg extension within 0.03, both feet planted every frame, goofy export converts to
the same pose (≤4 mm), footage-derived clips refused. Verdict: the current rig and renderer take studio motion with no
architecture change; nothing so far shows a replacement renderer would be meaningfully better for gameplay at this
pixel size.

## 6. Break personalities (proposal for the wave lead)

| Archetype (working name) | Size | Peel | Sections | Typical ride | Personality | Boards |
| --- | --- | --- | --- | --- | --- | --- |
| Newport beach break (live) | 4–12 ft | 6–7 m/s | 5–7 × 26–40 m, shifting peaks, closeouts | 15–35 s | punchy, 2–4 moves, a short barrel now and then | shortboard, fish |
| Long point | 3–8 ft | 5–6 m/s steady | 10–16 × 30–45 m, walls + bowls, closeout only at the end | 60–120 s | flow and linking, carves and cutbacks, rhythm pumping pays | all |
| Mellow longboard reef | 2–4 ft | 3–4.5 m/s | 6–10 crumbly / open sections | 45–80 s | trim, cross-step, noseride (longboard slot goes in-game here) | longboard, midlength |
| Heavy reef slab | 6–15 ft | 9–12 m/s | drop + 1–2 hollow sections + shoulder | 8–18 s | one big drop, one big barrel, high stakes | gun, shortboard |

All are original archetypes (no real spots named). They map onto existing generator keys (`breaks.json`
heightMm, peelMmps, sectionCount, sectionLengthMm, typeWeights, barrelMm) plus wave life / pacing (no-timer rule:
the ride ends when the wave does). AGENTS.md still says no playable breaks beyond Newport; the brief asks to design
them, so they ship as data with `status: "design"` once the owner confirms, after Build 5.

## 7. Replays and sharing roadmap

1. Record every ride (already deterministic): keep the last N CaptureTape-style input logs per session in memory
   (~4 KB per ride), save highlights only.
2. Highlight pick: score each 3–6 s window by judged maneuver score + rarity of equipped move + barrel depth + air
   height; pick the best window per ride and per session.
3. Replay cameras: chase (current), drone maneuver camera (Build 5), barrel cam, a low "water" angle, a beach long
   lens; slow motion (0.4x) on the peak of the chosen maneuver only.
4. Export: render the tape offline at 60 fps into a vertical 9:16 buffer (CPU renderer already runs headless and in
   tests), AVAssetWriter H.264, SURF.EXE end card, iOS share sheet. No network.
5. Personal highlight reel (local, capped), seed challenges: a wave is a seed + composer config, so "ride my wave"
   links share the seed and the score; friends ride the same wave locally. Leaderboards / multiplayer later, only
   after the core loop is stable.

## 8. Progression philosophy

Something to chase at every level, depth from creativity rather than survival: breaks (Career), boards (classes and
designs), cosmetics (wearables), Surf Style moves (earned by variety: airs, barrels, longboard waves, linked moves,
high scores), competitions, achievements, rare style feats. The starting surfer has a complete, good-looking loadout;
nothing makes them deliberately worse.

## 9. Phased roadmap

| Phase | Scope | Gate |
| --- | --- | --- |
| A (this PR) | Engine, data, 60 moves, previews, collection state, studio contract + 3 interop clips, tests | Linux SurfCore/SurfMeta tests (no Mac CI needed) |
| B (after Build 5) | App wiring: equipped loadout → RideScene.surfStyle per ride, RideReport → SurfStyleState.record, Surf Style page in My Surfer, unlock reveal, bundle data | ios-native + UI journey test; owner plays it |
| C | Hooks for preview-only slots (celebration and kickout beats after the ride, takeoff settle, longboard trim state), BS clips from the studio, more studio-made moves | owner review of previews |
| D | Replays: highlight pick, replay cameras + slow-mo, 9:16 export, share sheet, highlight reel | device test |
| E | Break personalities as data (wave lead), seed challenges | owner approves breaks |
