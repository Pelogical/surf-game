// The v2 front end in the simulator: the 2-tap return journey (title, Free Surf), the Free Surf loop with no results
// screen, pause, and a screenshot of every screen. Reads the state string the front end puts on its own view.
import XCTest

final class FrontEndUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=")
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func waitFor(_ e: XCUIElement, _ key: String, _ value: String, timeout: TimeInterval = 15) {
        let there = NSPredicate { _, _ in self.state(e)[key] == value }
        wait(for: [expectation(for: there, evaluatedWith: nil)], timeout: timeout)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    /// `takeoff: false` starts every wave on its face (-skipTakeoff), for tests that never touch the screen.
    private func launch(_ extra: [String] = [], takeoff: Bool = false) -> (XCUIApplication, XCUIElement, XCUIElement) {
        let app = XCUIApplication()
        app.launchArguments = ["-view", "behind", "-skipIntro", "YES", "-freshProfile", "YES"] + (takeoff ? [] : ["-skipTakeoff", "YES"]) + extra
        app.launch()
        let fe = app.otherElements["frontEnd"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        return (app, fe, app.otherElements["game"])
    }

    /// Journey 1 of the v2 doc: open the game and surf in 2 taps (tap anywhere, then Free Surf).
    func testReturningPlayerSurfsInTwoTaps() {
        let (app, fe, game) = launch(["-returningPlayer", "YES"])
        waitFor(fe, "screen", "title")
        Thread.sleep(forTimeInterval: 1.0)
        attach("1-title")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()            // tap 1
        waitFor(fe, "screen", "menu")
        Thread.sleep(forTimeInterval: 0.8)
        attach("2-menu")
        // Free Surf is the biggest button, at the bottom where the thumb rests (clear of its break chevron on the right).
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 1.0)).withOffset(CGVector(dx: 0, dy: -100)).tap()   // tap 2
        waitFor(fe, "screen", "surfing.freeSurf")
        let riding = NSPredicate { _, _ in self.state(game)["screen"] == "riding" && Int(self.state(game)["tick"] ?? "0") ?? 0 > 30 }
        wait(for: [expectation(for: riding, evaluatedWith: nil)], timeout: 15)
        attach("3-surfing")
    }

    /// A brand-new player: one tap on the title and they are on their first wave, with the controls lesson showing.
    func testFirstTimePlayerSurfsInOneTap() {
        let (app, fe, game) = launch()
        waitFor(fe, "screen", "title")
        Thread.sleep(forTimeInterval: 0.8)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitFor(fe, "screen", "surfing.freeSurf")
        let riding = NSPredicate { _, _ in self.state(game)["screen"] == "riding" && Int(self.state(game)["tick"] ?? "0") ?? 0 > 30 }
        wait(for: [expectation(for: riding, evaluatedWith: nil)], timeout: 15)
        attach("first-wave-lesson")
    }

    /// Free Surf has no results screen: the score card floats and the next wave starts by itself. Then pause, end.
    func testFreeSurfChainsWavesThenPauseAndEnd() {
        let (app, fe, game) = launch(["-frontEndScreen", "menu"])
        waitFor(fe, "screen", "menu")
        Thread.sleep(forTimeInterval: 0.6)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 1.0)).withOffset(CGVector(dx: 0, dy: -100)).tap()
        waitFor(fe, "screen", "surfing.freeSurf")
        // Nobody touches the screen: the wave ends on its own, the card shows, and a second wave starts.
        waitFor(fe, "waves", "1", timeout: 120)
        Thread.sleep(forTimeInterval: 0.5)
        attach("4-score-card")
        let again = NSPredicate { _, _ in self.state(game)["screen"] == "riding" && Int(self.state(game)["tick"] ?? "0") ?? 0 > 10 }
        wait(for: [expectation(for: again, evaluatedWith: nil)], timeout: 15)
        XCTAssertNotEqual(state(game)["screen"], "results", "Free Surf never shows the results screen")
        // Pause sits top right, left of the debug corner in debug builds.
        let width = app.windows.firstMatch.frame.width
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: width - 100, dy: 100)).tap()
        waitFor(fe, "sheet", "pause")
        attach("5-pause")
    }

    /// One screenshot of every front-end screen, opened directly.
    func testEveryScreen() {
        for name in ["menu", "character", "quiver", "style", "skills", "shop", "preview", "career", "settings", "profile", "breaks", "compare"] {
            let (app, fe, _) = launch(["-frontEndScreen", name, "-fullGame", "YES"])
            let there = NSPredicate { _, _ in self.state(fe)["screen"] != "title" }
            wait(for: [expectation(for: there, evaluatedWith: nil)], timeout: 15)
            Thread.sleep(forTimeInterval: 1.0)
            attach("screen-" + name)
            app.terminate()
        }
    }

    /// Owner 2026-12-09: every Free Surf wave starts with the takeoff cutscene (paddle in, pop-up, drop, camera into
    /// the riding view) with no input, then the ride is the player's. The next wave starts with it again.
    func testFreeSurfStartsWithTheTakeoffCutscene() {
        let (app, fe, game) = launch(["-frontEndScreen", "menu", "-returningPlayer", "YES"], takeoff: true)
        waitFor(fe, "screen", "menu")
        Thread.sleep(forTimeInterval: 0.6)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 1.0)).withOffset(CGVector(dx: 0, dy: -100)).tap()
        waitFor(fe, "screen", "surfing.freeSurf")
        let playing = NSPredicate { _, _ in self.state(game)["cut"] == "playing" }
        wait(for: [expectation(for: playing, evaluatedWith: nil)], timeout: 20)
        XCTAssertEqual(state(game)["screen"], "riding")
        for k in 1...5 { attach("takeoff-cutscene-\(k)"); Thread.sleep(forTimeInterval: 0.45) }
        let done = NSPredicate { _, _ in self.state(game)["cut"] == "done" }
        wait(for: [expectation(for: done, evaluatedWith: nil)], timeout: 10)
        attach("takeoff-cutscene-handoff")
        XCTAssertEqual(state(game)["screen"], "riding", "the ride is under way after the cutscene, with no input")
    }

    /// A tap during the cutscene skips to the hand-off: same wave, same start, and the ride is the player's.
    func testATapSkipsTheTakeoffCutscene() {
        let (app, fe, game) = launch(["-frontEndScreen", "menu", "-returningPlayer", "YES"], takeoff: true)
        waitFor(fe, "screen", "menu")
        Thread.sleep(forTimeInterval: 0.6)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 1.0)).withOffset(CGVector(dx: 0, dy: -100)).tap()
        let playing = NSPredicate { _, _ in self.state(game)["cut"] == "playing" }
        wait(for: [expectation(for: playing, evaluatedWith: nil)], timeout: 20)
        Thread.sleep(forTimeInterval: 0.5)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).tap()
        let done = NSPredicate { _, _ in self.state(game)["cut"] == "done" }
        wait(for: [expectation(for: done, evaluatedWith: nil)], timeout: 5)
        attach("takeoff-skipped")
    }
}
