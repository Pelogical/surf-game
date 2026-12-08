# Garment patterns on the code rig

`tools/art/sprites/patterns.mjs` covers every pattern id that `data/collection.json` uses in `pat`, `suitPat` or `topPat`. That's 40 ids:

- 30 are ported unchanged from rig2's `PAT`.
- 10 are new for the contest prizes and the Prism Legendary: pinline, cobble, sandbar, cape, cliff, reef, bay, tow, fog and prism.

The cross-language contract is `art/cosmetics/pattern_fixtures.json`, and `tests/patterns.test.mjs` keeps the two in step. To regenerate both, plus a review sheet:

```
node tools/art/sprites/pattern_fixtures.mjs --preview /tmp/patterns.png
```

## Contract

```
pattern(id, kind, t, s, { phase, x, y }) -> nil | (part: base | acc | acc2, tone: 0...2)
```

| Input | Meaning |
| --- | --- |
| `kind` | `hip` (waistband/seat), `legF`, `legB`, `torso` (top or suit body), `arm` (sleeves; follows the `legB` rules) |
| `t` | 0 to 1 along the part. 0 is the waist, shoulder or top end; 1 is the hem, ankle or wrist. |
| `s` | -1 to 1 across the part. 0 is the centre line. |
| `phase` | 0 to 1 over one loop. One loop is 2 s, which is 12 frames at 6 fps (the same rate as `ride_cosmetics.json` `cycle`). Only the animated ids read it: circuit, lava, aurora, stars, holo, prism. |
| `x`, `y` | Integer screen pixel. Only used for 2 px dithering (sunset, fog). |

What `part` means:

- `base` is the garment's own colour: `shortsCol`, `suitCol` or `topCol`.
- `acc` is `accCol`.
- `acc2` is `acc2Col`, or `accCol` when the item has no `acc2Col`.
- `nil` means keep the pixel the rig drew.

What `tone` means:

- Tone runs 0 (lit), 1 (mid), 2 (shadow) on the 3-tone ramp.
- **Static ids** return a lit-side tone. Where the rig shades a pixel (its own tone is above 0), add 1, capped at 2, as rig2 did.
- **Absolute ids** (the `absolute` list in the fixtures: the animated six plus sunset) already include their light, so draw them as returned.

## Porting traps

1. **`hsh` multiplies in double precision.** The second multiply is not an `imul`. A Swift port has to round through `Double`:
   ```swift
   func hsh(_ a: Int, _ b: Int) -> Double {
     var h = Int32(truncatingIfNeeded: a &* 374761393 &+ b &* 668265263)
     let x = Int32(bitPattern: UInt32(bitPattern: h) ^ (UInt32(bitPattern: h) >> 13))  // signed, as in JS
     let p = Double(x) * 1274126177.0
     h = Int32(truncatingIfNeeded: Int64(p))
     let u = UInt32(bitPattern: h) ^ (UInt32(bitPattern: h) >> 16)
     return Double(u) / 4294967296.0
   }
   ```
   `h ^ (h >>> 13)` is a *signed* int32 in JS, so convert it to `Double` from `Int32`, not `UInt32`. The hashing ids are hibiscus, palms, leopard, camo, tiedye and stars, and their fixtures catch any slip.
2. **`%` keeps the sign in JS, as `truncatingRemainder` does in Swift.** Wherever the code wraps into 0 to 1, it uses `((v % 1) + 1) % 1`.
3. **Fixture grid.** Row `i` samples `t = i/16` with `y = i`; column `j` samples `s = -1 + j/8` with `x = j`.

   | Code | Meaning |
   | --- | --- |
   | `.` | nil |
   | `0` `1` `2` | base tone |
   | `a` `b` `c` | acc tone 0/1/2 |
   | `x` `y` `z` | acc2 tone 0/1/2 |

## Readability at ride scale

A ride-scale leg is about 6–9 px wide, so the large-scale patterns read as texture rather than motif: hibiscus, palms, koi, cobble and leopard. Stripes, bands, hems, panels and the animated ones read clearly. That is acceptable for Epic and below. A Legendary item's main read should come from its colour cycle and animated pattern, not fine detail.
