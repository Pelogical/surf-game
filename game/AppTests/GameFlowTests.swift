// The screen flow: title -> (lineup ->) ride -> results -> title. No graphics, no touches.
import XCTest
@testable import SurfExe

final class GameFlowTests: XCTestCase {
    private let result = RideResult(outcome: "completed", scoreMilli: 12_340, tricks: [LandedTrick(name: "snap", pointsMilli: 900)], ticks: 1800)

    /// Runs `seconds` of frames. `ride` is non-nil once the ride is over.
    private func wait(_ flow: inout GameFlow, _ seconds: Double, ride: RideResult? = nil) {
        for _ in 0..<Int((seconds * 60).rounded(.up)) + 1 { flow.advance(1.0 / 60, ended: ride) }
    }

    func testOneTapOnTheTitleStartsAWave() {
        var flow = GameFlow()
        XCTAssertEqual(flow.screen, .title)
        wait(&flow, GameFlow.tapGuard)
        XCTAssertEqual(flow.tap(), .startRide)
        XCTAssertEqual(flow.screen, .riding)
        XCTAssertEqual(flow.tap(), .none, "while riding a touch is steering, never a menu tap")
    }

    func testTheResultsAppearShortlyAfterTheRideEnds() {
        var flow = GameFlow()
        wait(&flow, 1)
        _ = flow.tap()
        wait(&flow, 5)
        XCTAssertEqual(flow.screen, .riding, "an unfinished ride stays on screen")
        wait(&flow, GameFlow.resultsDelay / 2, ride: result)
        XCTAssertEqual(flow.screen, .riding, "the wipeout or kick-out is seen first")
        wait(&flow, GameFlow.resultsDelay, ride: result)
        XCTAssertEqual(flow.screen, .results(result))
    }

    func testResultsGoBackToTheTitleButNotByAccident() {
        var flow = GameFlow()
        wait(&flow, 1)
        _ = flow.tap()
        wait(&flow, GameFlow.resultsDelay + 0.1, ride: result)
        XCTAssertEqual(flow.tap(), .none, "a thumb still drumming does not skip the score")
        wait(&flow, GameFlow.tapGuard)
        XCTAssertEqual(flow.tap(), .showTitle)
        XCTAssertEqual(flow.screen, .title)
        XCTAssertEqual(flow.tap(), .none, "and one tap does not also start the next wave")
        wait(&flow, GameFlow.tapGuard)
        XCTAssertEqual(flow.tap(), .startRide)
    }

    func testWithoutPracticeTheTitleOpensTheLineupAndACatchStartsTheRide() {
        var flow = GameFlow()
        wait(&flow, GameFlow.tapGuard)
        XCTAssertEqual(flow.tap(practice: false), .showLineup)
        XCTAssertEqual(flow.screen, .lineup)
        wait(&flow, 2)
        XCTAssertEqual(flow.tap(practice: false), .none, "in the lineup a touch is a stroke, never a menu tap")
        flow.caught()
        XCTAssertEqual(flow.screen, .riding)
    }
}
