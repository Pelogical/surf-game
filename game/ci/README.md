# Native CI (`.github/workflows/ios-native.yml`)

Builds and tests the iPhone app on a GitHub-hosted Mac, so native work continues without the owner's Mac.

## What a run does
1. Picks the newest Xcode 26 on the `macos-15` image (override with the `IOS_RUNNER` repository variable), installs XcodeGen, generates `game/SurfExe.xcodeproj`.
2. Boots an iPhone simulator (`pick-simulator.sh`: iPhone 16e first, the 390 x 844 screen the screenshot tests expect).
3. `build-for-testing` with `CODE_SIGNING_ALLOWED=NO`: no certificates, no provisioning, nothing for distribution.
4. Unit tests (`SurfExeTests`), with `WRITE_REVIEW` and `WRITE_TIMELINES` on so review frames and ride timelines are written.
5. Simulator UI tests (`SurfExeUITests`) while `simctl` records the screen, with `WRITE_SCREENSHOTS` on.
6. Uploads two artifacts (14 days): `ios-logs-N` (xcodegen, build and test logs, zipped `.xcresult` bundles) and
   `ios-screens-N` (exported test attachments, every image the tests wrote into `art/`, and `ui-tests-recording.mp4`).
7. Writes a summary on the run page: compile / unit / UI outcomes, counts, failing tests.

## When it runs
- Pull requests touching `game/`, `data/` or `art/` (compile + unit tests; add the `ui-tests` label for the simulator UI tests); pushes to `production`, `integration/**` and `ci/**`.
- By hand: Actions -> ios-native -> Run workflow (choose whether to run UI tests). Manual runs need the workflow on the
  default branch; until then push a `ci/...` branch to test any commit.

## Cost controls
- The repository is public, so standard GitHub-hosted runners (including macOS) cost nothing. If it goes private, macOS
  minutes bill at the macOS rate: switch the trigger to `workflow_dispatch` plus a `run-ios` label before doing so.
- One run per branch; a new push cancels the old run. 60-minute timeout. Path filters skip docs-only changes.
- The Linux `swift-core` and `surf-meta` workflows stay the fast first check for the Swift packages.

## Not done here
- No signing, archive, TestFlight or App Store Connect upload. That needs the owner's explicit approval and his
  signing assets as repository secrets; it would be a separate, manually triggered workflow.
- The simulator has no haptics and no real touch feel. Results are mechanical; feel is judged on the phone.

## Run the same thing on a Mac
    xcodegen generate --spec game/project.yml
    UDID=$(game/ci/pick-simulator.sh)
    xcodebuild test -project game/SurfExe.xcodeproj -scheme SURF.EXE -destination "id=$UDID" CODE_SIGNING_ALLOWED=NO

## Reading screenshots without downloading artifacts

Pushes to `integration/**`, `production` and `ci/**`, and PRs from this repo (to `qa/screens/pr-<number>`), also publish the run's screenshots and a 540p copy of the UI-test
recording to the orphan branch `qa/screens/<branch>` (for integration/rc: `qa/screens/integration-rc`), overwritten
by every run. `git fetch origin qa/screens/integration-rc && git switch --detach FETCH_HEAD` to browse them.
