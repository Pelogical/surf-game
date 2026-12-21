// The first five minutes in the simulator (brief 3.10): fresh profiles played by the DEBUG persona driver
// (App/FrontEnd/PersonaDriver.swift) with ordinary touches, checked through the front end's state string
// (`ob=`, `lesson=`, `learned=`, `open=`, `obm=` local metrics). Each test is one kind of new player.
// Until the takeoff cutscene is on this branch, waves start on the face (-skipTakeoff) and control is assumed after 3 s.
import XCTest

final class FirstSessionUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            out[String(pair[..<eq])] = String(pair[pair.index(after: eq)...])
        }
        return out
    }

    /// One local metric from `obm=tap=1.2,ride=1.9,...`.
    private func metric(_ e: XCUIElement, _ key: String) -> Double? {
        for part in (state(e)["obm"] ?? "").split(separator: ",") {
            let kv = part.split(separator: "=")
            if kv.count == 2, kv[0] == key { return Double(kv[1]) }
        }
        return nil
    }

    private func waitUntil(_ what: String, timeout: TimeInterval = 60, _ cond: @escaping () -> Bool) {
        let p = NSPredicate { _, _ in cond() }
        let e = expectation(for: p, evaluatedWith: nil)
        e.expectationDescription = what
        wait(for: [e], timeout: timeout)
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(_ profile: String, persona: String?, rides: Int = 3, reset: Bool = true) -> (XCUIApplication, XCUIElement) {
        let app = XCUIApplication()
        // The first five minutes as built for the full game (reveals Career and the shop): `-fullGame YES`.
        var args = ["-view", "behind", "-skipIntro", "YES", "-skipTakeoff", "YES", "-fullGame", "YES", "-qaProfile", profile]
        if reset { args += ["-qaReset", "YES"] }
        if let p = persona { args += ["-persona", p, "-personaRides", String(rides)] }
        app.launchArguments = args
        app.launch()
        let fe = app.otherElements["frontEnd"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        return (app, fe)
    }

    /// A new player who follows the tips: in the water within seconds of the title, MOVE learned on the first wave,
    /// no numbers on the first card, then the session ends to the beach.
    func testNewPlayerIsSurfingInSecondsAndLearnsOneThingPerWave() {
        let (_, fe) = launch("fs-new", persona: "newPlayer", rides: 3)
        waitUntil("in the water", timeout: 20) { self.state(fe)["screen"] == "surfing.freeSurf" }
        XCTAssertEqual(state(fe)["lesson"], "move")
        // The persona answers the line within a second or two, so a slow poll can see it already learned.
        waitUntil("the MOVE line shows", timeout: 30) {
            let s = self.state(fe); return s["prompt"] == "move" || (s["learned"] ?? "").contains("move")
        }
        attach("fs-new-1-move-prompt")
        waitUntil("MOVE learned", timeout: 60) { (self.state(fe)["learned"] ?? "").contains("move") }
        attach("fs-new-2-move-learned")
        waitUntil("first wave over", timeout: 150) { Int(self.state(fe)["waves"] ?? "0") ?? 0 >= 1 }
        Thread.sleep(forTimeInterval: 0.3)
        attach("fs-new-3-first-card")
        waitUntil("three waves, then the beach", timeout: 400) { self.state(fe)["screen"] == "menu" }
        attach("fs-new-4-menu")
        // The lesson gestures must be ones the game recognises (a flick is 130 pt in 0.1 s; a pump sweep clears
        // minPumpSwing): a player who copies the demo learns TURN on the second wave.
        XCTAssertTrue((state(fe)["learned"] ?? "").contains("turn"), "TURN learned by copying the demo")
        if let tap = metric(fe, "tap"), let ride = metric(fe, "ride") {
            XCTAssertLessThan(ride - tap, 3, "title tap to first wave under 3 s")
        } else { XCTFail("no first-session metrics") }
        XCTAssertNotNil(metric(fe, "input"), "the first input was measured")
    }

    /// Ignores every tip and never touches the wave: the tips stop nagging, the waves still end, nothing stalls.
    func testAPlayerWhoNeverTouchesIsNeverStuck() {
        let (_, fe) = launch("fs-ignore", persona: "ignores", rides: 2)
        waitUntil("two hands-off waves, then the beach", timeout: 400) { self.state(fe)["screen"] == "menu" }
        attach("fs-ignore-menu")
        XCTAssertFalse((state(fe)["learned"] ?? "").contains("move"), "nothing was learned without input")
    }

    /// Timid thumb: small movements are not a line, so MOVE is offered again on the second wave.
    func testSmallInputsAreOfferedTheLessonAgain() {
        let (_, fe) = launch("fs-small", persona: "small", rides: 2)
        waitUntil("first wave over", timeout: 150) { Int(self.state(fe)["waves"] ?? "0") ?? 0 >= 1 }
        waitUntil("second wave under way", timeout: 20) { self.state(fe)["ob"] == "ride2" }
        XCTAssertEqual(state(fe)["lesson"], "move")
    }

    /// Skips the tips from Pause on the first wave: everything opens, nothing more is taught.
    func testSkippingTheTipsOpensEverything() {
        let (_, fe) = launch("fs-skip", persona: "skipper", rides: 1)
        waitUntil("skipped", timeout: 60) { self.state(fe)["ob"] == "skipped" }
        XCTAssertTrue((state(fe)["open"] ?? "").contains("shop"))
        waitUntil("the beach", timeout: 200) { self.state(fe)["screen"] == "menu" }
        attach("fs-skip-menu")
        XCTAssertEqual(state(fe)["prompt"], "none")
    }

    /// Killed after one wave and opened again: the title carries on with the first session, on the next lesson.
    func testRelaunchDuringTheFirstSessionCarriesOn() {
        var (app, fe) = launch("fs-relaunch", persona: "newPlayer", rides: 5)
        waitUntil("one wave done", timeout: 200) { Int(self.state(fe)["waves"] ?? "0") ?? 0 >= 1 }
        app.terminate()                                    // killed mid-session, on the second wave
        (app, fe) = launch("fs-relaunch", persona: nil, reset: false)
        waitUntil("title", timeout: 20) { self.state(fe)["screen"] == "title" }
        XCTAssertEqual(state(fe)["ob"], "ride2")
        Thread.sleep(forTimeInterval: 0.8)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitUntil("straight back in the water", timeout: 20) { self.state(fe)["screen"] == "surfing.freeSurf" }
        XCTAssertNotEqual(state(fe)["lesson"], "move", "MOVE was learned before the relaunch")
        XCTAssertTrue((state(fe)["obm"] ?? "").contains("relaunch=1"))
        attach("fs-relaunch-back-in")
    }
}
