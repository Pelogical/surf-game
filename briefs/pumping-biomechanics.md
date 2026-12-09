# Pumping: biomechanics notes behind the pump cycle

Owner brief 2026-12-09 ("Pumping mechanics, animation and momentum refinement") asked for a pump animation built on
how real shortboarders generate speed. These notes are what `RideScene.pumpPose` (game/SurfCore/Sources/SurfRide) is
built from. They come from written coaching material, listed at the end; nobody watched footage frame by frame for
this pass, so the timings below are the coaching consensus, and the next step is a side-by-side with real clips.

## The cycle

The board swings up and down the face in a shallow S. One full pump is one swing up and one swing down.

| Part of the cycle (rules phase) | Board | Legs and hips | Weight | Upper body |
| --- | --- | --- | --- | --- |
| Climbing (0.5 to 1.0) | heading up, rail set | folding: knees bend past 90 degrees, hips drop and slide back, rear knee drives in toward the front foot. This unweights the board so it rises | forward, back foot a touch up the deck | chest folds slightly over the front knee; front hand low and ahead |
| Top (about 0.97) | turning down | most compressed | starting to load the front foot | head level, eyes on the section ahead |
| Dropping (0.0 to 0.5) | heading down the line | extending through the legs, pressing the board: this is where the drive comes from | front foot, hips move up and over it | tall, shoulders lead the board round a few degrees |
| Bottom (about 0.45) | rail change | most extended, starting to fold into the next rail | | back arm counters |

Sources agree that the drive is the extension on the way down and the unweighting compression on the way up, and that
reversing that timing tires the surfer without adding speed. The movement comes from the lower body; the board is
pressed, not wiggled. Pumping works best in the upper two thirds of the face near the pocket, and poorly out on the
shoulder or on the flats, which is what the rules' `faceByHQ10` and `powerByFoamDistanceMm` keys encode.

## Frontside and backside

- Frontside: chest open to the wall, toe rail up and heel rail down, the compression is knee-forward toward the wall.
- Backside: back to the wall, more hinge at the hips, a lower and more compact stance, head over the lead shoulder to
  see down the line. `pumpPose` adds more hip fold, spine lean and compression for backside.

## Styles

`RidingStyle.pumpBody` scales how big the cycle is (Heavy Rail and Low Pro pump hard, Groundswell and Drift barely
show it) and `pumpT` sets how laid back the body is against the board (long-line styles move a touch behind it).

## Sources

- Barefoot Surf Travel, "Pumping: line, compression/extension and timing" (tutorials.barefootsurftravel.com)
- Rapture Camps, "Compression and extension in surfing" and "Speed generation" (rapturecamps.com)
- Topsea, "Pumping on a frontside wave" (topsea.co.il)
- Hawaiian South Shore, "Surf maneuvers part 2: pumping down the line" (hawaiiansouthshore.com)
