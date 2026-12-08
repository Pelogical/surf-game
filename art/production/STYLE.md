# SURF.EXE production art: style rules (pass 2)

Anchors: the owner's standing-character reference (tank, camo cargos, beanie, necklace) and the title scene.
Every rule below is enforced in code (`tools/art/production/lib.py`, `avatar.py`, `boards_hero.py`, `ui.py`, `env.py`).

## What was off in pass 1
- Uniform 1px navy outline around everything: read as a generic asset pack, not hand-drawn.
- Pillow shading: a highlight ring on every lit edge plus a dark rim on every far edge, on every part.
- Cold, saturated colours (blue-white cloth, cyan/lime accents, navy ink) that didn't match the warm, slightly muted reference.
- Avatar: small head, long torso, white-and-pupil eyes, red mouth and anatomy marks: realistic, busy face.
- Camo in pale khaki round blobs; cargos straight; a bulky shell collar; a navy beanie with a pom.
- Boards: dithered rails and a long gloss streak (noise at 1x); icons and packs each with their own colour logic.
- Title: Bayer dither across the whole sky, ocean and sand; bright green grass.

## Rules now
1. **Palette.** One shared, slightly muted palette: every ramp is softened and its two shadow tones lean toward one
   warm ink (#2B2129). Whites are warm paper, not blue-white. UI, icons, packs and effects snap to this palette.
2. **Outline.** Selective: ink on the shadow side (below/right of a shape), the shape's own darkest tone on the lit
   side (above/left). Same rule for avatar layers, boards and UI.
3. **Shading.** Flat base + one shadow band on the far side. Highlights only where a part needs one (hair shine,
   beanie crown, board gloss: a 3-pixel cluster, never a streak). No dithered shading on objects.
4. **Avatar proportions.** Head drawn 13% larger (rasterised at native pixels, no resampling), torso 2px shorter and
   2px broader, thicker arms and legs, broader hands and shoes. Same canvas (64x112), ground line and board anchor.
5. **Face.** 1x2 dark eyes, 2px brows, one nose pixel on the shadow side, a 2px mouth in deep skin; open mouth for
   cheer only. Same face on every outfit.
6. **Clothes.** All wearables drawn on the one body with the same outline/shading rules; patterns snap to 2px clusters
   (camo) so they read at 1x. Baggy fits pool at the hem.
7. **Boards.** Same outlines, graphics and schemes; flat fills, 1px lit rail, 2px solid shadow rail, quiet stringer
   and pad, small solid maker's mark.
8. **Title scene.** Solid colour bands with short 4x4 Bayer seams between them (no full-field dither), calm horizontal
   water texture, clean whitewater with one shadow row, muted dune grass.
