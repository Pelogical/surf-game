# Owner direction, 5 December 2026: the wave and backdrop art

Recorded from the sprint B brief ("the wave and backdrop art"), which carried the owner's decisions of the day. Labels
follow `briefs/decisions-brief.md`: **Decided** is the owner's; **Not approved** is waiting on him.

## Decided

1. **The look of style test 01 is approved**: bright daytime blue, detailed pixel art, about 32 colours, clean
   clusters, hue-shifted ramps of 4 to 6 tones. (Style test: branch `art/style-test-01`, `art/style-test-01/REPORT.md`;
   palette `art/style-test-01/palette.txt`.)
2. **Realistic scale.** Nothing mini or cartoonish. The surfer is 76 art pixels per 1.7 m of body height and stays
   exactly as the sprite tool draws them.
3. **Newport waves are true head-high**: the drawn face is about 1.7 m, the surfer's own height. (Before this the riding
   view drew it at about 3.1 m.) Change how tall the wave is drawn, not the rules.
4. **The whole game is 2D pixel art used so that it reads as 3D**: painted pieces placed and scaled on the wave shape
   the app already computes.
5. **The lip breaks over in an arch toward the shore**, furthest over next to the white water and only feathering far
   down the line. Approved.
6. **Lip foam**: one connected, lumpy mass with an uneven edge, in the style of a woodblock-print great wave. Four tones
   inside (white, pale blue, light blue, grey-blue), a dark navy outline, tips that hook under. Not long separate
   streaks. Approved.
7. **Heavy white pixel spray off the lip**: thick next to the foam, thinning with distance, climbing higher than it
   spreads. Approved.
8. **The foot of the wave blends smoothly into the flats.** No hard edge.

The approved lip, spray and face come from a still-frame Python study (kept as `tools/art/wave/lipmock.py`; the
approved frame is `python3 tools/art/wave/lipmock.py 3.15 3.98 out.png`, the head-high framing `1.7 2.55`).

## Not approved yet

9. **White water behind the rider.** The owner wants the texture of pixel-art rushing white water (a river rapid or a
   waterfall seen close): mostly white, with pale and light-blue flow shapes that curve with the water, and dark blue
   only in small deep pockets. He rejected:
   - flat blocks,
   - scalloped curls with eyelet openings,
   - straight vertical streaks,
   - even noise with scattered dark dots.

   It is built as a swappable piece, so it can change without touching the rest. Two variants can be compared on the
   phone from the debug overlay.

## How sprint B built it

See `game/README.md` ("Wave and water") and `data/presentation.json` (`waveArt`, `ridingCamera`). Values that the
study did not fix are Claude's provisional choices and are listed in the sprint B report.
