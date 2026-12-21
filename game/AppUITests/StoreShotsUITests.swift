// SCRATCH (claude/store-shots-scratch): landscape App Store stills of arcade runs on the 6.9-inch simulator.
// Debug build with the DBG corner hidden (-hideDebugCorner), ridden by the debug arcade bot. Simulator renders.
import XCTest

final class StoreShotsUITests: XCTestCase {
    private static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../art/store/review").standardized

    override func setUp() { continueAfterFailure = true; XCUIDevice.shared.orientation = .portrait }
    override func tearDown() { XCUIDevice.shared.orientation = .portrait }

    private func state(_ e: XCUIElement) -> [String: String] {
        var out: [String: String] = [:]
        for pair in ((e.value as? String) ?? "").split(separator: ";") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func waitFor(_ what: String, timeout: TimeInterval = 20, _ ok: @escaping () -> Bool) {
        let e = expectation(for: NSPredicate { _, _ in ok() }, evaluatedWith: nil)
        e.expectationDescription = what
        wait(for: [e], timeout: timeout)
    }

    private func shoot(_ name: String) throws {
        let shot = XCUIScreen.main.screenshot()
        try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        try shot.pngRepresentation.write(to: Self.out.appendingPathComponent(name + ".png"))
    }

    private func run(_ tag: String, wave: String, stance: String, seconds: Int) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-skipIntro", "YES", "-freshProfile", "YES", "-returningPlayer", "YES",
                               "-arcadeSeconds", "\(seconds)", "-arcadeBot", "YES", "-hideDebugCorner", "YES",
                               "-wave", wave, "-stance", stance]
        app.launch()
        let fe = app.otherElements["frontEnd"], game = app.otherElements["game"]
        XCTAssertTrue(fe.waitForExistence(timeout: 20))
        waitFor("title") { self.state(fe)["screen"] == "title" }
        Thread.sleep(forTimeInterval: 0.8)
        try shoot("\(tag)-00-title")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        waitFor("riding", timeout: 15) { self.state(game)["screen"] == "riding" }
        XCUIDevice.shared.orientation = .landscapeLeft
        var n = 1, lastShot = Date(), lastMult = 1, sawTube = false
        let deadline = Date().addingTimeInterval(Double(seconds) * 3 + 60)
        while Date() < deadline && state(fe)["arcadeResult"] != "1" {
            let g = state(game)
            let mult = Int(g["amult"] ?? "") ?? 1
            let tube = g["inTube"] == "true"
            var why: String? = nil
            if mult > lastMult { why = "x\(mult)" }
            else if tube && !sawTube { why = "tube" }
            else if Date().timeIntervalSince(lastShot) > 1.6 { why = "t" }
            lastMult = max(lastMult, mult); if tube { sawTube = true } else if !tube { sawTube = false }
            if let w = why, n < 60 {
                try shoot(String(format: "%@-%02d-%@-%@", tag, n, w, g["move"] ?? "")); n += 1; lastShot = Date()
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        Thread.sleep(forTimeInterval: 1.4)
        try shoot("\(tag)-99-results")
        Thread.sleep(forTimeInterval: 1.5)
        try shoot("\(tag)-99-results-b")
        app.terminate()
    }

    func testStoreStillsLeftRegular() throws { try run("a", wave: "left", stance: "regular", seconds: 40) }
    func testStoreStillsRightGoofy() throws { try run("b", wave: "right", stance: "goofy", seconds: 40) }
}
