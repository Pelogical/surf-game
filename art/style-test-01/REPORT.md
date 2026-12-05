# Style test 01: bright daytime blue (SpriteCook)

Branch `art/style-test-01`, made from `production` at `89a2ab8`. Art only. No game code, rules, data or
existing sprites were changed. This is a style sample for the owner's decision, not production art.

The pictures to look at:

- `preview/mockup.png`: two 195 × 422 frames at ×4 on mid-grey, the surfer on wave v3 beside the surfer on
  the previous retry wave
- `preview/contact-sheet.png`: every cleaned image at ×4 on mid-grey, labelled, all three waves included

## Update: wave v3 (one extra image, 12 credits, owner-approved)

The owner approved the look of the retry wave but not its lip foam, view or scale. One more image was made to
fix all three. It used the same model, style text, theme text and colours as before.

- **Layout guide:** a flat-colour 288 × 512 guide was drawn by `tools/art/style-test/layout_guide.py` and saved
  as `reference/wave_layout_guide.png`. Its parts:
  - sky across the top fifth, with the horizon at y 102
  - a wave face filling the left and centre
  - a crest running from upper right (y 258) down to the left (y 362)
  - white water at the right edge and flat water at the bottom
  - a 12 × 76 px magenta marker on the lower face at x 94–105, y 336–411
  - a face beside the marker 78 px tall (crest y 338, foot y 416)

  It was uploaded as `93a0cd32-775c-40e9-a925-5999224ef0e1` at no cost (balance 940 before and after) and passed
  as `reference_asset_id` with "paint this exact layout, keep every shape where it is, remove the marker".
- **Style references:** the retry wave and the backdrop were passed in `style_asset_ids`. The prompt said to
  take only the colours, banded face and sky from them, not the lip foam.
- **Size:** requested 9:16, 288 × 512. Returned **288 × 512**. Cleaned to 195 × 422 by cropping at (46, 40)
  with no scaling, the same crop as the retry.
