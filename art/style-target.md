# Art style target (owner, 2026-12-04)

The owner supplied a screenshot of a portrait, behind-the-rider pixel snowboarding game and called it "the perfect
example of what the game's graphics and character model should look like" and "the minimum we need" for players to
care about their character and for tricks to feel satisfying. The screenshot is a reference for quality and approach
only; nothing from that game is copied or stored in this repo.

What the reference does, and what SURF.EXE therefore needs:

| Reference | Requirement for SURF.EXE |
| --- | --- |
| Rider seen from behind at a three-quarter angle, about a quarter of the screen height | Surfer sprite roughly 80-110 px tall on a ~240 px wide portrait canvas; the current stick figure and 216 px buffer are far below this |
| Body parts read separately: hat, jacket with a back graphic, sleeves, gloves, trousers, boots, board with its own graphic | Character drawn as separable layers (hair, torso/rashguard or bare back, boardshorts, board) so cosmetics can be swapped and recoloured |
| Shaded with several tones per colour, dark outline, clear silhouette | 3-4 tone ramps per material, outlined sprites, readable against the wave face |
| Soft ground shadow under the board | Board shadow / reflection on the face, plus spray |
| Detailed, dithered scenery with real depth; course drawn in perspective toward a far target | Wave face, lip, white water, horizon and shore painted at the same density; depth cues down the line |
| Portrait screen, one small score readout, nothing else | Portrait-first layout, minimal HUD |

Open: frame counts per trick, exact canvas size, and whether sprites are hand-drawn, generated (SpriteCook) or both.

## Spot-select screen (owner, 2026-12-04)

Reference: the rotating-globe team-select screen from a 2003 console hockey game (described only; not stored or copied).
Owner wants the same idea for moving between surf spots:

- A globe the player spins; each surf spot is a marker on it, and the selected spot's name and details show in a panel.
- A stats panel for the selected spot (the reference shows labelled bars with numbers).
- Some spots shown as locked. Selecting a locked spot presents the paid upgrade.
- At the top of the screen: the player's level, and a bar showing progress to the next level (owner, confirmed 2026-12-04).

Open: what earns progress toward a level and what a level gives; which spots, what unlocks by play versus by purchase, the price and form of the paid version, and what the
panel's bars measure (wave size, speed, barrel, difficulty are candidates, none decided). Only Newport and the tube
test scene exist as playable data today. On a touch screen there is no hover: "hover" is taken to mean selecting a spot.

## Character customisation screen (owner, 2026-12-04)

Reference: an image of a character dress-up laid out as an old desktop paint program window (described only; not stored).
Owner: "so sick for customization but leave it just for that. dont over use this visual."

- The customisation screen is framed as a retro paint-program window: title bar, menu row, tool grid on the left.
- A scrolling column of item slots (one per clothing/gear category) beside the canvas.
- The character stands on the canvas, full body, with a ground shadow; the item being tried shows on them.
- The colour palette strip along the bottom is how items are recoloured.
- **Scope rule: this window look is used on the customisation screen only.** Title, globe, HUD and other menus do not use it.

Build note: the frame is our own retro-window design. It does not reproduce a real program's name, logo, icons or
wording, and the reference's character, clothing and stickers are not copied.
Open: the item categories for a surfer (hair, boardshorts, board, wetsuit/rashguard, leash, wax are candidates; none decided).
