# /game — native iPhone game

Owner decision 2026-12-04: the shipped game is a native iOS app (Swift + SpriteKit), not a web wrapper and not Godot.
`briefs/godot-handoff.md` is kept for reference only.

| Path | What | Status |
| --- | --- | --- |
| `SurfCore/` | Swift package: the free-carve rules, integer-only, no graphics. Port of `prototype/sim/free.js`. | Written; verified only by the `swift-core` GitHub workflow and `swift test` |
| `project.yml`, `App/` | The iPhone app: title, ride and results screens, one-thumb input, 60 Hz driver, one Newport wave | First slice. Rider and wave in pixel art |
| `AppTests/`, `AppUITests/` | Input, driver and screen-flow tests, the recorded-touch parity check; simulator drag and screen tests | |
| (not yet built) | Spot select, quiver, customisation, art, sound, haptics, Game Center | Not started |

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

## Running the app

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The project file is generated, not committed.

    xcodegen generate --spec game/project.yml
    xcodebuild -project game/SurfExe.xcodeproj -scheme SURF.EXE \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

The app bundles its rules data straight from `/data`. Input tuning is `data/free.json` `input`;
`App/ThumbInput.swift` ports the touch half of `FreeInput` in `prototype/app/input.js`, so change the logic in both.

## Debug overlay (Debug builds)

Tap `DBG` (top right) to show heading (with a three-second graph), speed, height, pump strokes and chain, thumb
travel, recognised flicks and trick events. While it is on, every tick is also written to `Documents/trace-<time>.csv`.
To copy the traces off a connected phone:

    xcrun devicectl device copy from --device <device> --domain-type appDataContainer \
      --domain-identifier com.pelogical.surfexe --source Documents --destination <folder>

## Rider

The rider is the sprite tool's art (`art/sprites`, made by `tools/art/sprites`). The app bundles `manifest.json` and one
sheet, `rider_mop_shorts-long.png`, read as palette indices and recoloured by `rider.ramps` in `data/presentation.json`
(Xcode's PNG recompression is off for this). `App/RiderAnimator.swift` picks the drawing from the ride: a trick's
whip, pause and drive follow the rules' swing, regather and boost counters; everything else is timed by
`rider.timingMs`, each frame showing for half its phase so the in-betweens play. Stance (regular or goofy) and wave
direction (left or right) are set on the title screen and kept. A right is the left mirrored, scene and thumb both;
the rules never see the difference. The debug overlay shows the move and frame on screen.

## Wave and water

`App/WaveRenderer.swift` draws the sky, sea, wave face, lip, white water, wake and air shadow into a pixel buffer
(`App/PixelCanvas.swift`) at 2 points per pixel, the sprite viewer's scale, with the sprite tool's scene palette
(`tools/art/sprites/rig.mjs`, `SCN`). Spray and the wipeout foam go in a second buffer in front of the rider. The camera
is unchanged.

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
