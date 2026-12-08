# Workstream 05 decisions and assumptions (for Jack's review)

Reversible calls made without asking, newest last. Each says what to change if you disagree.

1. **Menu avatar is a separate, higher-detail sprite (64x112 art px, front-facing) drawn by code**, not the gameplay
   rider. Gameplay keeps the approved 3-tone `rig.mjs`. The avatar uses the project's 4-tone palette ramps (same
   colours as the rider and cosmetics) to read as "more detailed" in menus, per your reference of a standing pixel
   character. If you want it 3-tone to match the ride exactly, it is one constant (`deep=False`) in `avatar.py`.
2. **Reference look built as the default menu outfit**: white tank, desert-camo cargos, navy beanie, shell necklace,
   white sneakers, tan skin, brown mop hair. All appearance (hair, skin) stays free.
3. **Avatar layers are palette-indexed** (same format the app already decodes for the rider) so every Common/Uncommon/Rare
   item recolours by swapping ramps; Epic/Legendary keep the fixed colours their catalog entry gives.
4. **Five poses**: idle (breathing), blink, rest_board (hand on the equipped board's rail), cheer (jump), shaka.
   Boards stand beside the avatar at true scale (100 px = 70 in), so a longboard towers over the surfer and a fish
   doesn't reach the shoulder.
5. **Avatar art follows the collections thread's full wearable list** (`data/collection.json`, 172 items incl. the 76 new
   land fits, accessories, booties, contest prizes and Legend items; snapshot in `art/cosmetics/collection_snapshot.json`
   until that file lands). The four new free hairstyles (afro, ponytail, shaved, braids) are drawn.
   Ride-surface versions of the new water items (on the gameplay rider) are still to do: `hero.json` lists them.
6. **Fish class board art added** (64 x 21 in, semi nose, fish tail). **No fin art anywhere** (fins are dropped).
7. **Time-of-day Newport backdrops** (dawn, midday, golden, dusk, overcast) are regrades of the approved 01 backdrop, so
   the drawing doesn't change. The wave renderer tint per time of day is listed in the manifest but not implemented.
8. **Title scene** is golden hour seen from the sand, with right-handers breaking at the peak and peeling left (as seen
   from the beach) on the gameplay pixel grid. The Created Good studio intro is untouched (final as approved).
9. **Audio is synthesized, not sampled**, so there is zero licensing risk. Music style: laid-back pixel surf (pulse lead,
   tremolo chord stabs, triangle bass, light drums). Nobody has listened to it yet: it needs your ears on device.
10. **Haptics follow the decided feel**: turn haptics on the release, four tiers by power; the barrel has the strongest
    patterns (pull-in, continuous texture loop, lip hit, exit spit).
11. **Barrel stances** (`anim/barrel_poses.json`): backside = pig dog with the trailing hand on the outside (toe) rail,
    rear knee to the deck, hips low and heel-side, spine laid back across the board into the face; frontside = chest
    to the face, compact compression, lead arm to the exit, trailing hand on the face in tight barrels. Open vs tight
    targets per phase (9 phases) are blended by real clearance; head-top heights are published so the lip-contact
    check matches the drawn pose. Riding styles change expression only, never the tight fit. Tight fit: BS 0.56,
    FS 0.59 body heights. Not yet seen on device: the Swift rider (gameplay thread) consumes it.
12. **Leash and traction pad** art is drawn as overlays on each class outline (menu/quiver); not yet on the ride sprite.
13. **Style pass 2 (owner feedback, 2026-12-08)**: one rendering language for every asset, anchored on the owner's
    standing-character reference and the title scene. Rules are in `STYLE.md`. Asset ids, sizes, paths, hero.json
    layout and the board anchor are unchanged, so integration needs no code change. The reference look now uses the
    reference's own colours (peach skin, blond hair, maroon beanie, dark shoes) through recolours any player can pick;
    `referenceLook.colours` in hero.json carries them. Camo blotch colours are fixed by the pattern; recolour changes
    the base. Gameplay rider (rig.mjs) untouched.
14. **In-water cosmetics (2026-12-08)**: the gameplay rider keeps the approved rig.mjs look. Wearables reach it as
    (a) the base variant (hair x lower: 12 sheets, all now bundled), (b) part ramps, and (c) accessory overlay strips
    drawn by the same rig on the same cells (`art/sprites/overlays/`, 26 strips: hood, top rash/vest/impact per hair,
    neck, wrist, booties, leash, pad patterns). `art/sprites/ride_cosmetics.json` maps all 130 ride wearables.
    Patterns are too fine for the 76 px rider: at ride scale an item shows its main + accent colour; Legendary items
    palette-cycle. Necklaces sit under a full suit and are mostly hidden from the behind camera (honest, not a bug).
    Base sheets are pixel-identical to before. Shipped sprite budget raised 2 MB -> 3 MB (now ~2.25 MB).
15. **Garment patterns on the code rig (2026-12-08)**: WS01 draws the in-water rider from the code rig (RideView), not from sprite sheets, so overlays alone can't
    show patterns there. `tools/art/sprites/patterns.mjs` now gives every `pat` / `suitPat` / `topPat` id in
    data/collection.json as a pure function of (kind, t, s, phase, x, y): rig2's 30 rules unchanged (tone clamped
    to the 3-tone ramp) plus 10 new ones for the contest prizes and Prism (pinline, cobble, sandbar, cape, cliff,
    reef, bay, tow, fog, prism). Fixtures in art/cosmetics/pattern_fixtures.json are the Swift contract
    (tests/patterns.test.mjs keeps them in step); porting notes in art/cosmetics/PATTERNS.md. Reversible: the
    Swift side can drop or replace any id without touching base art.
16. **Tube interior target (owner reference, 2026-12-08)**: Jack's tube-angle photo (camera inside the barrel looking
    at the exit) is the look target for the barrel view. `tools/art/production/tube.py` draws it as one 195 x 422
    art-pixel frame on the barrel canvas with the real `tubecam_hold` rider: round exit with sky and a low far
    horizon, a white lip rim round the top of the exit, the lip pouring down the left as a pale translucent curtain
    with falling streaks, green translucent ceiling, teal wall rising on the right, deep blue trough with ripple
    arcs, flow lines spiralling out of the exit, light coming through the water (brightest at the rim), and only a
    small foam ball in a corner. `art/production/env/tube_colors.json` is a drop-in proposal for
    data/presentation.json `barrel.colors` (same keys and ramp lengths). The renderer and camera stay WS01's.
