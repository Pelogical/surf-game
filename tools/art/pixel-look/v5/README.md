# Pixel look v5: surfing biomechanics, riding styles and the barrel

Browser prototype for Jack's "Surfing Biomechanics, Riding Styles and Barrel Experience" brief (Dec 8, 2026).
Builds on v4 (same wave, colours, pixel art, rig and world frame).

- `surfer.js`: board physics and the pose builder, now driven by researched technique: weight shifts over the
  loaded foot, compression from the controller plus g-load, the rear knee tucking in toward the front foot as the
  rail loads, shoulders and head leading rotations (backside more closed, eyes over the front shoulder), the
  trailing hand on the inside of turns, and barrel postures (backside pig dog, frontside drag hand or compact).
  Moves: trim, pump, bottom turn, snap, power carve, roundhouse, straight air, barrel.
- `styles.js`: 9 riding styles. One table of body-expression numbers per style; every move is built once.
  Styles never change physics, body heights in the tube or scoring (measured: pump speed within 1.5%, scores
  for the same line within 2%). Data with unlocks: `data/riding_styles.json` (test: tests/riding-styles.test.mjs).
- `tube.js`: barrel eligibility from the real space under the lip vs the surfer's body heights (open barrel,
  barrel, tight barrel, cover-up, no room), the line choice through the tube, closeouts, lip-contact wipeouts,
  scoring from what the board and body did, and the camera (anticipatory curved entry through the open side,
  a searched spot in the upper hollow behind the surfer with sight-line checks, adaptive field of view, follows
  the surfer out through the mouth, light and spit on the exit).
- `world.js`: the approved wave, plus break types (point, reef, beach) that change how far and thick the lip throws.
- `ctl4.js`: controls and the URL hash: `#rec=1&scen=barrel&kind=reef&ft=8&stance=goofy&style=pit_rat&debug=1&slow=0.35`.
  Scenarios: ride, trim, pump, bt_snap, carve, snap_carve, roundhouse, air, barrel, barrel_force, closeout, free.
- `build.sh` builds `index.html`; `probe2.cjs '<hash>' secs` logs steps and tube state; `geo.cjs` prints the
  clearance table per break and size; `record.cjs` records clips.
