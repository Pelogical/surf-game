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
5. **28 "land fit" menu-only items** were added as art (tank tops, tees, hoodies, cargos, jeans, beanies, bucket hats,
   caps, visor, necklaces, sandals, sneakers, booties). Pricing and placement belong to the collections thread.
6. **Fish class board art added** (64 x 21 in, semi nose, fish tail). **No fin art anywhere** (fins are dropped).
7. **Time-of-day Newport backdrops** (dawn, midday, golden, dusk, overcast) are regrades of the approved 01 backdrop, so
   the drawing doesn't change. The wave renderer tint per time of day is listed in the manifest but not implemented.
8. **Title scene** is golden hour seen from the sand, with right-handers breaking at the peak and peeling left (as seen
   from the beach) on the gameplay pixel grid. The Created Good studio intro is untouched (final as approved).
9. **Audio is synthesized, not sampled**, so there is zero licensing risk. Music style: laid-back pixel surf (pulse lead,
   tremolo chord stabs, triangle bass, light drums). Nobody has listened to it yet: it needs your ears on device.
10. **Haptics follow the decided feel**: turn haptics on the release, four tiers by power; the barrel has the strongest
    patterns (pull-in, continuous texture loop, lip hit, exit spit).
