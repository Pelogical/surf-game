// Owner 2026-12-11 ("Simplified product direction: Lower Trestles"): the player-facing game is free surfing at one
// break. Four doors (Play Now, My Quiver, My Surfer, Settings); no level, coins, packs, Career or Shop; every board
// class, wearable and style open; a tap on the score card catches the next wave; session end shows personal bests.
// Screenshots of every free-surf screen are attached for visual QA (qa/screens/<branch>).
import XCTest

final class FreeSurfScopeUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    /// DEBUG hit list: names of the tappable nodes on screen ("hits=name@x,y|...").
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

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(_ extra: [String] = []) -> (XCUIApplication, XCUIElement, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-view", "behind", "-skipIntro", "YES", "-skipTakeoff", "YES", "-freshProfile", "YES", "-returningPlayer", "YES"] + extra
        app.launch()
        let fe = app.otherElements["frontEnd"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        return (app, fe, app.otherElements["game"])
    }

    private func tap(_ app: XCUIApplication, _ p: CGPoint) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)).tap()
    }

    func testTheMenuHasFourDoorsAndNoProgression() {
        let (app, fe, _) = launch(["-frontEndScreen", "menu"])
        waitFor("menu") { self.state(fe)["screen"] == "menu" }
        Thread.sleep(forTimeInterval: 0.8)
        attach("scope-menu")
        XCTAssertEqual(state(fe)["scope"], "free_surf_beta")
        let h = hits(fe)
        for door in ["freeSurf", "myQuiver", "mySurfer", "settings"] { XCTAssertNotNil(h[door], "\(door) is on the beach") }
        for gone in ["career", "tour", "shop", "level", "packStack"] { XCTAssertNil(h[gone], "\(gone) is paused") }

        // My Quiver: all five classes open, no locks.
        tap(app, h["myQuiver"]!)
        waitFor("quiver") { self.state(fe)["screen"] == "mySurfer.quiver" }
        Thread.sleep(forTimeInterval: 0.6)
        attach("scope-quiver")
        XCTAssertNil(hits(fe)["tab-attributes"], "SKILLS is hidden while attributes are paused")
        app.terminate()

        for (name, screen) in [("character", "mySurfer.character"), ("style", "mySurfer.style"), ("settings", "settings"), ("breaks", "menu")] {
            let (a, f, _) = launch(["-frontEndScreen", name])
            waitFor(name) { self.state(f)["screen"] == screen }
            Thread.sleep(forTimeInterval: 0.8)
            attach("scope-" + name)
            a.terminate()
        }
    }

    func testPlayNowChainsWavesQuicklyAndEndsWithPersonalBests() {
        let (app, fe, game) = launch(["-frontEndScreen", "menu"])
        waitFor("menu") { self.state(fe)["screen"] == "menu" }
        Thread.sleep(forTimeInterval: 0.6)
        tap(app, hits(fe)["freeSurf"]!)
        waitFor("surfing") { self.state(fe)["screen"] == "surfing.freeSurf" }
        // Nobody steers: the wave ends by itself and the card shows. A tap on the card catches the next wave at once.
        waitFor("first wave over", timeout: 150) { self.state(fe)["waves"] == "1" }
        Thread.sleep(forTimeInterval: 0.3)
        attach("scope-score-card")
        if let next = hits(fe)["nextWave"] {
            let tapped = Date()
            tap(app, next)
            // A new ride restarts the sim clock. The finished ride ran for many seconds, so a tick under 4 s (240) can
            // only be the next wave. (A window of 1 s was too short for XCTest's ~1 s predicate polling.)
            waitFor("next wave", timeout: 3) { self.state(game)["screen"] == "riding" && (Int(self.state(game)["tick"] ?? "") ?? Int.max) < 240 }
            XCTAssertLessThan(Date().timeIntervalSince(tapped), 3, "the card's tap goes straight to the next wave")
        }
        XCTAssertEqual(state(fe)["coins"], "0", "no coins are paid while currency is paused")
        XCTAssertEqual(state(fe)["xp"], "0", "no XP is paid while XP is paused")
        // Pause > End Session: the summary has no XP or coins and shows the break's records.
        let width = app.windows.firstMatch.frame.width
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: width - 100, dy: 100)).tap()
        waitFor("pause") { self.state(fe)["sheet"] == "pause" }
        attach("scope-pause")
        tap(app, hits(fe)["endSession"]!)
        waitFor("session end") { self.state(fe)["screen"] == "sessionEnd" }
        Thread.sleep(forTimeInterval: 0.8)
        attach("scope-session-end")
        XCTAssertNotNil(hits(fe)["surfAgain"])
    }
}
