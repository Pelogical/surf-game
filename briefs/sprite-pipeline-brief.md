# SURF.EXE — Agent brief: rider sprite tool (v2)

Written 2026-12-04. Replaces the earlier "rider sprite pipeline" brief. For a coding agent working in
`Pelogical/surf-game` on the owner's Mac. Follow it literally. Where it is silent, pick the simplest option and list
the choice in your final report. Where it disagrees with `briefs/decisions-brief.md`, the decisions brief wins and
you report the disagreement.

## 0. What changed from v1, and why

| v1 | v2 | Reason |
| --- | --- | --- |
| Rebuild the rig in Blender | Extend the existing JavaScript rig | The JS file already draws the look the owner approved. Homebrew cannot install Blender on this Intel Mac without compiling from source |
| Bottom turn 8 frames, air 10 frames, 12 fps | Three drawings per move | Owner: "the animations need to be simple. just a few frames of pixelated graphics" |
| Separate layer sheets with per-frame order and occlusion masks | One baked sheet per body-shape variant, colours by palette swap | Removes the hardest part. Colour never needs new art |
| Pinned to rules 0.13.0 timing | No timing in the art | The game owns timing. The art supplies poses |

Do not install Blender. Do not add npm packages. Node's standard library is enough.

## 1. Goal

Turn `tools/art/sprites/reference/rig-preview.js` into a command-line tool that writes pixel sprite sheets of the
rider, and a viewer page the owner opens to judge them at phone size. First build: two moves only.

The owner approved this look from screenshots of that script's output. Do not restyle it. Do not change its
proportions, camera angles, palette, outline rule or shading rule.

## 2. Do not touch

- Anything under `/game`, `/prototype`, `/data`, `/tests`, or the root prototype files. No rules changes.
- `tools/art/sprites/reference/rig-preview.js`. It is the frozen reference. Copy it; edit the copy.
- `main`, the Vercel deployment, App Store Connect.
- No real surfers' likenesses, no real brands.
- Do not build more moves than section 5 lists. Stop and report after milestone M3.

Work on a new branch `art/sprite-tool` cut from `production`. Commit and push the branch. Do not merge it.

## 3. How the reference script works (read this before coding)

It exports one object, `G2`. It runs in Node as it is:

```js
const G2 = require('./tools/art/sprites/reference/rig-preview.js');
const cv = G2.sprite(G2.POSES.trimFS, {}, 76, { goofy: 1 });
```

- `G2.sprite(pose, look, S, opt)` returns a canvas object: `{ w, h, part[], tone[], ox, oy, tail }`.
  - `S` is pixels per body height. **Use 76.** That gives a 175 x 160 cell.
  - `part[i]` is a part name or `null` (empty). `tone[i]` is 0 light, 1 base, 2 shade.
  - `ox, oy` is the pivot: the centre of the board, in cell pixels.
  - `opt.goofy` flips the stance. `opt.noFx` leaves out spray. `opt.noShadow` leaves out the shadow.
- Part names: `skin hair shorts suit panel deck gfx gfx2 pad bottom ink fx shadow`.
- `look` picks shapes and colours. Shape options: `hair` = `crop | mop | long`; `shorts` = `long | short`;
  `suit` = `null | 'spring' | 'full'`; `gfx` = `stripe | dip | slash`. Colour options are keys of `G2.RAMP`.
- `G2.color('part:tone', look)` returns the hex colour for a pixel.
- `G2.mirror(cv)` flips a canvas left to right.
- `G2.POSES` holds single poses. `G2.SNAP` holds seven frontside snap keyframes as `[frame, pose, heightOnFace]`.
- `G2.scene(v, G2.CAM.medium, mirrored)` draws the Newport wave backdrop as a 195 x 422 grid of colour codes;
  `G2.sceneColor(code)` gives the hex. `scene` also returns `rider`, the pixel where the sprite pivot goes.

A pose is a plain object: `th` heading, `pi` pitch, `ro` bank (degrees); `P` hip position; `hy` hip yaw; `sp` spine
direction; `sw` shoulder yaw; `st` shoulder tilt; `hf`, `hb` front and back hand targets; `lk` look direction;
optional `kb` back-knee hint, `lift` height off the water, `fx` spray type. Positions are in body heights:
X toward the nose, Y toward the toes, Z up.

## 4. The one rule about stance and direction

Author every pose **on a left-hand wave** (wave face on screen left).

| Case | How to render it |
| --- | --- |
| Goofy on a left (frontside) | frontside pose, `goofy: 1` |
| Regular on a left (backside) | backside pose, `goofy: 0` |
| Regular on a right (frontside) | take "goofy on a left" and mirror it |
| Goofy on a right (backside) | take "regular on a left" and mirror it |

So the tool only ever renders two sets: **FS** (frontside pose, goofy) and **BS** (backside pose, regular). The game
mirrors at run time. Never make a backside pose by mirroring a frontside one; they are different body positions.

## 5. What to draw in this build

Every move is at most three drawings: **whip** (the fast part), **pause** (the held key pose), **drive** (the low
crouch on the way out). The drive drawing is shared: one crouch per side, named `C`, reused by every move.

