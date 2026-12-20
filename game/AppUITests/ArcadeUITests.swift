// The arcade run in the simulator (owner 2026-12-20: "a classic indie arcade surfing app experience"): TAP TO SURF on
// the title starts a run on the side-on landscape ride, the run's HUD counts it, the results card comes up when the
// time is up, and AGAIN starts the next run with one tap. The run is shortened with `-arcadeSeconds` and ridden by the
// debug arcade bot (ordinary thumb inputs). Landscape stills go to art/arcade/review when the runner has
// WRITE_SCREENSHOTS=1 (xcodebuild: TEST_RUNNER_WRITE_SCREENSHOTS=1) and are attached either way. Simulator renders.
import XCTest

final class ArcadeUITests: XCTestCase {
    private static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../art/arcade/review").standardized
    private var writes: Bool { ProcessInfo.processInfo.environment["WRITE_SCREENSHOTS"] == "1" }

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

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

    private func isLandscape(_ e: XCUIElement) -> Bool {
        guard let s = state(e)["size"] else { return false }
        let p = s.split(separator: "x").compactMap { Double($0) }
        return p.count == 2 && p[0] > p[1]
    }

    private func int(_ e: XCUIElement, _ key: String) -> Int { Int(state(e)[key] ?? "") ?? -1 }

    private func shoot(_ name: String) throws {
        let shot = XCUIScreen.main.screenshot()
        let a = XCTAttachment(screenshot: shot); a.name = name; a.lifetime = .keepAlways; add(a)
        if writes {
            try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
            try shot.pngRepresentation.write(to: Self.out.appendingPathComponent(name + ".png"))
        }
    }

    private func tap(_ app: XCUIApplication, _ p: CGPoint) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)).tap()
    }

    func testARunEndsOnTheResultsCardAndAgainStartsTheNext() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skipIntro", "YES", "-freshProfile", "YES", "-returningPlayer", "YES", "-arcadeSeconds", "14",
                               "-arcadeBot", "YES", "-wave", "left", "-stance", "regular"]
        app.launch()
        let fe = app.otherElements["frontEnd"], game = app.otherElements["game"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        waitFor("title") { self.state(fe)["screen"] == "title" }
        XCTAssertEqual(state(fe)["arcade"], "on", "the side-on ride plays arcade runs by default")
        Thread.sleep(forTimeInterval: 0.6)
        try shoot("arcade-00-title")
        // TAP TO SURF: straight into a run, in landscape.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitFor("a run in landscape", timeout: 15) {
            self.state(fe)["screen"] == "surfing.freeSurf" && self.state(game)["screen"] == "riding"
                && self.state(game)["arcade"] == "on" && self.isLandscape(game)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertEqual(int(game, "arun"), 1)
        let full = int(game, "aleft")
        XCTAssertGreaterThan(full, 10_000, "the run starts with its whole clock")
        XCTAssertLessThanOrEqual(full, 14_000)

        // While it runs: the clock falls with riding time; stills of the HUD, and of a multiplier if the bot reaches one.
        var shotMid = false, shotMult = false
        let deadline = Date().addingTimeInterval(120)
        while Date() < deadline && state(fe)["arcadeResult"] != "1" {
            let g = state(game)
            if !shotMid, (Int(g["aleft"] ?? "") ?? 99_999) < full - 3_000 { shotMid = true; try shoot("arcade-01-mid-run") }
            if !shotMult, (Int(g["amult"] ?? "") ?? 1) >= 2 { shotMult = true; try shoot("arcade-02-multiplier") }
            Thread.sleep(forTimeInterval: 0.15)
        }
        XCTAssertEqual(state(fe)["arcadeResult"], "1", "the results card comes up when the time is up")
        XCTAssertEqual(state(game)["aover"], "1")
        XCTAssertEqual(int(game, "aleft"), 0)
        XCTAssertTrue(isLandscape(game), "the results card is in landscape")
        let score = int(game, "ascore")
        XCTAssertGreaterThanOrEqual(score, 0)
        XCTAssertEqual(int(fe, "arcadeBest"), score, "the first run's score is the best")
        Thread.sleep(forTimeInterval: 1.2)
        try shoot("arcade-03-results")

        // AGAIN: one tap, the next run, still in landscape.
        let again = try XCTUnwrap(hits(fe)["arcadeAgain"], "the results card has AGAIN")
        XCTAssertNotNil(hits(fe)["arcadeMenu"], "and a small MENU")
        XCTAssertNil(hits(fe)["pause"], "no pause button over the results card")
        tap(app, again)
        waitFor("the next run", timeout: 15) {
            self.state(fe)["arcadeResult"] == "0" && self.int(game, "arun") == 2 && self.state(game)["aover"] == "0"
                && self.state(game)["screen"] == "riding"
        }
        XCTAssertGreaterThan(int(game, "aleft"), 10_000, "a fresh clock")
        XCTAssertTrue(isLandscape(game))
        Thread.sleep(forTimeInterval: 1.5)
        try shoot("arcade-04-again")
    }
}
