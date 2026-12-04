# /game — native iPhone game

Owner decision 2026-12-04: the shipped game is a native iOS app (Swift + SpriteKit), not a web wrapper and not Godot.
`briefs/godot-handoff.md` is kept for reference only.

| Path | What | Status |
| --- | --- | --- |
| `SurfCore/` | Swift package: the free-carve rules, integer-only, no graphics. Port of `prototype/sim/free.js`. | Written; verified only by the `swift-core` GitHub workflow and `swift test` |
| `project.yml`, `App/` | The iPhone app: SpriteKit view, one-thumb input, 60 Hz driver, Newport wave | First cut. Placeholder drawing; simulator only so far |
| `AppTests/`, `AppUITests/` | Input and driver tests (synthetic pointers); simulator drag and restart tests | |
| (not yet built) | Title screen, menus, art, sound, haptics, Game Center | Not started |

Contract: `tests/fixtures/free/*.json` (recorded by `node tools/make-free-fixtures.mjs`). The Swift core must reproduce
every per-tick checksum. When `data/free.json` or `prototype/sim/free.js` changes results, regenerate the fixtures and
change the Swift to match in the same commit.

    swift test --package-path game/SurfCore

## Running the app

Needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen). The project file is generated, not committed.

    xcodegen generate --spec game/project.yml
    xcodebuild -project game/SurfExe.xcodeproj -scheme SURF.EXE \
      -destination 'platform=iOS Simulator,name=iPhone 17 Pro' test

The app bundles its rules data straight from `/data`. The input numbers in `App/ThumbInput.swift` copy
`FreeInput` in `prototype/app/input.js`; change both together.
