// The lineup on the simulator: title -> lineup -> turn round -> paddle -> hold -> riding, with synthesised touches.
// Reads the state string the debug build puts on the game view. Owner 2026-12-09: the interactive lineup is out of
// the normal loop (every wave starts with the takeoff cutscene); `-interactiveLineup YES` keeps it reachable here.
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

    /// The catch lineup (the riding view's lineup, CatchLineup): wait for the cue, tap to commit, stroke, hold to pop.
    func testCommitPaddleAndPopUpIntoTheRide() {
        let app = XCUIApplication()
        // Quarter speed: each synthesised touch arrives a second or two late (the scene never idles). The numbers in
        // data/wave_catching.json are unchanged; only the clock runs slower.
        app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "NO", "-lineupTimeScale", "0.25", "-interactiveLineup", "YES"]
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, "screen", "title")
        Thread.sleep(forTimeInterval: 0.6)
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        waitFor(game, "screen", "lineup")
        attach("watching")
        // The next wave in the window: commit.
        waitFor(game, "lineup", "ready", timeout: 90)
        attach("ready")
        game.tap()
        // Stroke in bursts (synthesised taps arrive slower than a thumb) until the wave has the board, then hold.
        let deadline = Date().addingTimeInterval(60)
        var st: [String: String] = [:], shot = false
        while st["lineup"] != "caught" && Date() < deadline {
            game.tap(withNumberOfTaps: 4, numberOfTouches: 1)
            st = state(game)
            if st["lineup"] == "attempt" && !shot { shot = true; attach("paddling") }
            if st["lineup"] == "watching" || st["lineup"] == "ready" || st["lineup"] == "passing" { break }
        }
        XCTAssertEqual(st["lineup"], "caught", "strokes after the commit get onto the wave (last: \(st["catch"] ?? ""))")
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 4)
        waitFor(game, "screen", "riding", timeout: 15)
        attach("riding from the lineup")
    }

    /// Committing and not paddling: the wave goes through, the game says so, and the surfer is back waiting.
    func testCommitWithoutPaddlingMissesAndWaitsForTheNextWave() {
        let app = XCUIApplication()
        app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "NO", "-interactiveLineup", "YES"]
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, "screen", "title")
        Thread.sleep(forTimeInterval: 0.6)
        game.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap()
        waitFor(game, "screen", "lineup")
        waitFor(game, "lineup", "ready", timeout: 40)
        game.tap()
        let missed = NSPredicate { _, _ in ["missed", "early"].contains(self.state(game)["catch"] ?? "") }
        wait(for: [expectation(for: missed, evaluatedWith: nil)], timeout: 20)
        attach("missed")
        let back = NSPredicate { _, _ in ["watching", "ready"].contains(self.state(game)["lineup"] ?? "") }
        wait(for: [expectation(for: back, evaluatedWith: nil)], timeout: 20)
        XCTAssertEqual(state(game)["screen"], "lineup")
    }
}
