
### version
```
$ mobilebuildmcp --version
2.7.1

[exit 0, 31 s]
```

### doctor
```
$ mobilebuildmcp doctor
Usage: mobilebuildmcp <command> [options]

Commands:
  mcp                   Start the MCP server (for use with MCP clients)
  init                  Install MobileBuildMCP agent skill
  setup                 Interactively configure MobileBuildMCP project defaults
  upgrade               Check for updates and upgrade MobileBuildMCP
  tools                 List available tools
  purge                 Report and clean MobileBuildMCP workspace storage
  coverage              Code Coverage
  debugging             LLDB Debugging
  device                Device Development
  macos                 macOS Development
  project-discovery     Project Discovery
  project-scaffolding   Project Scaffolding
  simulator             iOS Simulator Development
  simulator-management  Simulator Management
  swift-package         Swift Package Development
  ui-automation         UI Automation
  utilities             Build Utilities
  xcode-ide             Xcode IDE Integration
  daemon <action>       Manage the mobilebuildmcp daemon

Options:
      --log-level               Set log verbosity level  [string] [choices: "none", "error", "warn", "info", "debug"] [default: "none"]
      --style                   Output style (normal is detailed; minimal is compact MCP-like output)  [string] [choices: "normal", "minimal"] [default: "normal"]
      --file-path-render-style  Render file artifacts as a compact tree or labeled list in text output  [string] [choices: "tree", "list"]
  -h, --help                    Show help  [boolean]
  -v, --version                 Show version number  [boolean]

Run 'mobilebuildmcp mcp' to start the MCP server.
Run 'mobilebuildmcp tools' to see all available tools.
Run 'mobilebuildmcp <workflow> <tool> --help' for tool-specific help.

Unknown argument: doctor

[exit 1, 4 s]
```

### tools
```
$ mobilebuildmcp tools
Available tools (72 canonical, 100 total):


coverage:
  get-coverage-report - Show per-target code coverage from an xcresult bundle.
  get-file-coverage - Show function-level coverage and uncovered line ranges fo...

debugging:
  add-breakpoint [stateful] - Add breakpoint.
  attach [stateful] - Attach LLDB to sim app.
  continue [stateful] - Continue debug session.
  detach [stateful] - Detach debugger.
  lldb-command [stateful] - Run LLDB command.
  remove-breakpoint [stateful] - Remove breakpoint.
  stack [stateful] - Get backtrace.
  variables [stateful] - Get frame variables.

device:
  build - Build for device.
  build-and-run - Build, install, and launch on physical device. Preferred ...
  clean - Clean build products.
  discover-projects - Scans a directory (defaults to workspace root) to find Xc...
  get-app-bundle-id - Extract bundle id from .app.
  get-app-path - Get device built app path.
  get-coverage-report - Show per-target code coverage from an xcresult bundle.
  get-file-coverage - Show function-level coverage and uncovered line ranges fo...
  install - Install app on device.
  launch - Launch app on device.
  list - List connected devices.
  list-schemes - List Xcode schemes.
  show-build-settings - Show build settings.
  stop - Stop device app.
  test - Test on device.

macos:
  build - Build macOS app.
  build-and-run - Build and run macOS app.
  clean - Clean build products.
  discover-projects - Scans a directory (defaults to workspace root) to find Xc...
  get-app-path - Get macOS built app path.
  get-coverage-report - Show per-target code coverage from an xcresult bundle.
  get-file-coverage - Show function-level coverage and uncovered line ranges fo...
  get-macos-bundle-id - Extract bundle id from macOS .app.
  launch - Launch macOS app.
  list-schemes - List Xcode schemes.
  show-build-settings - Show build settings.
  stop - Stop macOS app.
  test - Test macOS target.

project-discovery:
  discover-projects - Scans a directory (defaults to workspace root) to find Xc...
  get-app-bundle-id - Extract bundle id from .app.
  get-macos-bundle-id - Extract bundle id from macOS .app.
  list-schemes - List Xcode schemes.
  show-build-settings - Show build settings.

project-scaffolding:
  scaffold-ios - Scaffold iOS project.
  scaffold-macos - Scaffold macOS project.

simulator:
  boot - Boot iOS simulator for manual/non-build flows. Not requir...
  build - Build for iOS sim (compile-only, no launch).
  build-and-run - Build, install, and launch on iOS Simulator, booting it w...
  clean - Clean build products.
  discover-projects - Scans a directory (defaults to workspace root) to find Xc...
  get-app-bundle-id - Extract bundle id from .app.
  get-app-path - Get sim built app path.
  get-coverage-report - Show per-target code coverage from an xcresult bundle.
  get-file-coverage - Show function-level coverage and uncovered line ranges fo...
  install - Install app on sim.
  launch-app - Launch app on simulator. Runtime logs are captured automa...
  list - List iOS simulators.
  list-schemes - List Xcode schemes.
  open - Open the simulator frontend for visibility and manual wor...
  record-video [stateful] - Record sim video.
  screenshot - Capture screenshot.
  show-build-settings - Show build settings.
  snapshot-ui [stateful] - Capture a semantic rs/1 runtime UI snapshot with elementR...
  stop - Stop sim app.
  test - Test on iOS sim.

simulator-management:
  boot - Boot iOS simulator for manual/non-build flows. Not requir...
  erase - Erase simulator.
  list - List iOS simulators.
  open - Open the simulator frontend for visibility and manual wor...
  reset-location - Reset sim location.
  set-appearance - Set sim appearance.
  set-location - Set sim location.
  statusbar - Set sim status bar network.
  toggle-connect-hardware-keyboard - Toggle whether the iOS Simulator simulates a hardware key...
  toggle-software-keyboard - Toggle the iOS Simulator software keyboard. Shows or hide...

swift-package:
  build - swift package target build.
  clean - swift package clean.
  get-coverage-report - Show per-target code coverage from an xcresult bundle.
  get-file-coverage - Show function-level coverage and uncovered line ranges fo...
  list [stateful] - List SwiftPM processes.
  run [stateful] - swift package target run.
  stop [stateful] - Stop SwiftPM run.
  test - Run swift package target tests.

ui-automation:
  batch [stateful] - UI automation batch for multiple same-screen elementRef t...
  button [stateful] - Press simulator hardware button.
  drag [stateful] - Drag from a visible runtime elementRef in a direction, th...
  gesture [stateful] - Simulator gesture preset.
  key-press [stateful] - Press one hardware key using an AXe HID key code. Prefer ...
  key-sequence [stateful] - Press hardware keys using AXe HID key codes. Prefer type_...
  long-press [stateful] - Long press a UI element by elementRef from a current rs/1...
  screenshot - Capture screenshot.
  snapshot-ui [stateful] - Capture a semantic rs/1 runtime UI snapshot with elementR...
  swipe [stateful] - Swipe within a scrollable UI element using withinElementR...
  tap [stateful] - Tap one elementRef from the latest snapshot_ui or wait_fo...
  touch [stateful] - Send touch down/up events to a UI element by elementRef f...
  type-text [stateful] - Type text into a UI element by elementRef from a current ...
  wait-for-ui [stateful] - Poll rs/1 runtime UI snapshots until a selector-based UI ...

utilities:
  clean - Clean build products.

xcode-ide:
  call-tool [stateful] - Call a remote Xcode IDE MCP tool.
  list-tools [stateful] - Lists Xcode-IDE-only MCP capabilities (Use for: SwiftUI p...

[exit 0, 2 s]
```

