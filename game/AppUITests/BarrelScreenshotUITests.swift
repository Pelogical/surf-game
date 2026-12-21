// The barrel view in each of its states, for the owner to look at without the phone (sprint A). A Debug-build bot steers
// with ordinary inputs and the game freezes on the named state (SurfCore BarrelBots, GameScene barrelShot). Writes
// art/sprites/review/barrel/*.png only when the runner has WRITE_SCREENSHOTS=1 (xcodebuild: TEST_RUNNER_WRITE_SCREENSHOTS=1).
// Run it on a 390 x 844 simulator (iPhone 16e). Simulator screenshots: not a phone, no haptics.
import XCTest

final class BarrelScreenshotUITests: XCTestCase {
    private static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../art/sprites/review/barrel").standardized

    private func value(_ game: XCUIElement, _ key: String) -> String {
        ((game.value as? String) ?? "").split(separator: ";").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) } ?? ""
    }

    func testBarrelStates() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_SCREENSHOTS"] == "1", "set WRITE_SCREENSHOTS=1 to write them")
        try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        // (file, bot, state, stance): regular on a left is backside (the rail grab), goofy frontside.
        let shots = [("tell", "hold", "tell", "regular"), ("entry", "hold", "entry", "regular"), ("shallow-hold", "hold", "shallow", "regular"),
                     ("deep-hold", "hold", "deep", "regular"), ("deep-hold-frontside", "hold", "deep", "goofy"),
                     ("band-edge-high", "edgeHigh", "edgeHigh", "regular"), ("band-edge-low", "edgeLow", "edgeLow", "regular"),
                     ("exit", "hold", "exit", "regular"), ("fall-high", "high", "fallHigh", "regular"), ("fall-low", "low", "fallLow", "regular"),
                     ("fall-foam", "foam", "fallFoam", "regular")]
        var missed: [String] = []
        // BARREL_SHOTS=fall-foam,exit (TEST_RUNNER_BARREL_SHOTS) reshoots only those.
        let only = ProcessInfo.processInfo.environment["BARREL_SHOTS"].map { Set($0.split(separator: ",").map(String.init)) }
        for (file, bot, state, stance) in shots where only?.contains(file) ?? true {
            let app = XCUIApplication()
            app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES", "-spot", "tube_lab", "-stance", stance, "-wave", "left", "-barrelBot", bot, "-barrelShot", state]
            // The assisted barrel (game-1.4.0) has no low fall: a rider on the low line runs out of the barrel instead of
            // being hit by the lip. That fall only exists under the build 5 rules, still in the game behind the A/B switch.
            if state == "fallLow" { app.launchArguments += ["-assistedBarrel", "NO"] }
            // Under free movement (Jack 2026-12-12) the tell overlay is off: the wave's own shape is the cue
            // (GameScene.updateBarrel). The overlay still exists behind the switch, so shoot it with free movement off.
            if state == "tell" { app.launchArguments += ["-freeMovement", "NO"] }
            app.launch()
            let game = app.otherElements["game"]
            XCTAssertTrue(game.waitForExistence(timeout: 20))
            wait(for: [expectation(for: NSPredicate { _, _ in self.value(game, "screen") == "title" }, evaluatedWith: nil)], timeout: 15)
            Thread.sleep(forTimeInterval: 0.6)
            game.tap()
            let frozen = expectation(for: NSPredicate { _, _ in self.value(game, "frozen") == "1" }, evaluatedWith: nil)
            if XCTWaiter().wait(for: [frozen], timeout: 90) != .completed { missed.append(file); app.terminate(); continue }
            Thread.sleep(forTimeInterval: 0.3)
            let shot = XCUIScreen.main.screenshot()
            try shot.pngRepresentation.write(to: Self.out.appendingPathComponent("\(file).png"))
            let a = XCTAttachment(screenshot: shot); a.name = file; a.lifetime = .keepAlways; add(a)
            print("BARREL SHOT \(file): \(game.value as? String ?? "")")
            app.terminate()
        }
        XCTAssertEqual(missed, [], "states never reached")
    }
}
