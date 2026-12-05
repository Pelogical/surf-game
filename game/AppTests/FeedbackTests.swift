// Which haptic and camera kick each event gets. No device and no graphics: these are the choices, not the feel.
import XCTest
import SurfCore
@testable import SurfExe

final class FeedbackTests: XCTestCase {
    private var tuning: Presentation!

    override func setUpWithError() throws { tuning = try GameContent(bundle: .main).presentation }

    private func cue(_ type: String, _ name: String, _ tier: Int, air: Bool = false) -> Feedback.Cue? {
        Feedback.cue(for: FreeEvent(type: type, tick: 0, name: name, tier: tier), air: air, tuning: tuning)
    }

    func testTheHitAtTheEndOfATrickGrowsWithTheTrick() throws {
        let cues = try (0...2).map { try XCTUnwrap(cue("trick_scored", "turn", $0)) }
        XCTAssertLessThan(cues[0].strength, cues[1].strength)
        XCTAssertLessThan(cues[1].strength, cues[2].strength)
        XCTAssertEqual(cues.map(\.style), [.light, .medium, .heavy])
        XCTAssertLessThan(cues[0].zoom, cues[2].zoom)
        let air = try XCTUnwrap(cue("trick_scored", "air", 1, air: true))
        XCTAssertGreaterThan(air.strength, cues[1].strength, "an air hits harder than a turn of the same tier")
        XCTAssertLessThanOrEqual(try XCTUnwrap(cue("trick_scored", "big spin", 2, air: true)).strength, 1)
    }

    func testTheFloaterBuzzesLightlyAsItStartsAndNotAgainAsItEnds() throws {
        let start = try XCTUnwrap(cue("trick_started", "floater", 0))
        XCTAssertEqual(start.style, .light)
        XCTAssertEqual(start.zoom, 0)
        XCTAssertNil(cue("trick_scored", "floater", 0))
    }

    func testNothingElseVibrates() {
        for type in ["trick_started", "air_started", "trick_extended", "flow", "swipe_missed", "fell"] {
            XCTAssertNil(cue(type, "snap", 1), type)
        }
    }

    func testTheCameraKickStartsFullAndDiesAway() {
        var kick = CameraKick()
        XCTAssertEqual(kick.scale, 1)
        kick.hit(zoom: 0.05, duration: 0.2)
        XCTAssertEqual(kick.scale, 1.05, accuracy: 1e-9)
        kick.advance(0.1)
        XCTAssertGreaterThan(kick.scale, 1)
        XCTAssertLessThan(kick.scale, 1.03)
        kick.advance(0.2)
        XCTAssertEqual(kick.scale, 1)
    }

    func testTheResultsListKeepsTricksInOrderAndSaysWhenItCuts() {
        let many = (1...25).map { LandedTrick(name: "snap \($0)", pointsMilli: 1000) }
        let lines = TrickList.lines(many, limit: 18)
        XCTAssertEqual(lines.count, 18)
        XCTAssertEqual(lines.first, "SNAP 1  1.0")
        XCTAssertEqual(lines.last, "+ 8 MORE")
        XCTAssertEqual(TrickList.lines([LandedTrick(name: "floater", pointsMilli: 250)], limit: 18), ["FLOATER  0.2"])
        XCTAssertEqual(TrickList.lines([], limit: 18), [])
    }
}
