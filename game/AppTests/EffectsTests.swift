// Wipeout timing and lip spray: which one, when and how big. No graphics and no device.
import XCTest
import SurfCore
@testable import SurfExe

final class EffectsTests: XCTestCase {
    private var tuning: Presentation!

    override func setUpWithError() throws { tuning = try GameContent(bundle: .main).presentation }

    func testEachWayOfEndingBadlyHasItsOwnWipeout() {
        XCTAssertEqual(Wipeout.kind(for: "fall_lip"), .overTop)
        XCTAssertEqual(Wipeout.kind(for: "foam"), .whiteWater)
        XCTAssertEqual(Wipeout.kind(for: "fall_tube"), .whiteWater)
        XCTAssertNil(Wipeout.kind(for: "completed"))
        XCTAssertNil(Wipeout.kind(for: "closeout"), "riding out the closing section is a finished wave")
    }

    func testTheTwoWipeoutsFeelDifferentAndEveryBeatPlaysOnce() {
        var played: [Wipeout.Kind: [Feedback.Cue]] = [:]
        for kind in [Wipeout.Kind.overTop, .whiteWater] {
            var w = Wipeout(kind: kind, tuning: tuning)
            var cues: [Feedback.Cue] = []
            for _ in 0..<240 { cues += w.advance(1.0 / 60) }
            XCTAssertEqual(w.progress, 1)
            XCTAssertGreaterThan(w.duration, GameFlow.resultsDelay, "longer on screen than an ordinary ending")
            played[kind] = cues
        }
        XCTAssertEqual(played[.overTop]?.count, tuning.wipeout.overTop.beats.count)
        XCTAssertEqual(played[.whiteWater]?.count, tuning.wipeout.whiteWater.beats.count)
        XCTAssertNotEqual(played[.overTop], played[.whiteWater])
    }

    func testAStrongerMoveThrowsMoreSprayFasterAndItFallsAway() {
        let bursts = (0...2).map { tier -> Spray in
            var spray = Spray(tuning: tuning.spray)
            spray.burst(at: 100, tier: tier, power: 1)
            return spray
        }
        XCTAssertLessThan(bursts[0].drops.count, bursts[1].drops.count)
        XCTAssertLessThan(bursts[1].drops.count, bursts[2].drops.count)
        XCTAssertLessThan(bursts[0].drops.map(\.vy).max()!, bursts[2].drops.map(\.vy).max()!)
        var spray = bursts[2]
        spray.advance(Double(tuning.spray.lifeMs) / 1000 + 0.1)
        XCTAssertTrue(spray.drops.isEmpty)
    }

    func testATopTurnThrowsOneBurstAndOnlyIfItGetsUpToTheLip() throws {
        let content = try GameContent(bundle: .main)
        let turn = content.surf.free.tricks["turn"]!.code
        var st = FreeState()
        st.mode = .move; st.trKind = turn; st.trApexT = 10; st.trSwing = 20; st.trTier = 1
        func burstsOverATurn(peak: Int) -> Int {
            var spray = Spray(tuning: tuning.spray), bursts = 0
            for t in 1...20 {
                st.tick = 100 + t; st.trT = t; st.trPeak = peak * 64
                let before = spray.drops.count
                spray.follow(st, turnCode: turn, s: 50, floaterRideTicks: 30)
                if spray.drops.count > before { bursts += 1 }
            }
            return bursts
        }
        XCTAssertEqual(burstsOverATurn(peak: 980), 1)
        XCTAssertEqual(burstsOverATurn(peak: 600), 0)
        st.trKind = turn + 2                                    // not a top turn
        XCTAssertEqual(burstsOverATurn(peak: 980), 0)
    }

    func testResultsWaitForTheWipeout() {
        var flow = GameFlow()
        for _ in 0..<30 { flow.advance(1.0 / 60, ended: nil) }
        XCTAssertEqual(flow.tap(), .startRide)
        let result = RideResult(outcome: "foam", scoreMilli: 0, tricks: [], ticks: 600)
        for _ in 0..<90 { flow.advance(1.0 / 60, ended: result, delay: 1.8) }
        XCTAssertEqual(flow.screen, .riding, "still showing the wipeout at 1.5 s")
        for _ in 0..<30 { flow.advance(1.0 / 60, ended: result, delay: 1.8) }
        XCTAssertEqual(flow.screen, .results(result))
    }
}
