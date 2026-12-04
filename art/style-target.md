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
