// The side-on landscape ride (owner 2026-12-20: "side on view, but a slight down the line angle"), in the simulator.
// The menus open portrait; a ride turns the screen to landscape with the rider already on the wave (no lineup, no
// takeoff cutscene); a drag steers it; ending the session turns the screen back to portrait. Landscape stills go to
// art/wave/review/side-landscape when the runner has WRITE_SCREENSHOTS=1 (xcodebuild: TEST_RUNNER_WRITE_SCREENSHOTS=1),
// and are attached either way. Simulator renders, not a phone.
import XCTest

final class SideViewUITests: XCTestCase {
    private static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../art/wave/review/side-landscape").standardized
    private var writes: Bool { ProcessInfo.processInfo.environment["WRITE_SCREENSHOTS"] == "1" }

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // The next test class must not start on a turned simulator.
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func hits(_ e: XCUIElement) -> [String: CGPoint] {
        var out: [String: CGPoint] = [:]
        guard let list = state(e)["hits"] else { return out }
        for item in list.split(separator: "|") {
            let parts = item.split(separator: "@")
            guard parts.count == 2 else { continue }
            let xy = parts[1].split(separator: ",").compactMap { Double($0) }
            if xy.count == 2 { out[String(parts[0])] = CGPoint(x: xy[0], y: xy[1]) }
        }
        return out
    }

    private func waitFor(_ what: String, timeout: TimeInterval = 20, _ ok: @escaping () -> Bool) {
        let e = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
        e.expectationDescription = what
        wait(for: [e], timeout: timeout)
    }

    /// The game scene's size from its state string ("size=844x390").
    private func sceneSize(_ game: XCUIElement) -> CGSize? {
        guard let s = state(game)["size"] else { return nil }
        let p = s.split(separator: "x").compactMap { Double($0) }
        return p.count == 2 ? CGSize(width: p[0], height: p[1]) : nil
    }
    private func isLandscape(_ game: XCUIElement) -> Bool { sceneSize(game).map { $0.width > $0.height } ?? false }

    private func shoot(_ name: String) throws {
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
        if writes {
            try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
            try shot.pngRepresentation.write(to: Self.out.appendingPathComponent(name + ".png"))
        }
    }

    /// The thumb's drag in the landscape ride, in normalised screen coordinates (the device is turned to match).
    private func drag(_ app: XCUIApplication, from: CGVector, by: CGVector, hold: TimeInterval = 0.6) {
        let a = app.coordinate(withNormalizedOffset: from)
        a.press(forDuration: 0.05, thenDragTo: a.withOffset(by), withVelocity: .slow, thenHoldForDuration: hold)
    }

