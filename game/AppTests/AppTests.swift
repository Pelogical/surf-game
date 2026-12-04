// Mocked interface tests (synthetic pointers, no real touches) plus checks on the bundled data and the
// 60 Hz driver. The input cases follow tests/free.test.mjs.
import XCTest
import SurfCore
@testable import SurfExe

final class ThumbInputTests: XCTestCase {
    private var input: ThumbInput!
    private var x: CGFloat = 300

    override func setUpWithError() throws {
        input = ThumbInput(tuning: try GameContent(bundle: .main).surf.free.input)
        x = 300
    }

    /// Drags slowly to `target`, holds, and returns the last sample.
    private func drag(to target: CGFloat) -> FreeInput {
        var out = FreeInput()
        while x != target {
            x += (target > x ? 1 : -1) * min(8, abs(target - x))
            input.pointerMove(1, to: CGPoint(x: x, y: 200))
            out = input.sample()
            XCTAssertEqual(out.swipe, 0, "slow drags are never tricks")
        }
        for _ in 0..<8 { out = input.sample() }
        return out
    }

    private func flick(to p: CGPoint) -> Int {
        input.pointerMove(1, to: p)
        var got = 0
        for _ in 0..<(3 + input.tuning.leftWaitTicks) { let o = input.sample(); if o.swipe != 0 { got = o.swipe } }
        return got
    }

    func testTouchPointIsNeutralAndDragSteersOnACurve() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 200))
        XCTAssertEqual(input.sample().steer, 0)
        let small = drag(to: 276).steer!, mid = drag(to: 252).steer!, full = drag(to: 100).steer!
        XCTAssertLessThan(small, 0, "left of the start heads up the wave")
        XCTAssertLessThan(mid, small)
        XCTAssertEqual(full, -127)
        XCTAssertGreaterThan(Double(abs(mid)), Double(abs(small)) * 2.5)
        XCTAssertGreaterThan(drag(to: 348).steer!, 0, "right of the start heads back down")
    }

    func testFlicksAreTricksAndReCentreTheThumb() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 200))
        _ = input.sample()
        XCTAssertEqual(flick(to: CGPoint(x: 450, y: 200)), 2, "flick right = turn")
        XCTAssertEqual(input.sample().steer, 0, "the end of the flick is the new neutral")
        for _ in 0..<20 { _ = input.sample() }
        XCTAssertEqual(flick(to: CGPoint(x: 450, y: 50)), 1, "flick up = air")
        for _ in 0..<20 { _ = input.sample() }
        XCTAssertEqual(flick(to: CGPoint(x: 300, y: 50)), 4, "flick left = carve")
    }

    func testASteeringCorrectionIsNotAFlickButALiftEndingOneIs() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 200))
        _ = input.sample()
        XCTAssertEqual(flick(to: CGPoint(x: 395, y: 200)), 0, "neutral to full lock at once is steering")
        for _ in 0..<20 { _ = input.sample() }
        input.pointerMove(1, to: CGPoint(x: 150, y: 200))
        input.pointerUp(1)
        XCTAssertEqual(input.sample().swipe, 4, "the swipe ended by lifting")
        XCTAssertEqual(input.sample().thumb, 0)
        for _ in 0..<20 { _ = input.sample() }
        input.pointerDown(2, at: CGPoint(x: 300, y: 200))
        _ = input.sample()
        input.pointerMove(2, to: CGPoint(x: 100, y: 200))
        input.pointerCancel(2)
        XCTAssertEqual(input.sample().swipe, 0, "a cancelled touch never fires")
    }

    func testASwipeLeftThatTurnsUpwardIsAnAir() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 400))
        _ = input.sample()
        var got: [Int] = []
        func move(_ x: CGFloat, _ y: CGFloat) {
            input.pointerMove(1, to: CGPoint(x: x, y: y))
            let o = input.sample()
            if o.swipe != 0 { got.append(o.swipe) }
        }
        for i in 1...5 { move(300 - 32 * CGFloat(i), 400) }
        for i in 1...5 { move(140, 400 - 34 * CGFloat(i)) }
        for _ in 0..<20 { move(140, 230) }
        XCTAssertEqual(got, [1], "one air, no carve")
    }

    func testSecondFingerIsHandDragAndCancelReleasesEverything() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 200))
        input.pointerDown(2, at: CGPoint(x: 350, y: 200))
        XCTAssertEqual(input.sample().drag, 1)
        input.pointerDown(3, at: CGPoint(x: 100, y: 200))
        input.pointerUp(2)
        XCTAssertEqual(input.sample().drag, 0, "a third finger is ignored")
        input.pointerUp(1)
        let o = input.sample()
        XCTAssertEqual([o.steer ?? -999, o.swipe, o.drag, o.hold], [0, 0, 0, 0])
    }

    func testPushingRightHoldsTheTurn() {
        input.pointerDown(1, at: CGPoint(x: 300, y: 200))
        _ = input.sample()
        XCTAssertEqual(drag(to: 395).hold, 1)
        XCTAssertEqual(drag(to: 320).hold, 0)
    }
}

final class GameSessionTests: XCTestCase {
    func testBundledDataLoadsTheNewportWave() throws {
        let content = try GameContent(bundle: .main)
        XCTAssertEqual(content.wave.breakId, "newport")
        XCTAssertEqual(content.wave.heightMm, 1400)
        XCTAssertEqual(content.sections.count, content.wave.sections.count)
        XCTAssertEqual(content.surf.sim.tickHz, 60)
    }

    func testRunsSixtyTicksPerSecondAtAnyFrameRate() throws {
        let content = try GameContent(bundle: .main)
        for fps in [30, 60, 120] {
            let session = try GameSession(content: content)
            for _ in 0..<(fps * 2) { _ = session.advance(1 / Double(fps)) { FreeInput(steer: 0) } }
            XCTAssertTrue((119...120).contains(session.sim.st.tick), "\(fps) fps ran \(session.sim.st.tick) ticks in 2 s")
        }
    }

    func testALongStallDoesNotFastForward() throws {
        let session = try GameSession(content: try GameContent(bundle: .main))
        _ = session.advance(3) { FreeInput(steer: 0) }
        XCTAssertEqual(session.sim.st.tick, GameSession.maxTicksPerFrame)
    }
}
