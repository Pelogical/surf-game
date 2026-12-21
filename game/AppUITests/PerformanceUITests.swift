// Performance trend checks on the simulator (QA / native-engineering workstream, WS06).
// Simulator numbers are not iPhone numbers: they track regressions between builds, they do not prove 60 fps on a phone.
// Baselines are not enforced yet; the ios-native workflow prints the measurements on the run page.
import XCTest

final class PerformanceUITests: XCTestCase {
    private let args = ["-view", "behind", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES", "-classicMenus", "YES", "-wave", "left", "-spot", "newport"]

    private func screen(_ game: XCUIElement) -> String {
        ((game.value as? String) ?? "").split(separator: ";").first { $0.hasPrefix("screen=") }.map { String($0.dropFirst(7)) } ?? ""
    }

    private func waitFor(_ game: XCUIElement, screen want: String, timeout: TimeInterval = 20) {
        let there = NSPredicate { _, _ in self.screen(game) == want }
        wait(for: [expectation(for: there, evaluatedWith: nil)], timeout: timeout)
    }

    /// Cold launch to a responsive first screen (intro skipped).
    func testLaunchTime() {
        let options = XCTMeasureOptions()
        options.iterationCount = 3
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            let app = XCUIApplication()
            app.launchArguments = args
            app.launch()
            app.terminate()
        }
    }

    /// CPU, memory and wall time while riding and steering for about eight seconds, three times.
    func testRidingCPUAndMemory() { ridingCPUAndMemory(extra: []) }

    /// The same ride on the old SpriteKit riding view (-oldRidingView), to compare against the pixel-buffer RideView.
    func testRidingCPUAndMemoryOldView() { ridingCPUAndMemory(extra: ["-oldRidingView", "YES"]) }

    private func ridingCPUAndMemory(extra: [String]) {
        let app = XCUIApplication()
        app.launchArguments = args + extra
        app.launch()
        let game = app.otherElements["game"]
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        waitFor(game, screen: "title")
        Thread.sleep(forTimeInterval: 0.6)

        let options = XCTMeasureOptions()
        options.iterationCount = 3
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        measure(metrics: [XCTCPUMetric(application: app), XCTMemoryMetric(application: app), XCTClockMetric()],
                options: options) {
            if screen(game) != "title" {           // back to the title between iterations
                app.terminate(); app.launch()
                waitFor(game, screen: "title")
                Thread.sleep(forTimeInterval: 0.6)
            }
            game.tap()
            waitFor(game, screen: "riding")
            startMeasuring()
            let thumb = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            for i in 0..<6 {
                let dx: CGFloat = i % 2 == 0 ? -70 : 70
                thumb.press(forDuration: 0.05, thenDragTo: thumb.withOffset(CGVector(dx: dx, dy: 0)),
                            withVelocity: .default, thenHoldForDuration: 1.0)
            }
            stopMeasuring()
            let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            shot.name = "perf-riding"; shot.lifetime = .keepAlways; add(shot)
            app.terminate(); app.launch()
            waitFor(game, screen: "title")
            Thread.sleep(forTimeInterval: 0.6)
        }
    }
}
