# /game — native iPhone game

Owner decision 2026-12-04: the shipped game is a native iOS app (Swift + SpriteKit), not a web wrapper and not Godot.
`briefs/godot-handoff.md` is kept for reference only.

| Path | What | Status |
| --- | --- | --- |
| `SurfCore/` | Swift package: the free-carve rules, integer-only, no graphics. Port of `prototype/sim/free.js`. | Written; verified only by the `swift-core` GitHub workflow and `swift test` |
| `project.yml`, `App/` | The iPhone app: title, ride and results screens, one-thumb input, 60 Hz driver, one Newport wave | First slice. Rider and wave in pixel art |
| `AppTests/`, `AppUITests/` | Input, driver and screen-flow tests, the recorded-touch parity check; simulator drag and screen tests | |
| `App/StudioIntro.swift` | The Created Good Technologies intro film, played once at launch over the title; a tap skips it | Final film approved by the owner 2026-12-05 |
| `SurfMeta/`, `App/PlayerProgress.swift` | Levels, stat tokens, coins, board inventory and quiver, on-device save | First slice, 2026-12-07 |
| (not yet built) | Spot select (beyond the practice spot), quiver screen, packs, store, customisation, sound, Game Center | Not started |

Contract: `tests/fixtures/free/*.json` (recorded by `node tools/make-free-fixtures.mjs`). The Swift core must reproduce
every per-tick checksum. When `data/free.json` or `prototype/sim/free.js` changes results, regenerate the fixtures and
change the Swift to match in the same commit.

    swift test --package-path game/SurfCore

## Feel tests

`tests/traces/` holds touch traces from the owner's phone, `tests/feel-targets.test.mjs` his feedback as targets
(`npm test`), and `npm run riders` prints what three scripted riders get over a few hundred waves. All of it is
mechanical measurement, not a judgement of feel.

## Presentation

Haptics, the camera push, the two wipeouts and the lip spray are tuned in `data/presentation.json`, which the rules never read. The simulator has
no haptics: they can only be judged on a phone.

## Progression (2026-12-07)

`SurfMeta/` is a Foundation-only Swift package (tested on Linux by the `surf-meta` workflow) for the player's level,
XP, stat tokens, coins, board inventory and quiver, saved as JSON in Application Support. Numbers are in
`data/progression.json` (provisional; `npm run validate-data` checks it). `App/PlayerProgress.swift` connects it to
the game: a ride starts with the surfer stats from the player's ranks (rank 0 rides at 5, today's tuning), the
results screen pays XP and coins once, and the title shows the level, a BOARD button (the class ridden next) and a
SURFER page for spending tokens. Launch argument `-freshProfile YES` plays without loading or saving; the UI tests set
it. Board classes do not ride differently yet (`boardClassesRide` in the data is `unimplemented`).

    swift test --package-path game/SurfMeta

## Shipping

TestFlight steps, the icon, privacy manifest and export-compliance settings: `SHIPPING.md`.

## Running the app

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The project file is generated, not committed.

    xcodegen generate --spec game/project.yml
    xcodebuild -project game/SurfExe.xcodeproj -scheme SURF.EXE \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

The app bundles its rules data straight from `/data`. Input tuning is `data/free.json` `input`;
`App/ThumbInput.swift` ports the touch half of `FreeInput` in `prototype/app/input.js`, so change the logic in both.

## Debug overlay (Debug builds)

Tap `DBG` (top right) to show heading (with a three-second graph), speed, height, pump strokes and chain, thumb
travel, recognised flicks and trick events, and the frame time: the average and worst frame interval over the last 120
frames, and how much of each frame the scene's own update took. `WW:` beside `DBG` switches the white-water variant. While it is on, every tick is also written to `Documents/trace-<time>.csv`.
To copy the traces off a connected phone:

    xcrun devicectl device copy from --device <device> --domain-type appDataContainer \
      --domain-identifier com.pelogical.surfexe --source Documents --destination <folder>

## Rider