    /// Practice (classic menus, the simplest path to a ride) in each of the four cases: regular and goofy, left and
    /// right. The ride is landscape at once, in the side view, and a drag steers it.
    func testTheRideIsSideOnInLandscapeInAllFourCases() throws {
        for (stance, wave) in [("regular", "left"), ("goofy", "left"), ("regular", "right"), ("goofy", "right")] {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES",
                                   "-stance", stance, "-wave", wave, "-spot", "newport"]
            app.launch()
            let game = app.otherElements["game"]
            XCTAssertTrue(game.waitForExistence(timeout: 20))
            waitFor("title") { self.state(game)["screen"] == "title" }
            XCTAssertEqual(state(game)["viewMode"], "side", "the side view is the default")
            XCTAssertFalse(isLandscape(game), "the menus open portrait")
            Thread.sleep(forTimeInterval: 0.6)
            game.tap()
            waitFor("riding in landscape", timeout: 10) { self.state(game)["screen"] == "riding" && self.isLandscape(game) }
            XCUIDevice.shared.orientation = .landscapeLeft      // the simulator turned to match the screen
            XCTAssertEqual(state(game)["cut"], "none", "no takeoff cutscene in the side view")
            waitFor("the rules run", timeout: 5) { (Int(self.state(game)["tick"] ?? "0") ?? 0) > 30 }
            Thread.sleep(forTimeInterval: 0.8)
            try shoot("\(stance)-on-\(wave)-trim")
            // Left of where the thumb lands heads up the wave, right heads down (ThumbInput, unchanged).
            drag(app, from: CGVector(dx: 0.6, dy: 0.6), by: CGVector(dx: -90, dy: 0), hold: 0.4)
            try shoot("\(stance)-on-\(wave)-steer-up")
            drag(app, from: CGVector(dx: 0.4, dy: 0.6), by: CGVector(dx: 90, dy: 0), hold: 0.3)
            let s = state(game)
            XCTAssertNotEqual(s["steerMin"], "0", "a drag in landscape steered (\(stance) on a \(wave))")
            XCTAssertNotEqual(s["steerMax"], "0", "a drag in landscape steered (\(stance) on a \(wave))")
            app.terminate()
        }
    }

    /// The barrel in the ride itself: the debug barrel bot (ordinary steer inputs) rides the barrel lab, and the frame
    /// freezes once covered. The side view draws the lip over the rider in the same view (no switch to the
    /// behind-view tube).
    func testTheBarrelIsDrawnSideOnInTheRide() throws {
        for (file, shotState, stance) in [("barrel-shallow-backside", "shallow", "regular"), ("barrel-deep-frontside", "deep", "goofy")] {
            XCUIDevice.shared.orientation = .portrait
            let app = XCUIApplication()
            app.launchArguments = ["-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES", "-spot", "tube_lab",
                                   "-stance", stance, "-wave", "left", "-barrelBot", "hold", "-barrelShot", shotState]
            app.launch()
            let game = app.otherElements["game"]
            XCTAssertTrue(game.waitForExistence(timeout: 20))
            waitFor("title") { self.state(game)["screen"] == "title" }
            Thread.sleep(forTimeInterval: 0.6)
            game.tap()
            waitFor("riding in landscape", timeout: 10) { self.state(game)["screen"] == "riding" && self.isLandscape(game) }
            XCUIDevice.shared.orientation = .landscapeLeft
            waitFor("covered (\(shotState))", timeout: 90) { self.state(game)["frozen"] == "1" }
            Thread.sleep(forTimeInterval: 0.4)
            XCTAssertNotEqual(state(game)["inTube"], "0", "the rider is in the barrel")
            try shoot(file)
            app.terminate()
        }
    }

    /// Play Now with the front end: portrait menu, landscape ride with the in-water HUD, the score card in landscape,
    /// and back to portrait when the session ends. Pins `-arcade NO` (2026-12-20): Free Surf now plays arcade runs,
    /// which have no score card between waves (ArcadeUITests covers them); this keeps the plain loop covered.
    func testPlayNowRidesLandscapeAndTheMenusComeBackPortrait() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skipIntro", "YES", "-freshProfile", "YES", "-returningPlayer", "YES", "-frontEndScreen", "menu",
                               "-wave", "left", "-stance", "regular", "-arcade", "NO"]
        app.launch()
        let fe = app.otherElements["frontEnd"], game = app.otherElements["game"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        waitFor("menu") { self.state(fe)["screen"] == "menu" }
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertFalse(isLandscape(game))
        let door = try XCTUnwrap(hits(fe)["freeSurf"])
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: door.x, dy: door.y)).tap()
        waitFor("surfing in landscape", timeout: 10) {
            self.state(fe)["screen"] == "surfing.freeSurf" && self.state(game)["screen"] == "riding" && self.isLandscape(game)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(state(game)["cut"], "none")
        XCTAssertEqual(state(game)["lineup"] ?? "", "", "no lineup in the side view: the rider is on the wave")
        Thread.sleep(forTimeInterval: 1.0)
        try shoot("freesurf-riding-hud")
        drag(app, from: CGVector(dx: 0.6, dy: 0.65), by: CGVector(dx: -80, dy: 0), hold: 0.8)
        try shoot("freesurf-steering")
        // The pause button is in landscape's top-right corner, inside the screen.
        let pause = try XCTUnwrap(hits(fe)["pause"])
        let size = try XCTUnwrap(sceneSize(game))
        XCTAssertGreaterThan(pause.x, size.width / 2)
        XCTAssertLessThan(pause.x, size.width - 20)
        XCTAssertLessThan(pause.y, size.height / 3)
        // Nobody steers on: the wave ends by itself and the score card shows, still in landscape.
        waitFor("first wave over", timeout: 150) { self.state(fe)["waves"] == "1" }
        Thread.sleep(forTimeInterval: 0.4)
        XCTAssertTrue(isLandscape(game), "the score card stays in landscape between waves")
        try shoot("freesurf-score-card")
        // Pause, then end the session: back to the portrait menus.
        let p = try XCTUnwrap(hits(fe)["pause"])
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)).tap()
        waitFor("pause") { self.state(fe)["sheet"] == "pause" }
        try shoot("freesurf-pause")
        let end = try XCTUnwrap(hits(fe)["endSession"])
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: end.x, dy: end.y)).tap()
        waitFor("session end") { self.state(fe)["screen"] == "sessionEnd" }
        XCUIDevice.shared.orientation = .portrait
        // The game is parked (paused) behind the menus, so the front end's own size says how the screen stands.
        waitFor("portrait again", timeout: 10) { !self.isLandscape(fe) }
        Thread.sleep(forTimeInterval: 0.8)
        try shoot("freesurf-session-end-portrait")
    }
}