### build-and-run
```
$ mobilebuildmcp simulator build-and-run --project-path game/SurfExe.xcodeproj --scheme SURF.EXE --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --configuration Debug --json {"extraArgs":["CODE_SIGNING_ALLOWED=NO","COMPILER_INDEX_STORE_ENABLE=NO"],"launchArgs":["-skipIntro","YES","-frontEndScreen","menu"]}

🚀 Build & Run

   Scheme: SURF.EXE
   Project: game/SurfExe.xcodeproj
   Configuration: Debug
   Platform: iOS Simulator
   Simulator: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF
   Derived Data: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/DerivedData/SurfExe-ad798b572b6e

ℹ️ Resolving app path
✅ Resolving app path
ℹ️ Booting simulator
✅ Booting simulator
ℹ️ Installing app
✅ Installing app
ℹ️ Launching app

Warnings (2):

  ⚠ no calls to throwing functions occur within 'try' expression
    game/App/FrontEnd/MetaAdapter.swift:395:13

  ⚠ immutable value 'barrel' was never used; consider replacing with '_' or removing it
    game/App/GameScene.swift:961:39

✅ Build succeeded. (⏱️ 293.5s)
✅ Build & Run complete
  ├ Bundle ID: com.pelogical.surfexe
  ├ Process ID: 17239
  └ Files:
     ├ App Path: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/DerivedData/SurfExe-ad798b572b6e/Build/Products/Debug-iphonesimulator/SURF.EXE.app
     ├ Build Logs: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/logs/build_run_sim_2026-12-11T00-21-50-540Z_pid3621_c7dabf44.log
     ├ Runtime Logs: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/logs/com.pelogical.surfexe_2026-12-11T00-26-21-236Z_helperpid16795_ownerpid3621_489e1e2a.log
     └ OSLog: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/logs/com.pelogical.surfexe_oslog_2026-12-11T00-26-43-447Z_helperpid17266_ownerpid3621_4c910401.log

Next steps:
1. Stop app in simulator: mobilebuildmcp simulator stop --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --bundle-id com.pelogical.surfexe

[exit 0, 300 s]
```