| Id | Side | Frames | Where the pose comes from |
| --- | --- | --- | --- |
| `trim` | FS | 1 | `POSES.trimFS` |
| `trim` | BS | 1 | `POSES.trimBS` |
| `C` | FS | 1 | `SNAP[5][1]` (the "Recovery" keyframe) |
| `C` | BS | 1 | Author it: `POSES.trimBS` with `P[2]` lowered to about 0.28, spine tipped forward (`sp[0]` about 0.25), both hands lower and forward |
| `snap` | FS | 2 new + `C` | whip = `SNAP[2][1]` ("Lip contact"); pause = `SNAP[3][1]` ("Extension + tail release") |
| `snap` | BS | 2 new + `C` | pause = `POSES.topBS`; whip = author it: between `POSES.bottomBS` and `POSES.topBS`, board near vertical (`th` about 80, `pi` about 48), lead arm reaching up toward the lip |

Milestone M3 adds two more moves, same pattern:

| Id | Side | Frames | Where the pose comes from |
| --- | --- | --- | --- |
| `bottom_turn` | FS, BS | lean-in, held crouch, then reuse `trim` | held crouch = `POSES.bottomFS` / `POSES.bottomBS`; lean-in = halfway between that side's `trim` and the held crouch (use the reference's `mixPose` logic at t = 0.5) |
| `air` | FS, BS | pop, tuck, then reuse `C` | tuck = `POSES.airFS` / `POSES.airBS`; pop = same pose with the body extended (`P[2]` about 0.38) and `lift` 0.2 |

Backside poses you author are **provisional**. The research found no written breakdown of the backside snap. Say so
in the report and in the manifest (`"provisional": true`). The owner surfs and will judge them by eye.

Render every drawing with `noShadow: 1` and `noFx: 1`. Spray and shadow are drawn by the game, not baked in.

## 6. Variants and colour

Shape changes need their own drawings. Colour changes never do.

- **Shape variants to bake:** hair `crop | mop | long` x lower body `shorts:long | shorts:short | suit:spring |
  suit:full` = 12 variants. Board graphic `stripe` only in this build.
- **Colour:** each output pixel stores a palette index, not a colour. Index 0 is transparent. For the rest:
  `index = 1 + partIndex * 3 + tone`, with `partIndex` from this fixed order:
  `skin, hair, shorts, suit, panel, deck, gfx, gfx2, pad, bottom, ink`. (`fx` and `shadow` never appear.)
  That is 34 indices. Recolouring is swapping the palette. Write the default palette from `G2.color` with `G2.LOOK`.

## 7. Files to create

```
tools/art/sprites/
  rig.mjs          copy of reference/rig-preview.js as an ES module; add exports for skeleton() and mixPose()
  poses.mjs        the move table from section 5, including the poses you author
  png.mjs          indexed PNG writer (below)
  build.mjs        renders everything, writes sheets + manifest + viewer data
  validate.mjs     the checks in section 9; exits 1 on any failure
  viewer/index.html
  tests/*.test.mjs
art/sprites/
  rider_<variant>.png      one sheet per shape variant, e.g. rider_mop_shorts-long.png
  manifest.json
  review/contact_snap.png  contact sheet (RGB, scaled 3x)
  review/contact_cases.png
  EFFORT.md
```

Add to `package.json` scripts: `"sprites": "node tools/art/sprites/build.mjs"`,
`"sprites-check": "node tools/art/sprites/validate.mjs"`. Change nothing else in that file.

**Sheet layout.** One row per side (row 0 FS, row 1 BS). Columns in this fixed order:
`trim, C, snap_whip, snap_pause` and, after M3, `bottom_lean, bottom_hold, air_pop, air_tuck`.
Cell 175 x 160. All variants use the same layout.

**`manifest.json`** (write exactly these keys):

```json
{
  "tool": "sprite-tool v2",
  "cell": [175, 160],
  "pivot": [ox, oy],
  "pixelsPerBodyHeight": 76,
  "authoredOn": "left",
  "sides": ["FS", "BS"],
  "columns": ["trim", "C", "snap_whip", "snap_pause"],
  "partOrder": ["skin","hair","shorts","suit","panel","deck","gfx","gfx2","pad","bottom","ink"],
  "defaultPalette": ["#00000000", "#FFE9A3", "..."],
  "variants": [{ "id": "mop_shorts-long", "file": "rider_mop_shorts-long.png", "hair": "mop", "lower": "shorts:long" }],
  "moves": {
    "trim": { "frames": ["trim"] },
    "snap": { "frames": ["snap_whip", "snap_pause", "C"], "phases": ["swing", "regather", "boost"] }
  },
  "provisional": { "BS": ["C", "snap_whip"] },
  "mirrorRule": "rights are the lefts flipped horizontally; FS on a left is goofy, BS on a left is regular"
}
```

`pivot` must be the same for every cell. Read it from the canvas (`cv.ox`, `cv.oy`) and fail the build if any cell
differs.

