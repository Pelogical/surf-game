// The riding camera in the four cases (regular and goofy, left and right), for the owner to look at without the phone.
// Writes art/wave/review/camera/*.png only when the runner has WRITE_SCREENSHOTS=1
// (xcodebuild: TEST_RUNNER_WRITE_SCREENSHOTS=1). Run it on a 390 x 844 simulator (iPhone 16e).
import XCTest

final class CameraScreenshotUITests: XCTestCase {
    private static let out = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../art/wave/review/camera").standardized

    private func screen(_ game: XCUIElement) -> String {
        ((game.value as? String) ?? "").split(separator: ";").first { $0.hasPrefix("screen=") }.map { String($0.dropFirst(7)) } ?? ""
    }

    func testFourCases() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["WRITE_SCREENSHOTS"] == "1", "set WRITE_SCREENSHOTS=1 to write them")
        try FileManager.default.createDirectory(at: Self.out, withIntermediateDirectories: true)
        for (stance, wave) in [("regular", "left"), ("goofy", "left"), ("regular", "right"), ("goofy", "right")] {
            let app = XCUIApplication()
            app.launchArguments = ["-view", "behind", "-classicMenus", "YES", "-skipIntro", "YES", "-freshProfile", "YES", "-practice", "YES", "-stance", stance, "-wave", wave]
            app.launch()
            let game = app.otherElements["game"]
            XCTAssertTrue(game.waitForExistence(timeout: 20))
            let title = NSPredicate { _, _ in self.screen(game) == "title" }
            wait(for: [expectation(for: title, evaluatedWith: nil)], timeout: 15)
            Thread.sleep(forTimeInterval: 0.6)
            game.tap()
            Thread.sleep(forTimeInterval: 1.4)          // past the end of the takeoff, riding in trim
            let shot = XCUIScreen.main.screenshot()
            try shot.pngRepresentation.write(to: Self.out.appendingPathComponent("\(stance)-on-\(wave).png"))
            let a = XCTAttachment(screenshot: shot); a.name = "\(stance)-on-\(wave)"; a.lifetime = .keepAlways; add(a)
            app.terminate()
        }
    }
}