### launch-app
```
$ mobilebuildmcp simulator launch-app --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --bundle-id com.pelogical.surfexe --json {"launchArgs":["-skipIntro","YES","-frontEndScreen","menu"]}

🚀 Launch App

   Simulator: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF
   Bundle ID: com.pelogical.surfexe

✅ App launched successfully
  ├ Process ID: 18644
  └ Files:
     ├ Runtime Logs: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/logs/com.pelogical.surfexe_2026-12-11T00-27-12-692Z_helperpid18641_ownerpid18073_c88b07a1.log
     └ OSLog: ~/Library/Developer/MobileBuildMCP/workspaces/surf-game-ec87f87298ff/logs/com.pelogical.surfexe_oslog_2026-12-11T00-27-15-608Z_helperpid18738_ownerpid18073_c75b994f.log

Next steps:
1. Open Simulator app to see it: mobilebuildmcp simulator open
2. Stop app in simulator: mobilebuildmcp simulator stop --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --bundle-id com.pelogical.surfexe

[exit 0, 7 s]
```

### screenshot
```
$ mobilebuildmcp ui-automation screenshot --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --return-format path --output json
{
  "schema": "mobilebuildmcp.output.capture-result",
  "schemaVersion": "2",
  "didError": false,
  "error": null,
  "data": {
    "summary": {
      "status": "SUCCEEDED"
    },
    "artifacts": {
      "simulatorId": "BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF",
      "screenshotPath": "/var/folders/9d/l02zfgrs7c16twd3wbpdmhkc0000gn/T/screenshot_optimized_1417505f-6563-44dc-baf9-5087274e2c45.jpg"
    },
    "capture": {
      "format": "image/jpeg",
      "width": 369,
      "height": 800
    }
  }
}

[exit 0, 36 s]
```

### snapshot-ui
```
$ mobilebuildmcp ui-automation snapshot-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --output json
{
  "schema": "mobilebuildmcp.output.capture-result",
  "schemaVersion": "2",
  "didError": false,
  "error": null,
  "data": {
    "summary": {
      "status": "SUCCEEDED"
    },
    "artifacts": {
      "simulatorId": "BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
    },
    "capture": {
      "type": "runtime-snapshot",
      "rs": "1",
      "screenHash": "11srf05",
      "seq": 1,
      "count": 220,
      "targets": [],
      "scroll": [],
      "udid": "BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
    }
  },
  "nextSteps": [
    "Refresh after layout changes: mobilebuildmcp ui-automation snapshot-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF",
    "Wait for UI to settle: mobilebuildmcp ui-automation wait-for-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --predicate settled",
    "Take screenshot for verification: mobilebuildmcp ui-automation screenshot --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
  ]
}

[exit 0, 16 s]
```

### snapshot-ui-ride
```
$ mobilebuildmcp ui-automation snapshot-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --output json
{
  "schema": "mobilebuildmcp.output.capture-result",
  "schemaVersion": "2",
  "didError": false,
  "error": null,
  "data": {
    "summary": {
      "status": "SUCCEEDED"
    },
    "artifacts": {
      "simulatorId": "BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
    },
    "capture": {
      "type": "runtime-snapshot",
      "rs": "1",
      "screenHash": "10ck5hr",
      "seq": 2,
      "count": 77,
      "targets": [],
      "scroll": [],
      "udid": "BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
    }
  },
  "nextSteps": [
    "Refresh after layout changes: mobilebuildmcp ui-automation snapshot-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF",
    "Wait for UI to settle: mobilebuildmcp ui-automation wait-for-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --predicate settled",
    "Take screenshot for verification: mobilebuildmcp ui-automation screenshot --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF"
  ]
}

[exit 0, 8 s]
```

### swipe-right
```
$ mobilebuildmcp ui-automation swipe --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --direction right --distance 150 --duration 0.15
Missing required argument: within-element-ref

[exit 1, 4 s]
```

### gesture
```
$ mobilebuildmcp ui-automation gesture --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --preset scroll-left --duration 0.5

👆 Gesture

   Simulator: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF

Warnings (1):

  ⚠ UI action succeeded, but the refreshed runtime snapshot did not settle before timeout. Run snapshot_ui again before reusing elementRefs from the previous snapshot.

✅ Gesture 'scroll-left' executed successfully.

Next steps:
1. Refresh after UI action: mobilebuildmcp ui-automation snapshot-ui --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF

[exit 0, 23 s]
```

### video-start
```
$ mobilebuildmcp simulator record-video --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --start --fps 30 --output-file /Users/runner/work/surf-game/surf-game/probe-out/session.mp4

🎬 Record Video

   Simulator: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF

✅ Video recording started
  ├ FPS: 30
  └ Session ID: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF:1796948982980

Next steps:
1. Stop and save the recording: mobilebuildmcp simulator record-video --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --stop --output-file /path/to/output.mp4

[exit 0, 13 s]
```

### video-stop
```
$ mobilebuildmcp simulator record-video --simulator-id BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF --stop --output-file /Users/runner/work/surf-game/surf-game/probe-out/session.mp4

🎬 Record Video

   Simulator: BE90A0DD-4E58-45F4-8BB6-C93A3D1E28AF

✅ Video recording stopped
  └ Files:
     └ Output File: probe-out/session.mp4

Next steps:
1. Stop and save the recording: mobilebuildmcp simulator record-video

[exit 0, 8 s]
```