- **Was the layout guide followed? Partly.** The marker was removed and the lower face is open. The sky band,
  horizon line and white water at the right are where the guide put them. The foot of the face is close too
  (about y 375 in the crop against the guide's 376). But the crest wasn't kept: the model drew a tall barrel
  again, with the crest at about y 130 in the crop instead of y 298. At the marker spot (crop x ≈ 54) the face is
  **about 245 px tall against the 76 px target, so it fails scale by about 3×** (the retry was about 4×). The
  crest runs roughly level across the frame rather than sloping from upper right down to the left.
- **Lip foam: followed.** The crest breaks into hooked, claw-like fingers in clusters of different sizes,
  reaching forward over the face. Each has a crisp dark navy outline, white foam and small pale blue shapes
  inside. Spray comes off the tips, and there are no rounded drips or soft blobs.
- **Did the foam outline survive cleaning? Yes.** The outline maps to the palette's darkest navies (#01041D,
  #0A1E39, #0F2D50). Counting dark pixels touching white in the cropped area gives 1,856 in the raw file and
  1,883 in the clean one. A side-by-side zoom shows the claw outlines intact.
- **Spray: lost in cleaning.** Cleaning removed all **222 single-pixel spray dots**, because the
  isolated-pixel pass (step 4 below) treats them as stray pixels. The spray made of dots 2 px or wider
  remains. This conflicts with the foam brief. Keeping the single-pixel spray would mean exempting near-white
  pixels from that pass in `clean.py`. That wasn't done, because the owner asked for the wave to be cleaned the
  same way.
- **Other faults:**
  - **Mottling in the flat water:** faint noise in the raw flat water at the bottom falls between two palette
    entries and becomes pale blotches. This is a cleaning fault: the raw file is smooth there, so it isn't a
    logo or text.
  - **Seam:** there's a vertical seam in the face bands at about crop x 80, y 320–380.
  - **Curly marks:** a few pale blue curly marks inside the white water read slightly like scribbles.
  - **Banding:** the face is concentric bands again.
- **Other files unchanged:** the palette was not rebuilt. Wave v3 was mapped onto the existing 32-colour
  `palette.txt`, so every other clean file is byte-identical to the previous commit.

## What SpriteCook returned

The model was `gemini-nano-banana-2.1`, SpriteCook's listed default, which supports pixel art and up to 14
style references. It was run at 1K with `pixel: true` and `variations: 1`. Every call used the same style text,
theme text and 16-colour `colors` list (see `manifest.json`).

| Image | Requested (aspect, size hint) | Returned | Grid | Unique colours |
| --- | --- | --- | --- | --- |
| Backdrop | 16:9, 384 × 216 | **384 × 216** | 1 art px per px | 9,655 |
| Wave, try 1 | 9:16, 240 × 426 | **134 × 238** | 1 art px per px | 4,162 |
| Wave, retry (previous) | 9:16, 288 × 512 | **288 × 512** | 1 art px per px | 14,704 |
| Wave v3 (used) | 9:16, 288 × 512 | **288 × 512** | 1 art px per px | 12,120 |
| Surfer | 1:1, 128 × 128 | **88 × 88** | 1 art px per px | 3,830 |
| Board | 16:9, 128 × 72 (the brief's 128 × 64 is 2:1, which isn't an allowed ratio) | **318 × 318** (square) | none detectable | 7,136 |

- **Grid.** Each download was cut to 24 colours, and its colour edges were counted at every column and row
  offset for cell sizes 2, 3, 4, 5, 6 and 8. An image enlarged by k has all its edges on one offset of k. Here the
  edges are spread almost evenly: the highest-to-average ratio is 1.12–1.18 for four of the images and 1.34 at
  cell size 5 for the surfer, against k for a true grid. So none was an enlarged picture. Each image is already
  one art pixel per pixel, with colour noise on top. No grid snapping was needed.
- **Tools.** `unfake` isn't on PyPI. `proper-pixel-art` (`ppa` 2.0.0) installed, but its detected grids were
  wrong: the surfer came out as 3 × 3, the wave as 104 × 185 and the board as 253 × 229. Its output was not
  used. Cleaning uses Pillow and NumPy.
- **Size hint.** The size hint isn't respected. The wave and surfer came back smaller than asked, and the board
  came back square despite the 16:9 request.

## Cleaning (`tools/art/style-test/clean.py`)

1. Fit to size with nearest-neighbour only:
   - Backdrop: cropped to rows 52–201, so the horizon (raw row 152) sits at row 100, two thirds down.
   - Wave: cropped to 195 × 422 at offset (46, 40), with no scaling.
   - Surfer: trimmed, then scaled by 76 / (7.5 × 15) = 0.676. The raw head measures 15 px from the top of the
     hair outline to the chin, so the standing height becomes 76 px and the head about 10 px.
   - Board: the board area (318 × 103) was resized to 80 × 21. This isn't uniform: ×0.252 across and ×0.204 down,
     so the board is about 19% slimmer than drawn. That brings it to the game's 80 × 21 plan shape.
2. Built one palette of **32 colours**:
   - 64 candidates were median-cut from the backdrop and wave, and 32 more from the surfer and board.
   - Entries closer than Lab distance 6 were merged. The closest remaining pair is 6.4 apart.
   - **This differs from the brief.** A palette built only from the backdrop and wave has no skin, coral or
     hair colours and would have turned the surfer blue, so the sprites have their own candidates.
3. Mapped every image to the palette (nearest in Lab, no dithering). Alpha is fully on or off.
4. Replaced each isolated pixel (no neighbour of the same colour among its 8 neighbours) with the most common
   colour among its neighbours, in one pass.
5. Saved `clean/`, ×4 nearest-neighbour `preview/`, `palette.txt` and `checks.json`.

## Checks (clean files)

| File | Size / target | Colours (all in palette) | Alpha | ×4 preview round trip | Isolated px (before → after) |
| --- | --- | --- | --- | --- | --- |
| 01_backdrop | 384 × 150 / 384 × 150 ✔ | 21 ✔ | 255 only | identical ✔ | 1,066 → 3 |
| 02_wave | 195 × 422 / 195 × 422 ✔ | 24 ✔ | 255 only | identical ✔ | 1,421 → 3 |
| 02c_wave_v3 | 195 × 422 / 195 × 422 ✔ | 23 ✔ | 255 only | identical ✔ | 1,353 → 3 |
| 02a_wave_try1 (not used) | 134 × 238 / 195 × 422 ✘ | 20 ✔ | 255 only | identical ✔ | 884 → 2 |
| 03_surfer | 47 × 59 (no fixed target) | 17 ✔ | 0 / 255 | identical ✔ | 75 → 3 |
| 04_board | 80 × 21 / 80 × 21 ✔ | 9 ✔ | 0 / 255 | identical ✔ | 85 → 8 |

- **Palette total:** 32 colours, within the 48 limit.
- **One pixel size:** shrinking each ×4 preview by 4 and enlarging it again by nearest-neighbour changes
  nothing. Shrinking a clean file by 2 and enlarging it again changes 11–21% of pixels, so no image is made of
  doubled pixels.
- **Isolated pixels:** a few remain because one cleanup pass can't fix pixels that depend on each other.
- **Measurements:**

  | Measurement | Result | Target | Verdict |
  | --- | --- | --- | --- |
  | Surfer standing height | 76 px, by construction from the 15 px head | 76 px | pass |
  | Surfer height in the crouch, with board | 59 px | none set | n/a |
  | Board length | 80 px | 80 px | pass |
  | Wave face height at the surfer's spot (x ≈ 60) | about 300 px (crest y ≈ 52 to foot y ≈ 350, measured by eye against a ruler) | 76 px | **fail, about 4× too big** |

## Faults seen in the previews

- **Backdrop:**
  - The sun's soft glow became concentric rings: a remnant of a gradient, and banding.
  - The sky is many thin parallel bands, which reads as banding rather than a few broad bands.
  - The cloud tops have a speckled, grainy texture.
  - Otherwise it's close to the brief: flat-bottomed clouds at two distances, a pale bluff and pier a few
    pixels tall at the left, a haze band, and glint dashes with a glitter path. No text or marks.
- **Wave (retry, used):**
  - **Wrong view and scale.** It's a huge barrel seen looking into the curl, not a head-high wall seen from
    behind looking down the line.
  - The rib lines form a concentric spiral of parallel bands (banding).
  - Speckled noise inside the barrel and across the lower face looks like unintended dithering.
  - There's no distinct dark edge under the lip.
  - The source edges were soft and painterly, so the cleaned file has jagged curves.
- **Wave, try 1 (not used):**
  - Fails on size (134 × 238).
  - It's also a barrel view.
  - A diagonal seam runs across the face, and the whole face is grainy.
- **Surfer:**
  - Realistic proportions, not chibi or cartoon. The face is planes only. Rear three-quarter view, crouched,
    coral shorts, white board.
  - The back arm is raised high rather than held out.
  - Nearest-neighbour scaling by 0.676 thinned the navy outline and broke it in a few places. The arms and board
    rail have jagged steps.
- **Board:**
  - The 4× nearest-neighbour reduction dropped most of the top and bottom outline and put breaks in the coral
    stripe.
  - The tail pad is a heavy dark block, and the curves are jagged.
  - It's squeezed 19% vertically (see cleaning step 1).
- **None seen:** mixed pixel sizes, blur in the clean files, muddy near-duplicate colours (the closest pair is
  Lab 6.4), chibi figures, text or logo-like marks.

## Pose reference

The `trim` frame (column 0, FS row) was cut from `art/sprites/rider_crop_shorts-short.png`. The cell is
175 × 160 per `manifest.json`. The content box was padded and enlarged ×4 nearest-neighbour to 224 × 396 and
uploaded as asset `2a2d4eb5-58e6-4354-8eb5-19bf8b44ca3b`. The upload cost no credits (balance unchanged at 964
before and after).

**It was partly followed.** The rear view, low crouched trim and short dark hair match. The angle does not: the
reference board points straight away from the camera, but the generated board runs diagonally across the frame.
The back arm is raised rather than out. The size wasn't kept: the figure came back 88 px tall, not the
reference's 83 px content.

## Credits

| | Credits |
| --- | --- |
| Balance before | 1,000 |
| Backdrop | 12 |
| Wave, try 1 (unusable, reported) | 12 |
| Wave, retry (owner-approved) | 12 |
| Surfer | 12 |
| Board | 12 |
| Pose reference upload | 0 |
| Subtotal, first package | 60 (cap 60) |
| Layout guide upload | 0 |
| Wave v3 (owner-approved, 12) | 12 |
| **Spent** | **72** |
| Balance after | 928 |

No animations, background-removal jobs or other SpriteCook jobs were run.

## What failed, plainly

- Neither wave is the riding view the brief describes, and neither is head-high. The retry's face is about 4×
  the 76 px target.
- The first wave came back at 134 × 238, below the target size.
- SpriteCook treats size as a loose hint: it returned 134 × 238 for 240 × 426, 88 × 88 for 128 × 128, and
  318 × 318 for 128 × 72.
- The board's outline didn't survive the reduction to 80 × 21.
- The palette had to give the sprites their own colours, unlike the brief's "build from backdrop and wave".
