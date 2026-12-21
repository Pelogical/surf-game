// The side-on ride's thumb (owner 2026-12-21: "could we do a kind of hybrid angeled control system. up and left, vs
// down and right"): steering on the diagonal, the brake on the other diagonal, flicks unchanged. Read through the
// phone's own input reader (ThumbGesture) with the shipping tuning in data/free.json. The behind view (diagonal off)
// is pinned by the existing input tests, untouched.
import XCTest
import Foundation
@testable import SurfCore

final class ThumbDiagonalTests: XCTestCase {
    lazy var content = try! SurfContent(dataDir: FixtureTests.repo.appendingPathComponent("data"))

    func gesture() -> ThumbGesture {
        XCTAssertEqual(content.free.input.sideSteerAxis, "diagonal", "the side-on ride reads the thumb on the diagonal")
        return ThumbGesture(tuning: content.free.input, diagonal: true)
    }

    /// Lands at (200, 500), moves slowly to `to` over `ticks`, then samples a few still ticks: the settled reading.
    func held(_ to: ThumbPoint, ticks: Int = 20) -> FreeInput {
        var g = gesture()
        let from = ThumbPoint(200, 500)
        g.pointerDown(1, at: from)
        _ = g.sample()
        var last = g.sample()
        for i in 1...ticks {
            let t = Double(i) / Double(ticks)
            g.pointerMove(1, to: ThumbPoint(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t))
            last = g.sample()
            XCTAssertEqual(last.swipe, 0, "a slow drag is never a flick")
        }
        for _ in 0..<3 { last = g.sample() }
        return last
    }

    func testUpOrLeftClimbsDownOrRightDrops() {
        let left = (held(ThumbPoint(140, 500)).steer ?? 0), up = (held(ThumbPoint(200, 440)).steer ?? 0)
        let right = (held(ThumbPoint(260, 500)).steer ?? 0), down = (held(ThumbPoint(200, 560)).steer ?? 0)
        XCTAssertLessThan(left, -40); XCTAssertLessThan(up, -40)
        XCTAssertEqual(left, up, "up steers exactly like left")
        XCTAssertGreaterThan(right, 40); XCTAssertGreaterThan(down, 40)
        XCTAssertEqual(right, down, "down steers exactly like right")
        XCTAssertEqual(left, -right, "climbing and dropping are mirror images")
        // The diagonal itself (up and left together) steers harder than either alone.
        XCTAssertLessThan((held(ThumbPoint(140, 440)).steer ?? 0), left)
        XCTAssertGreaterThan((held(ThumbPoint(260, 560)).steer ?? 0), right)
        // Across the diagonal (up and right) is no steering at all.
        XCTAssertEqual((held(ThumbPoint(240, 460)).steer ?? 0), 0)
    }

    func testTheBrakeIsAPullDownAndLeft() {
        XCTAssertGreaterThan(held(ThumbPoint(160, 540)).brake, 60, "down and to the left brakes")
        XCTAssertEqual(held(ThumbPoint(140, 560)).brake, 127, "further down and left is full brake")
        XCTAssertEqual(held(ThumbPoint(200, 600)).brake, 0, "a straight pull down drops, it does not brake")
        XCTAssertEqual(held(ThumbPoint(100, 500)).brake, 0, "a straight drag left climbs, it does not brake")
        XCTAssertEqual(held(ThumbPoint(260, 440)).brake, 0, "up and right never brakes")
        XCTAssertEqual(held(ThumbPoint(205, 505)).brake, 0, "a little drift is inside the dead zone")
    }

    /// A fast swipe of `d` over 4 ticks from (200, 500): the swipe it fires (1 up, 2 right, 4 left).
    func flick(_ d: ThumbPoint) -> Int {
        var g = gesture()
        g.pointerDown(1, at: ThumbPoint(200, 500))
        _ = g.sample(); _ = g.sample()
        var seen = 0
        for i in 1...4 {
            g.pointerMove(1, to: ThumbPoint(200 + d.x * Double(i) / 4, 500 + d.y * Double(i) / 4))
            let s = g.sample().swipe; if s != 0 && seen == 0 { seen = s }
        }
        for _ in 0..<15 { let s = g.sample().swipe; if s != 0 && seen == 0 { seen = s } }
        return seen
    }

    func testFlicksAreReadOnTheScreensAxesAsBefore() {
        XCTAssertEqual(flick(ThumbPoint(0, -170)), 1, "a fast swipe up is an air")
        XCTAssertEqual(flick(ThumbPoint(170, 0)), 2, "a fast swipe right is a turn")
        XCTAssertEqual(flick(ThumbPoint(-170, 0)), 4, "a fast swipe left is a carve")
    }

    func testTheBehindViewKeepsItsThumb() {
        var g = ThumbGesture(tuning: content.free.input)
        g.pointerDown(1, at: ThumbPoint(200, 500)); _ = g.sample()
        for i in 1...20 { g.pointerMove(1, to: ThumbPoint(200, 500 - 3 * Double(i))); _ = g.sample() }
        XCTAssertEqual(g.sample().steer ?? 0, 0, "without the diagonal, up does not steer")
    }
}
