# Sprite tool effort log

Status: **45 key drawings plus one in-between after every key (29 new columns), waiting on the owner's review in the viewer.**

"Adjusted" counts how many times a pose's numbers were changed after its first render. Minutes were not timed per
drawing; the times at the bottom are for the whole build. Shared drawings are one drawing used in both rows.

## Drawings

| # | Drawing | FS | BS | Source | Adjusted FS | Adjusted BS |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | trim | approved | approved | `POSES.trimFS/BS` | 0 | 0 |
| 2 | C | approved | approved | `SNAP[5]` / authored at M2 | 0 | 0 |
| 3 | snap_whip | approved | approved | `SNAP[2]` / authored at M2 | 0 | 0 |
| 4 | snap_pause | approved | approved | `SNAP[3]` / `POSES.topBS` | 0 | 0 |
| 5 | bottom_lean | provisional | provisional | halfway trim to bottom (`mixPose` 0.5) | 0 | 0 |
| 6 | bottom_hold | reference | reference | `POSES.bottomFS/BS` | 0 | 0 |
| 7 | air_pop | provisional | provisional | `POSES.air*`, hips 0.38, lift 0.2 | 0 | 0 |
| 8 | air_tuck | provisional | provisional | authored tuck (owner review) | 1 | 1 |
| 9 | lunge | provisional | provisional | authored | 0 | 0 |
| 10 | pump_tall | provisional | provisional | authored | 0 | 0 |
| 11 | cutback_whip | provisional | provisional | authored | 0 | 0 |
| 12 | cutback_pause | provisional | provisional | authored | 0 | 0 |
| 13 | carve_whip | provisional | provisional | authored | 0 | 0 |
| 14 | carve_pause | provisional | provisional | authored | 0 | 0 |
| 15 | wrap (held) | provisional | provisional | authored | 0 | 0 |
| 16 | floater_climb | provisional | provisional | authored | 0 | 0 |
| 17 | floater_flat | provisional | provisional | authored | 1 | 0 |
| 18 | tube (held) | reference | reference | `POSES.barrelFS/BS` | 0 | 0 |
| 19 | drag (held) | provisional | provisional | authored | 2 | 0 |

| Shared drawing | Source | Adjusted |
| --- | --- | --- |
| prone | authored | 1 |
| wipe_top_stranded | authored | 0 |
| wipe_top_separate | authored | 0 |
| wipe_top_gone | authored | 2 |
| wipe_ww_bucked | authored | 1 |
| wipe_ww_swallowed | authored | 3 |
| wipe_ww_popout | authored | 3 |

Count: 19 columns per side, 2 sides = 38, plus 7 shared = **45** (the report says "about 47"; its own per-side list
adds up to 19, not the 20 in its tally). 8 of the 38 were approved at M2, 6 are reference poses, 31 drawings
(24 per-side + 7 shared) were authored for this set.

Most adjustments were wipeouts, and two of those were caused by the tool, not the pose: hiding the body erased the
board pixels it overlapped, which looked like a broken board. Fixed in `rig.mjs` (hidden groups are now never drawn).

## Time

- One build of all 12 variants x 52 cells: about 5 s. `sprites-check` (rebuild plus 4710 checks): about 15 s.
- Authoring the 31 new drawings, including the rig extensions for poses the reference could not draw (prone feet,
  board apart from the body, clipping under foam): one working session. Not timed per drawing.

## Could the remaining moves be made the same way at this cost?

Yes for anything that is a rider standing on, crouched on or flying with the board: 24 of the 31 new drawings took
no adjustment after the first render, because the reference rig keeps the feet on the deck, the bones the right
length and the style fixed, so a new pose is one line of numbers. The cost moves to two places. First, judging:
every authored pose is a guess until the owner or video confirms it, and the report lists most of them as needing
video reference. Second, anything where the body leaves the board or disappears into foam (wipeouts, and later the
gun bail and hold-down) needed rig extensions and several tries each, and still depends on the game drawing foam,
spray and the leash around it. Other board classes will need new board shapes in the rig before their poses can be
drawn, which this build did not attempt.

## Second pass: short shorts and in-betweens

**Short shorts.** Measured from the camera: on BS trim only 33 shorts pixels were visible (long shorts: 234). The legs
stopped at 52% of the thigh, and the torso, which is drawn after the hips, covered the waist from behind and above, so
only a sliver of colour showed between skin. Fix in `rig.mjs`, short shorts only: legs now reach 90% of the thigh, and a
raised waist with a waistband is drawn straight after the torso. BS trim now shows 289 shorts pixels. The long-shorts and
suit cells are unchanged, byte for byte (checked against `tests/approved.json`); the 144 short-shorts key cells were re-frozen
and the change is recorded there. Before/after: `review/shorts_before_after.png` (top before, bottom after; FS trim,
FS snap pause, BS trim, BS snap pause). Tries: 3 (waist height once, leg length once).

**In-betweens.** Each starts as `blend(from, to, 0.5)`, numbers and arrays mixed, a detached board blended as its
own pose, missing fields filled with the rig defaults. After a move's last key the in-between leads into trim. Held keys
(trim, tube, hand drag, wrap) get a breathing drawing instead. The skeleton, outline, cell and size checks pass on every
new cell (9888 checks).

| In-between | What was wrong with the blend | Correction |
| --- | --- | --- |
| FS snap_whip > snap_pause | none, but the reference timeline has the real frame | replaced with the reference `snapAt(6)` |
| FS snap_pause > C | none, but the reference timeline has the real frame | replaced with the reference `SNAP[4]` |
| wipe_ww_bucked > swallowed | whole body standing up in clear water between "bucked" and "under" | legs clipped at the foam line |
| wipe_ww_swallowed > popout | the rider came back up whole between two frames where they are under | board and one arm only, clipped |
| wrap breathe | (authored) | a quarter of the way toward cutback_pause, so it also leads out of the hold |
| wipe_top_gone > after, wipe_ww_popout > after | nothing follows these | authored: the board keeps tumbling or settling |

The blended headings were checked pair by pair: none crosses more than 90 degrees, and every one turns the way the
turn turns (the cutback's return to C turns back the other way, as the figure-8 does).

## Third pass: owner review of the air and the BS C

- **air_tuck, both sides:** was the reference air pose with the hips lowered, so pop, in-between and tuck looked alike.
  Now authored as a real tuck: hips down at 0.13 so the knees come up toward the chest (knee hints point up), board
  levelled (pitch 30 to 10) and drawn up under the feet (lift 0.55), spine folded forward, hands in by the knees.
  Tries: 2. Provisional, still needs video reference.
- **air_pop FS:** the front arm that pointed straight up is lowered to shoulder height. BS pop unchanged.
- **C BS (approved at M2, changed at the owner's request):** hips 0.28 to 0.22, spine further forward, hands lower,
  and the board turned down the line (heading 8 to -10, pitch -12) so the drive frame no longer reads as trim. Every
  in-between that blends with BS C follows automatically. Tries: 1.

Only these 48 key cells changed (4 drawings x 12 variants), recorded in `tests/approved.json`.
