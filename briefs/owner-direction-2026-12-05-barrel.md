# Owner direction, 2026-12-05: the barrel

The owner's decisions for sprint A, "the barrel", as given in the sprint brief of 2026-12-05. They are recorded here as
given; the consolidated form is in `decisions-brief.md` sections 4, 5, 6 and 14. Where the brief left a value open,
the sprint chose one: those choices are listed at the end and are **proposed**, not the owner's.

## Decided by the owner

1. **The barrel is the best thing a player can do.**
2. **No exit, no points.** A fall inside the barrel pays nothing.
3. **One thumb.** Inside the barrel the only job is steering left and right.
4. **Sweet spot**: about 35 degrees round the curve from the bottom of the screen, higher on bigger waves.
5. **Camera**: third person, behind the surfer, looking down the line.
6. **Look**: not a closed tube. The fold progresses down the line, the lip's edge is clean white pixel spray, the shore
   side is open (flats, horizon, sky), and the foot of the wave blends smoothly into the flats.
7. **Slow motion on the pull-in.**
8. **Very powerful haptics.**
9. **Points rack up on screen** from depth, time and wave size, and bank on the exit.
10. **A deep, long, clean barrel pays about 20 big turns.**
11. **Barrels at any break**, more often at bigger ones.
12. **Falls in the barrel get their own animations.**
13. **Backside default stance is the rail grab.**
14. **Board nose 15 degrees off down-the-line**, toward the lower part of the wave, mirrored with the wave's direction.
15. **Newport waves are about 1.7 m.** How tall they are drawn belongs to sprint B.

## What the brief asked to be built

- Rules (`data/free.json` `tube`): the sweet spot as data, a narrowing band, a grace timer, an upper limit that follows
  the band's top, a lower limit, an upward drift, reduced steering, hand drag ignored inside, the pot (target about
  20 big hacks), events for each band edge, each fall reason (high, low, foam), the pot each tick and the exit with
  its banked amount; a hollow weight and barrel size per break (Newport small and only on its largest waves;
  `tube_lab` stays the tuning scene).
- The barrel view (`game/App/BarrelRenderer.swift`), the tell, the pull-in, holding, the exit, the fall, slow motion,
  Core Haptics, and the barrel-camera drawings for every variant, frontside and backside.

## Chosen by the sprint where the brief was silent (proposed)

Every one of these is a value in `/data` and is provisional until the owner has tried it on the phone.

- **The pull-in is steering.** Lined up inside the starting band near a throwing barrel, the rider is drawn into the
  pocket (`tube.pullInMm`, `pullInMmps`, `pullInDepthQ10`); a rider who never steers in rides past.
- **The pocket pace.** While covered, a higher line stalls deeper and a lower line drives toward the mouth
  (`tube.lineDriveMmpsPerHQ10`, `exitDriftMmps`). Depth multiplies the pot, so holding high in the band pays more.
- **Newport barrels** only on waves of 1.5 m and over (`breaks.json` `hollowMinHeightMm`), hollow weight 1, barrel
  2.4–3.4 m. About three in ten Newport waves of that size throw one.
- **Slow motion** eases out once the pull-in is over and the rider is inside the band, or after 1.5 s at the latest.
- **The tell** starts 1.8 s before the foam reaches a hollow section. It is drawn over the riding view in screen
  fractions, because the riding renderer belongs to sprint B and does not expose its projection.
- **The barrel fall** shows the fall drawing for 0.7 s, then the existing white-water wipeout.
- **The sweet-spot lane** shows on the first barrel since the app was opened, and in practice.
- **A practice spot** setting on the title screen (Newport, a 1.7 m Newport wave that throws, the tube lab), so the
  barrel can be tried on the phone without the lineup.
