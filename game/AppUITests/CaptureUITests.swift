// Capture mode in the simulator: a bundled tape plays through the real game with no touches, at a fixed 1/60 s step,
// and ends on the ride it promises. Screenshots at fixed ticks are the same frames on every run (visual QA).
import XCTest

final class CaptureUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func value(_ game: XCUIElement, _ key: String) -> String {
        ((game.value as? String) ?? "").split(separator: ";").first { $0.hasPrefix(key + "=") }.map { String($0.dropFirst(key.count + 1)) } ?? ""
    }

    private func attach(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testATapePlaysItsRideWithNoTouches() {
        let app = XCUIApplication()
        app.launchArguments = ["-view", "behind", "-skipIntro", "YES", "-freshProfile", "YES", "-captureTape", "smooth-air"]
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        XCTAssertEqual(value(game, "capture"), "replay")
        for tick in [240, 720, 1200] {
            let at = NSPredicate { _, _ in Int(self.value(game, "ctick")) ?? 0 >= tick }
            wait(for: [expectation(for: at, evaluatedWith: nil)], timeout: 90)
            attach("capture-smooth-air-\(tick)")
        }
        let done = NSPredicate { _, _ in self.value(game, "cdone").contains("smooth-air") }
        wait(for: [expectation(for: done, evaluatedWith: nil)], timeout: 120)
        attach("capture-smooth-air-end")
        XCTAssertEqual(value(game, "cwarn"), "0", "the replay rode exactly the tape's ride")
    }
}