The rider is the sprite tool's art (`art/sprites`, made by `tools/art/sprites`). The app bundles `manifest.json` and one
sheet, `rider_mop_shorts-long.png`, read as palette indices and recoloured by `rider.ramps` in `data/presentation.json`
(Xcode's PNG recompression is off for this). `App/RiderAnimator.swift` picks the drawing from the ride: a trick's
whip, pause and drive follow the rules' swing, regather and boost counters; everything else is timed by
`rider.timingMs`, each frame showing for half its phase so the in-betweens play. Plain riding shows trim or a steering
drawing by heading bands with hysteresis; the bottom turn is a state (lean, crouch, drive); the tube exit drives off; a
completed ride plays the finish and the results wait `finish.durationMs`. A second layer shows every change smoothly: a
change the manifest does not make smooth goes through the shortest chain of drawings that is (in-betweens, a move's
bridge from trim), and no drawing shows for fewer than 3 ticks. `RiderTests.testNoHardCutsInRecordedRides` holds this
on all the recorded rides. To look at the result without a phone, write the rides' timelines and open the sprite
viewer's ride reel:

    TEST_RUNNER_WRITE_TIMELINES=1 xcodebuild ... -only-testing:SurfExeTests/RiderTests/testRecordedRidesTriggerTheMoves test
    # then serve the repo (python3 -m http.server) and open tools/art/sprites/viewer/index.html, mode "ride reel"

Stance (regular or goofy) and wave
direction (left or right) are set on the title screen and kept. A right is the left mirrored, scene and thumb both;
the rules never see the difference. The debug overlay shows the move and frame on screen.

## Wave and water

The riding view is the approved style test 01 look (owner, 2026-12-05; `briefs/owner-direction-2026-12-05-art.md`):
2D pixel art placed and scaled on the wave shape the app computes, so it reads as 3D. `App/WaveRenderer.swift` draws
into two pixel buffers (`App/PixelCanvas.swift`) at 2 points per art pixel: the back one (sky, sea, wave, lip, spray)
behind the rider, the front one (foam warning, trick spray, wipeout foam) in front. Every colour comes from the 32 of
the style test's palette (`waveArt.palette` in `data/presentation.json`); `WaveArtTests` checks every pixel. All the
numbers are in `waveArt` (`App/WaveArt.swift` reads them); apart from the owner's decisions they are provisional.

- **Backdrop**: `art/backdrop/01_backdrop.png` (from the style test, horizon on row 100) placed on the camera's
  horizon, in two layers (sky and clouds; far sea) that shift by different whole pixels as the camera follows the rider.
- **Face**: the water's surface is rasterised far to near with its position on the wave at every pixel and shaded
  span by span: eight bands from dark under the lip to pale at the foot, a deep shadow under the lip, and a 4 x 4
  ordered-dither blend at the foot into the flats. Thin dashed ribs one tone lighter run up the face, dense near the
  rider and sparse down the line, fading out toward the flats; glints twinkle on the flats.
- **Lip**: thrown toward the shore as an arch, furthest over next to the white water and feathering about 15 m down
  the line, blue near the crest and turning to foam at a ragged line: one connected mass of lobes of uneven size, the
  last fifth of each hooking under, in four tones with a 1-pixel navy outline. It dissolves at the screen edge instead
  of being cut. Spray comes off every foam edge in single white pixels, densest at the foam, climbing 1.8 times as far
  as it spreads, reseeded every 4 ticks. The reference study it follows is `tools/art/wave/lipmock.py`.
- **White water** (not approved yet, so swappable): a periodic tile laid on the water in metres (it moves with the
  wave and scales with distance), behind a crumbling leading edge. The tiles are painted by
  `tools/art/wave/whitewater.py` into `art/wave/tiles`; the variants are `rapids` (default) and `swirl`. In a Debug
  build, open `DBG` and tap `WW:` beside it to switch; the choice is kept. `-whiteWater swirl` as a launch argument
  does the same. A new look is a new tile or a new type behind `WhiteWaterStyle`; nothing else changes.
- **Head-high Newport**: the face is drawn `perWaveHeight` (1.214) times the record's height, so Newport's 1.4 m
  record draws 1.7 m, the surfer's own height; the rules still use their own numbers. Bigger waves (`tube_lab`) draw
  at their own height by the same factor.
- Everything that moves runs on the simulation's tick (plus wipeout time), so a replay draws the same pictures.

The riding camera (`ridingCamera` in `data/presentation.json`, provisional) sits close behind the rider, with its focal
length set so the world at the rider is drawn at the sprite's own scale (2 points per art pixel, 89.4 points per metre)
on any phone, at a height that puts the crest about level with the standing surfer's head when they are at the foot.
The rider sprite is always scale 2, never rotated, on the canvases' pixel grid; `CameraTests` checks this on every
frame of the recorded rides. The white water is off screen behind, so as it closes in (`foamWarning`) flecks of foam
creep up from the bottom edge. Screenshots and review frames, on a 390 x 844 simulator:

    TEST_RUNNER_WRITE_SCREENSHOTS=1 xcodebuild ... -only-testing:SurfExeUITests/CameraScreenshotUITests test
    # writes art/wave/review/camera/*.png
    TEST_RUNNER_WRITE_REVIEW=1 xcodebuild ... -only-testing:SurfExeTests/WaveArtTests/testWriteReviewFrames test
    # writes art/wave/review/*.png (scenes, both white-water variants, 4x enlargements)

## Lineup

Outside practice, the title opens the lineup (decisions brief 4a). `App/Lineup.swift` is the state machine:
- **Seated:** waves keep coming, with no clock and no limit.
- **Turn:** the TURN AROUND button turns you round.
- **Paddling:** each touch is a stroke, and paddling power fades between strokes. Holding once the wave is close and
  you have paddled enough pops you up. Bigger waves need more strokes.
- **Miss:** a 3 s paddle-out seen from above, then back to the seated view.

All the numbers are in `data/lineup.json` (provisional). The waves are Newport WaveRecords from `data/waves` in a
fixed rotation, and the one caught is the one ridden. `App/LineupRenderer.swift` draws the three views in the riding
view's pixel style. The top-down paddle-out is a second camera: its own drawing of the sea from above, with the sprite
tool's top-down drawings. The rider's lineup drawings (`lineup_sit`, `lineup_turn`, `lineup_paddle`,
`lineup_paddle_out`) are provisional. Practice, set on the title screen, skips the lineup. The simulator UI test runs
the lineup clock at quarter speed (debug launch argument `-lineupTimeScale`), because synthesised touches arrive late.

## The barrel (sprint A, 2026-12-05)

Owner decisions: `briefs/owner-direction-2026-12-05-barrel.md`. All numbers are provisional and not yet tried on a phone.

- **Rules**: `data/free.json` `tube` (sweet spot, narrowing band, grace, upper and lower limits, drift, reduced steering,
  pull-in, pocket pace, pot), ported line for line in `SurfCore`; `tests/barrel.test.mjs` and the `barrel_*` fixtures.
  Per-break hollow weight, barrel size and `hollowMinHeightMm` in `data/breaks.json`.
- **Barrel view**: `App/BarrelRenderer.swift` (`BarrelRenderer`), a ray cast through the tube into a `PixelCanvas` at 2
  points per art pixel, the rider's barrel-camera drawing put on it pixel for pixel. Numbers in
  `data/presentation.json` `barrel`. `GameScene` switches to it on `tube_entered` and back after the exit or the fall.
- **The moment**: `BarrelMoment` (swing in, pot counting, exit spray, pause, the big hit, the pot banking, swing back;
  or the pot lost, the barrel's fall drawing, then the white-water wipeout) and `BarrelTell` (the tell over the riding
  view). Slow motion is `SlowMotion` in `App/GameSession.swift`: fewer rules ticks per real second, never different
  ones (`BarrelTests.testReplaysAreTheSameWithSlowMotionOnAndOff`).
- **Haptics**: `BarrelHaptics` in `App/Feedback.swift`, Core Haptics with the impact taps as fallback
  (`data/presentation.json` `barrelHaptics`). The simulator has no haptics: they can only be judged on a phone.
- **Drawings**: `tubecam_*` in `tools/art/sprites/poses.mjs`; moves `tube_cam`, `tube_cam_high`, `tube_cam_low`,
  `tube_cam_exit`, `wipeout_tube_high`, `wipeout_tube_low`, `wipeout_tube_foam`. Review sheets
  `art/sprites/review/barrel_keys.png`, `barrel_inbetweens.png`.
- **Trying it**: title screen, PRACTICE ON, then SPOT: TUBE LAB (the tuning scene), NEWPORT BIG (a 1.7 m Newport wave
  that throws) or NEWPORT.
- **Screenshots**: `AppUITests/BarrelScreenshotUITests.swift` writes `art/sprites/review/barrel/*.png` with a
  Debug-only bot (ordinary steer inputs) and freeze (`-barrelBot`, `-barrelShot` launch arguments):

      xcodebuild -project game/SurfExe.xcodeproj -scheme SURF.EXE -destination 'platform=iOS Simulator,name=iPhone 16e' \
        -only-testing:SurfExeUITests/BarrelScreenshotUITests TEST_RUNNER_WRITE_SCREENSHOTS=1 test

## Arcade runs (owner 2026-12-20)

"A classic indie arcade surfing app experience" (Ski Safari / Jetpack Joyride feel), on the side-on landscape ride.
TAP TO SURF on the title starts a run. A run is 60 s of riding, counted in rules ticks, so paused time and the gaps
between waves do not count. Each landed move pops arcade points: the rules' points / 10, times a combo multiplier
from x1 to x5. The combo drops after 3.5 s without a move, or on a wipeout, which also costs 3 s. Each run carries
three goals that pay a star each, and stars unlock boards. When the time is up, a results card shows the score, the
best, the stars, the goals and any board opened, with AGAIN (one tap starts the next run) and MENU.

- Rules: `SurfFrontEnd/Sources/SurfFrontEnd/Arcade.swift` (`ArcadeRun`), numbers in `data/arcade.json` (provisional).
- App: `App/Arcade/ArcadeSession.swift` (`ArcadeRide` feeds the run from SurfCore's `trick_scored`, `tube_exited`
  and `wave_finished` events once per rules tick; `ArcadeProfile` saves best, stars, goals done and boards in the
  front end's store), `App/Arcade/ArcadeHUD.swift` (score, clock, multiplier badge and combo meter, goals, pop-ups,
  flash; `ArcadePunch` shake and zoom pulse on the ride's drawing). `GameScene` feeds and draws it, and the results
  card is `WaterHUD.showArcadeResult` (`FrontEnd/Pages.swift`). The arcade score is a layer on top: the rules' score,
  the judge, the controls and the camera are unchanged, and the punch only moves the drawing.
- Launch arguments: `-arcade NO` keeps the plain free-surf loop with its score card. `-view behind` has no runs. In
  Debug builds only, `-arcadeSeconds N` shortens a run and `-arcadeBot YES` rides with ordinary thumb inputs (UI tests).
- Tests: `AppTests/ArcadeAppTests.swift`, `AppUITests/ArcadeUITests.swift` (stills to `art/arcade/review` with
  `TEST_RUNNER_WRITE_SCREENSHOTS=1`).

## Studio intro

At launch `App/StudioIntro.swift` plays `art/intro/created-good-ident.mp4` (5.3 s, portrait, with sound) over the title
screen, with the scene paused underneath; a tap skips it, and it plays once per launch. Its sound uses the ambient
audio category, so it follows the silent switch. The launch argument `-skipIntro YES` turns it off; the UI tests set
it. The film's source and how to remake it are in `tools/art/intro/`.

