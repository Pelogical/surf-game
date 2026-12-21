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

    /// Launches to the title and taps once to start the wave. `extra` adds launch arguments (stance, wave, switches).
    private func startRiding(_ extra: [String] = []) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        // A fixed left on the old practice file unless the test picks (free surf chooses each wave's side since 2026-12-20).
        let pin = (extra.contains("-wave") ? [] : ["-wave", "left"]) + (extra.contains("-spot") ? [] : ["-spot", "newport"])
        app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES"] + pin + extra     // practice skips the lineup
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
        app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES", "-wave", "left", "-spot", "newport"]     // practice skips the lineup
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

    /// D042: stance and wave direction never invert the thumb. A right is a left mirrored, picture and touches
    /// together, so on a right "up the wave" is a drag to the screen's right; stance only changes the drawing
    /// (frontside or backside), never which way a drag steers. Each of the four set-ups, plus the board-mechanics
    /// switch off (release checklist A/B), drags up the wave and then down, and the rules must see full up steer, a
    /// board turned up the face, then full down steer and a board turned down. Simulator evidence, not a phone.
    func testSteeringNeverFlipsForStanceOrWaveDirection() {
        let setups: [(stance: String, wave: String, extra: [String])] = [
            ("regular", "left", []), ("goofy", "left", []), ("regular", "right", []), ("goofy", "right", []),
            ("regular", "left", ["-boardMechanics", "NO"]),
        ]
        for setup in setups {
            let name = "\(setup.stance)-on-\(setup.wave)" + (setup.extra.isEmpty ? "" : "-mechanics-off")
            let (app, game) = startRiding(["-stance", setup.stance, "-wave", setup.wave] + setup.extra)
            let ticking = NSPredicate { _, _ in Int(self.state(game)["tick"] ?? "0")! > 30 }
            wait(for: [expectation(for: ticking, evaluatedWith: nil)], timeout: 15)
            let expectedSide = (setup.stance == "goofy") == (setup.wave == "left") ? "FS" : "BS"
            XCTAssertEqual(state(game)["side"], expectedSide, "\(name): rider drawn on the right side")

            // Up the wave is toward the screen's left on a left, toward its right on a right (the scene is mirrored).
            let up: CGFloat = setup.wave == "right" ? 120 : -120
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: up, dy: 0)),
                        withVelocity: .slow, thenHoldForDuration: 0.7)
            let afterUp = state(game)
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: -up, dy: 0)),
                        withVelocity: .slow, thenHoldForDuration: 0.7)
            attach("steer-" + name)
            let s = state(game)
            print("SURF steer \(name): up \(afterUp) end \(s)")
            XCTAssertEqual(Int(afterUp["steerMin"] ?? ""), -127, "\(name): the drag up the wave steers fully up")
            XCTAssertEqual(Int(afterUp["steerMax"] ?? ""), 0, "\(name): the drag up the wave never steers down")
            XCTAssertGreaterThan(Int(afterUp["angMax"] ?? "0")!, 100, "\(name): the board turned up the face")
            XCTAssertEqual(Int(s["steerMax"] ?? ""), 127, "\(name): the drag back steers fully down")
            XCTAssertLessThan(Int(s["angMin"] ?? "0")!, -100, "\(name): the board turned down")
            app.terminate()
        }
    }
}
