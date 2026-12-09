// Launches the app in the simulator and drags with a synthesised touch, to check the whole path:
// UIKit touch -> ThumbInput -> FreeSim. Reads the state string the debug build puts on the game view.
import XCTest

final class DragUITests: XCTestCase {
    private func state(_ game: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((game.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=")
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func waitFor(_ game: XCUIElement, screen: String, timeout: TimeInterval = 15) {
        let there = NSPredicate { _, _ in self.state(game)["screen"] == screen }
        wait(for: [expectation(for: there, evaluatedWith: nil)], timeout: timeout)
    }

    /// Launches to the title and taps once to start the wave.
    private func startRiding() -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES"]     // practice skips the lineup
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, screen: "title")
        Thread.sleep(forTimeInterval: 0.6)
        game.tap()
        waitFor(game, screen: "riding")
        return (app, game)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testTheDebugCornerTogglesTheOverlayWithoutSteering() {
        let (app, game) = startRiding()
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0.91, dy: 0.1))
        corner.tap()
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        middle.press(forDuration: 0.1, thenDragTo: middle.withOffset(CGVector(dx: -60, dy: 0)),
                     withVelocity: .slow, thenHoldForDuration: 0.7)
        attach("debug-overlay")
        XCTAssertEqual(state(game)["steerMax"], "0", "the corner tap did not steer")
    }

    func testTitleRideResultsAndBackToTheTitle() {
        let app = XCUIApplication()
        app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES"]     // practice skips the lineup
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, screen: "title")
        Thread.sleep(forTimeInterval: 1)
        XCTAssertEqual(state(game)["tick"], "0", "nothing rides until the title is tapped")
        attach("title")
        game.tap()
        waitFor(game, screen: "riding")

        // Nobody touches the screen: the ride finishes on its own and the results come up.
        waitFor(game, screen: "results", timeout: 90)
        let ended = state(game)
        print("SURF ended: \(ended)")
        attach("results")
        Thread.sleep(forTimeInterval: 1)
        game.tap()
        waitFor(game, screen: "title")
        Thread.sleep(forTimeInterval: 1)
        game.tap()
        let again = NSPredicate { _, _ in
            self.state(game)["screen"] == "riding" && Int(self.state(game)["tick"] ?? "0")! < Int(ended["tick"] ?? "0")!
        }
        wait(for: [expectation(for: again, evaluatedWith: nil)], timeout: 10)
    }

    func testHoldingAGentlePushUpFloatsOnceAndTheResultsListIt() {
        let (app, game) = startRiding()
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -45, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 6)
        waitFor(game, screen: "results", timeout: 90)
        Thread.sleep(forTimeInterval: 0.5)
        let s = state(game)
        print("SURF floater ride: \(s)")
        attach("results-floater")
        XCTAssertTrue((s["landed"] ?? "").contains("floater"), "got \(s["landed"] ?? "nothing")")
    }

    func testLaunchesAndTheThumbSteersTheSurfer() {
        let (app, game) = startRiding()
        let ticking = NSPredicate { _, _ in Int(self.state(game)["tick"] ?? "0")! > 30 }
        wait(for: [expectation(for: ticking, evaluatedWith: nil)], timeout: 15)
        attach("riding")

        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -120, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.7)
        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 120, dy: 0)),
                    withVelocity: .slow, thenHoldForDuration: 0.7)
        attach("after-drags")

        let s = state(game)
        print("SURF state: \(s)")
        XCTAssertEqual(Int(s["steerMin"] ?? ""), -127, "dragging left gives full up-the-wave steer")
        XCTAssertEqual(Int(s["steerMax"] ?? ""), 127, "dragging right gives full down steer")
        XCTAssertGreaterThan(Int(s["angMax"] ?? "0")!, 100, "the board turned up the face")
        XCTAssertLessThan(Int(s["angMin"] ?? "0")!, -100, "the board turned down")
    }
}
