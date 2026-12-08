// The lineup on the simulator: title -> lineup -> turn round -> paddle -> hold -> riding, with synthesised touches.
// Reads the state string the debug build puts on the game view.
import XCTest

final class LineupUITests: XCTestCase {
    private func state(_ game: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((game.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=")
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func waitFor(_ game: XCUIElement, _ key: String, _ value: String, timeout: TimeInterval = 15) {
        let there = NSPredicate { _, _ in self.state(game)[key] == value }
        wait(for: [expectation(for: there, evaluatedWith: nil)], timeout: timeout)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTurnPaddleAndPopUpIntoTheRide() {
        let app = XCUIApplication()
        // Quarter speed: each synthesised touch arrives a second or two late (the scene never idles). The numbers in
        // data/lineup.json are unchanged; only the clock runs slower.
        app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "NO", "-lineupTimeScale", "0.25"]
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, "screen", "title")
        Thread.sleep(forTimeInterval: 0.6)
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        waitFor(game, "screen", "lineup")
        waitFor(game, "lineup", "seated")
        Thread.sleep(forTimeInterval: 1.5)
        attach("seated")
        // The turn-around button sits at the bottom middle.
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: -100)).tap()
        let paddling = NSPredicate { _, _ in ["turning", "paddling", "ready"].contains(self.state(game)["lineup"] ?? "") }
        wait(for: [expectation(for: paddling, evaluatedWith: nil)], timeout: 5)
        // Tap to paddle until the wave can be caught, then hold.
        let middle = game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let deadline = Date().addingTimeInterval(60)
        // Synthesised taps one at a time arrive slower than a thumb (about one a second, slower than the strokes fade),
        // so they go in bursts of four, which is closer to how fast a player taps.
        var st: [String: String] = [:], shotPaddling = false
        while st["lineup"] != "ready" && Date() < deadline {
            game.tap(withNumberOfTaps: 4, numberOfTouches: 1)
            st = state(game)
            if st["lineup"] == "paddling" && (Double(st["lclock"] ?? "0") ?? 0) > 4.8 && !shotPaddling { shotPaddling = true; attach("paddling") }
        }
        // Hold at once (each read of the state costs the harness a moment), then check.
        XCTAssertEqual(st["lineup"], "ready", "a few taps get onto the wave")
        middle.press(forDuration: 4)
        waitFor(game, "screen", "riding", timeout: 10)
        attach("riding from the lineup")
    }

    func testAMissIsAPaddleOutFromAboveThenTheSeatedView() {
        let app = XCUIApplication()
        app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "NO"]
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, "screen", "title")
        Thread.sleep(forTimeInterval: 0.6)
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        waitFor(game, "lineup", "seated")
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 1)).withOffset(CGVector(dx: 0, dy: -100)).tap()
        // No paddling: the wave goes through.
        waitFor(game, "lineup", "paddleOut", timeout: 20)
        Thread.sleep(forTimeInterval: 1)
        attach("paddle-out from above")
        waitFor(game, "lineup", "seated", timeout: 6)
    }
}