**`png.mjs`.** Write an 8-bit indexed PNG with Node's `zlib`:
signature `89 50 4E 47 0D 0A 1A 0A`; chunks `IHDR` (width, height, bit depth 8, colour type 3, 0, 0, 0), `PLTE`
(3 bytes per index), `tRNS` (one alpha byte per index; index 0 = 0, others 255), `IDAT`
(`zlib.deflateSync` of rows, each row prefixed with filter byte 0), `IEND`. Each chunk is
length (4 bytes, big-endian), type, data, CRC-32 of type + data. Use `zlib.crc32` if this Node has it, else a
table-based CRC-32. Also export a helper that writes a plain RGB PNG (colour type 2) for the contact sheets.

**Contact sheets.** `contact_snap.png`: FS row then BS row, each showing `trim, snap_whip, snap_pause, C, trim`,
default look, scaled 3x with nearest-neighbour, on background `#1A1F3A`.
`contact_cases.png`: the `snap_pause` drawing in all four cases from section 4, labelled is not required.

## 8. Viewer

`tools/art/sprites/viewer/index.html`, opened by double-click (no server). The build writes
`viewer/sheets.js`, a script that sets `window.SHEETS = { manifest, sheets: { variantId: [palette indices…] } }`,
so the page needs no network. The page:

- Shows a 390 x 844 phone frame. Inside, draw the Newport backdrop from `rig.mjs`'s `scene()` at 2 screen points
  per art pixel, and the sprite at the `rider` position, pivot aligned. Use nearest-neighbour scaling
  (`image-rendering: pixelated`, `imageSmoothingEnabled = false`).
- Controls: move (`trim`, `snap`, later `bottom_turn`, `air`); stance (regular, goofy); wave (left, right);
  hair (3); lower body (4); skin colour (3 ramps); shorts or suit colour (pink, violet, teal, navy); play and pause.
- Playing a move loops: `trim` 600 ms, then each frame of the move for 420 / 180 / 300 ms (swing, regather, boost),
  then back to `trim`. These numbers are for the viewer only. Put them in one constant at the top of the script.
- Shows a line of text naming the case, e.g. "goofy on a left = frontside".
- Stance and wave pick the side and the flip using the table in section 4. Colours are applied by palette swap.

## 9. Checks (`validate.mjs`)

Fail with a clear message naming the drawing:

1. Every sheet is the expected size and uses only indices 0 to 33.
2. Pivot identical across all cells.
3. Bone lengths: for every pose, thigh and shin are 0.245 and upper arm and forearm 0.16 and 0.155 body heights,
   within 2%. Use `skeleton()`.
4. Feet on the deck: front ankle at (0.23, 0, 0.035), back ankle at (-0.27, 0, 0.035), within 0.01.
5. Closed outline: in every cell, no pixel that is non-empty and not `ink` touches an empty pixel
   (up, down, left, right).
6. Mirror: for every cell, `mirror(cv)` has the same number of filled pixels as `cv`, and its pivot is
   `w - 1 - ox`. The pivot is not the cell centre (it is x = 88 in a 175-wide cell), so the game and the viewer
   must flip a sprite **about its pivot**, not about the cell centre. Do not compare a mirrored regular render with
   a goofy render: they are different cases (mirroring also flips the wave direction) and will not match.
7. No cell is empty, and no drawing touches the edge of its cell.
8. Whole build runs in under 60 seconds and `art/sprites/` is under 2 MB.

Also run before every commit, to prove nothing else moved: `npm test` and `node tools/validate-data.mjs`.
Add at least: a unit test for the index formula, one for the PNG writer (write then re-read the IHDR), one for the
manifest keys. Tests go in `tools/art/sprites/tests/` and run with `node --test tools/art/sprites/tests/*.test.mjs`.

## 10. Milestones

- **M1.** `npm run sprites` writes the 12 sheets, the manifest and both contact sheets for `trim`, `C` and `snap`.
  `npm run sprites-check` passes.
- **M2.** The viewer works from disk and shows all four stance and direction cases. Save a screenshot of each case
  at the snap pause to `art/sprites/review/`. **Stop and tell the owner to open the viewer.** Wait for his answer.
- **M3 (only if the owner approves the look).** Add `bottom_turn` and `air`. Checks pass. Fill in `EFFORT.md`.

`EFFORT.md`: a table of minutes spent per drawing and how many times each pose was adjusted, then one paragraph:
could the remaining moves be made the same way at this cost? The planned full shortboard set is about 47 drawings
(see `reports/surf-moves-and-animation.md`, section "The 15 opportunities").

## 11. Final report (write it as your last message)

1. What was built, with file paths.
2. Check results, pasted.
3. Every pose you authored yourself, with its numbers, marked provisional.
4. Every choice you made where this brief was silent.
5. Anything that looked wrong to you in the drawings, even if the checks pass.
6. What you did not do.

## 12. Known limits (do not fix in this build; list them in the report)

- An asymmetric board graphic swaps rails when a frame is mirrored.
- Hair styles differ by only a few pixels at this size, and teal shorts are hard to see against the wave.
- 12 shape variants per drawing will not scale to many clothing shapes. Layering can come later.
- Other board classes, the remaining moves and the wipeouts are out of scope.
