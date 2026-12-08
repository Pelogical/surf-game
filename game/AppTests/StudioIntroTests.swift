// Checks on the bundled studio intro film and the switch that turns it off. Whether it looks and sounds right
// can only be judged by watching it.
import XCTest
import AVFoundation
@testable import SurfExe

final class StudioIntroTests: XCTestCase {
    func testTheFilmIsBundledAsAPortraitClipWithSound() async throws {
        let url = try XCTUnwrap(StudioIntro.url(), "art/intro/created-good-ident.mp4 must be in the app bundle")
        let asset = AVURLAsset(url: url)
        let seconds = try await asset.load(.duration).seconds
        XCTAssertEqual(seconds, 5.3, accuracy: 0.1)
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        let video = try XCTUnwrap(videoTracks.first)
        let size = try await video.load(.naturalSize)
        XCTAssertGreaterThan(size.height, size.width, "the intro is portrait, like the game")
        let audio = try await asset.loadTracks(withMediaType: .audio)
        XCTAssertFalse(audio.isEmpty, "the intro has its sound")
    }

    func testPlaysUnlessSkipIntroIsSet() throws {
        let suite = "StudioIntroTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertTrue(StudioIntro.shouldPlay(defaults))
        defaults.set(true, forKey: "skipIntro")
        XCTAssertFalse(StudioIntro.shouldPlay(defaults))
    }
}
