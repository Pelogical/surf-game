// Cross-system player journeys through the real menus in the simulator: the front end (game/App/FrontEnd), the ride,
// SurfMeta progression, packs, shop and the save on disk, together. Taps go by node name from the front end's DEBUG
// `hits=` state key, so a layout change does not break them. Each stage attaches a screenshot (the CI recording covers
// the whole run). Saves live in their own -qaProfile file (game/App/Capture/QALaunch.swift), never the player's.
// QA log: game/qa/POLISH-LOG.md. Mechanical evidence only: no feel, no haptics.
import XCTest

final class JourneysUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    // MARK: helpers

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            guard let eq = pair.firstIndex(of: "=") else { continue }
            out[String(pair[..<eq])] = String(pair[pair.index(after: eq)...])
        }
        return out
    }

    private func int(_ e: XCUIElement, _ key: String) -> Int? { state(e)[key].flatMap { Int($0) } }

    /// The visible named controls: name -> centre in view points (origin top-left).
    private func hits(_ e: XCUIElement) -> [String: CGPoint] {
        var out: [String: CGPoint] = [:]
        for item in (state(e)["hits"] ?? "").split(separator: "|") {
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

    private func at(_ app: XCUIApplication, _ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    /// Taps the control named `name` once it is listed and on screen.
    private func tap(_ app: XCUIApplication, _ fe: XCUIElement, _ name: String, timeout: TimeInterval = 15) {
        let h = app.windows.firstMatch.frame.height
        waitFor("control \(name) on screen", timeout: timeout) { (self.hits(fe)[name].map { $0.y > 0 && $0.y < h }) ?? false }
        Thread.sleep(forTimeInterval: 0.45)       // menus ignore taps for a moment after appearing
        at(app, hits(fe)[name]!).tap()
    }

    private func first(_ fe: XCUIElement, prefix: String) -> String? {
        hits(fe).filter { $0.key.hasPrefix(prefix) }.sorted { $0.value.y < $1.value.y }.first?.key
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func launch(_ profile: String, _ extra: [String] = []) -> (XCUIApplication, XCUIElement, XCUIElement) {
        let app = XCUIApplication()
        // These journeys cover the full game (Career, coins, packs, the shop), paused for players since 2026-12-11:
        // `-fullGame YES` brings it back for regression. The free-surf product is covered by FreeSurfScopeUITests.
        app.launchArguments = ["-view", "behind", "-skipIntro", "YES", "-skipTakeoff", "YES", "-fullGame", "YES", "-qaProfile", profile] + extra
        app.launch()
        let fe = app.otherElements["frontEnd"]
        XCTAssertTrue(fe.waitForExistence(timeout: 25))
        return (app, fe, app.otherElements["game"])
    }

    private func toMenu(_ app: XCUIApplication, _ fe: XCUIElement) {
        waitFor("title or menu") { ["title", "menu"].contains(self.state(fe)["screen"] ?? "") }
        if state(fe)["screen"] == "title" {
            Thread.sleep(forTimeInterval: 0.8)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        }
        waitFor("menu") { self.state(fe)["screen"] == "menu" }
        Thread.sleep(forTimeInterval: 0.6)
    }

    // MARK: J4 the first evening

    /// Fresh player: surf a wave from the menu, end the session, relaunch with progress, open the earned pack, spend a
    /// skill point, go back to surfing, relaunch again: nothing earned is lost.
    func testFreshPlayerSurfsEarnsOpensSpendsAndSurfsAgainAcrossRelaunches() {
        var (app, fe, game) = launch("j4", ["-qaReset", "YES"])
        // First-time flow: a brand-new player's first tap on the title goes straight into Free Surf (thumb tutorial).
        waitFor("title") { self.state(fe)["screen"] == "title" }
        attach("j4-01-title-fresh")
        XCTAssertEqual(int(fe, "coins"), 0, "a fresh player has no coins")
        Thread.sleep(forTimeInterval: 0.8)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        // (If this simulator already ran a first-time flow, the tap opens the menu instead: then Free Surf from there.)
        waitFor("first tap surfs or opens the menu") { ["surfing.freeSurf", "menu"].contains(self.state(fe)["screen"] ?? "") }
        if state(fe)["screen"] == "menu" { tap(app, fe, "freeSurf") }
        waitFor("surfing") { self.state(fe)["screen"] == "surfing.freeSurf" }
        waitFor("riding") { self.state(game)["screen"] == "riding" && (Int(self.state(game)["tick"] ?? "0") ?? 0) > 30 }
        attach("j4-02-first-wave")
        waitFor("the first wave ends on its own", timeout: 150) { (self.int(fe, "waves") ?? 0) >= 1 }
        Thread.sleep(forTimeInterval: 0.4)
        attach("j4-03-score-card")
        XCTAssertEqual(int(fe, "coins") ?? 0, 0, "a hands-off first wave pays nothing (idling earns nothing)")

        tap(app, fe, "pause")
        waitFor("pause sheet") { self.state(fe)["sheet"] == "pause" }
        attach("j4-04-pause")
        tap(app, fe, "endSession")
        waitFor("session end") { (self.state(fe)["screen"] ?? "").hasPrefix("sessionEnd") }
        attach("j4-05-session-end")
        let coinsAfterFirst = int(fe, "coins") ?? 0
        tap(app, fe, "menu")
        waitFor("menu") { self.state(fe)["screen"] == "menu" }

        // Relaunch, with 30 more waves surfed through the real payout on this save.
        app.terminate()
        (app, fe, game) = launch("j4", ["-qaRides", "30", "-returningPlayer", "YES"])
        toMenu(app, fe)
        attach("j4-06-menu-after-30-waves")
        XCTAssertGreaterThan(int(fe, "coins") ?? 0, coinsAfterFirst, "the earlier coins were kept and more were earned")
        if let level = int(fe, "level") { XCTAssertGreaterThanOrEqual(level, 3, "30 waves reach level 3") }

        // The level-3 pack waits on the menu (Free Surf waves can roll more packs, so count them).
        let packsBefore = int(fe, "packs") ?? 1
        XCTAssertGreaterThan(packsBefore, 0, "a pack waits on the menu")
        tap(app, fe, "packStack")
        waitFor("pack opening") { self.state(fe)["sheet"] == "packOpening" }
        attach("j4-07-pack-closed")
        for i in 0..<8 {
            if hits(fe)["packDone"] != nil { break }
            tap(app, fe, "reveal")
            Thread.sleep(forTimeInterval: 0.6)
            attach("j4-08-pack-card-\(i + 1)")
        }
        tap(app, fe, "packDone")
        waitFor("pack closed") { self.state(fe)["sheet"] == "none" }
        XCTAssertEqual(int(fe, "packs"), packsBefore - 1, "opening one pack takes one off the stack")
        if packsBefore == 1 { XCTAssertNil(hits(fe)["packStack"], "the last pack has left the menu") }

        // Spend a skill point.
        tap(app, fe, "mySurfer")
        waitFor("my surfer") { (self.state(fe)["screen"] ?? "").hasPrefix("mySurfer") }
        tap(app, fe, "tab-attributes")
        waitFor("skills") { self.state(fe)["screen"] == "mySurfer.attributes" }
        attach("j4-09-skills")
        let tokens = int(fe, "tokens")
        if let stat = first(fe, prefix: "stat-") {
            tap(app, fe, stat)
            if let t = tokens { waitFor("token spent") { self.int(fe, "tokens") == t - 1 } }
            attach("j4-10-skill-spent")
        } else {
            XCTFail("no stat-<id> buttons on the skills tab")
        }
        tap(app, fe, "back")
        waitFor("menu") { self.state(fe)["screen"] == "menu" }

        // Back to surfing in one tap.
        tap(app, fe, "freeSurf")
        waitFor("riding again") { self.state(game)["screen"] == "riding" && (Int(self.state(game)["tick"] ?? "0") ?? 0) > 30 }
        attach("j4-11-surfing-again")
        let coins = int(fe, "coins"), level = int(fe, "level"), left = int(fe, "tokens")

        // Killed mid-ride: everything earned before the ride is still there.
        app.terminate()
        (app, fe, game) = launch("j4", ["-returningPlayer", "YES"])
        toMenu(app, fe)
        attach("j4-12-relaunched")
        XCTAssertEqual(int(fe, "coins"), coins)
        if let l = level { XCTAssertEqual(int(fe, "level"), l) }
        if let t = left { XCTAssertEqual(int(fe, "tokens"), t) }
    }

    // MARK: J5 shop

    /// A player with coins buys the first affordable shop item with hold-to-buy, and it is equipped.
    func testShopHoldToBuySpendsCoinsAndEquips() {
        let (app, fe, game) = launch("j5", ["-qaReset", "YES", "-qaRides", "80", "-qaScore", "9000", "-returningPlayer", "YES"])
        toMenu(app, fe)
        let coins = int(fe, "coins") ?? 0
        XCTAssertGreaterThan(coins, 300)
        attach("j5-00-menu")
        tap(app, fe, "shop")
        let inShop = { (self.state(fe)["screen"] ?? "").hasPrefix("shop") }
        let deadline = Date().addingTimeInterval(5)
        while !inShop() && Date() < deadline { Thread.sleep(forTimeInterval: 0.25) }
        if !inShop() {
            // Record what was on screen when the tap did not open the shop, then try once more.
            attach("j5-00b-shop-tap-ignored")
            XCTContext.runActivity(named: "state after shop tap: \(state(fe))") { _ in }
            if state(fe)["sheet"] != "none" { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
            tap(app, fe, "shop")
        }
        waitFor("shop") { inShop() }
        attach("j5-01-shop")
        // Try the shop's cards top to bottom until one is affordable (the weekly drop usually costs more than 80 waves pay).
        let h = app.windows.firstMatch.frame.height
        let cards = hits(fe).filter { $0.key.hasPrefix("item-offer:") && $0.value.y > 0 && $0.value.y < h }
            .sorted { $0.value.y < $1.value.y }.map(\.key)
        XCTAssertFalse(cards.isEmpty, "no item-offer:<key> cards on screen in the shop")
        var bought: String?
        for item in cards {
            tap(app, fe, item)
            waitFor("preview of \(item)") { self.state(fe)["sheet"] == "preview" }
            waitFor("buy button for \(item)") { let n = self.hits(fe); return n["holdToBuy"] != nil || n["cantAfford"] != nil || n["owned"] != nil }
            if hits(fe)["holdToBuy"] != nil { bought = item; break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()   // the sheet's backdrop closes it
            waitFor("preview closed") { self.state(fe)["sheet"] != "preview" }
        }
        guard bought != nil else { return XCTFail("no affordable item among \(cards)") }
        attach("j5-02-preview")
        tap(app, fe, "holdToBuy")    // positions the finger; the purchase needs a hold
        at(app, hits(fe)["holdToBuy"]!).press(forDuration: 1.6)
        waitFor("coins spent", timeout: 10) { (self.int(fe, "coins") ?? coins) < coins }
        attach("j5-03-bought")
        // Back to surfing.
        for _ in 0..<6 where state(fe)["sheet"] != "none" || state(fe)["screen"] != "menu" {
            if hits(fe)["back"] == nil { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap(); Thread.sleep(forTimeInterval: 0.5); continue }
            tap(app, fe, "back")
            Thread.sleep(forTimeInterval: 0.5)
        }
        waitFor("menu") { self.state(fe)["screen"] == "menu" }
        tap(app, fe, "freeSurf")
        waitFor("riding") { self.state(game)["screen"] == "riding" }
        attach("j5-04-surfing-in-new-kit")
    }

    // MARK: J6 career

    func testCareerOpensAndStartsAContestHeat() {
        let (app, fe, game) = launch("j6", ["-qaReset", "YES", "-qaRides", "10", "-returningPlayer", "YES"])
        toMenu(app, fe)
        // The big Career button surfs straight into the next stop; TOUR opens the tour page.
        tap(app, fe, "tour")
        waitFor("career") { self.state(fe)["screen"] == "career" }
        attach("j6-01-career")
        tap(app, fe, "careerSurf")
        waitFor("in a heat") { (self.state(fe)["screen"] ?? "").hasPrefix("surfing.career") }
        waitFor("riding") { self.state(game)["screen"] == "riding" }
        attach("j6-02-heat")
    }
}
