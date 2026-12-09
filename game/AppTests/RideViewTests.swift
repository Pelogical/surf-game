import XCTest
import SpriteKit
import SurfCore
@testable import SurfExe

/// The approved look (RideView) on a recorded ride, and what it costs to draw. A simulator number from a Debug build
/// (SurfRide itself is compiled -O); it says nothing about a phone.
final class RideViewTests: XCTestCase {
    func testRideViewDrawCost() throws {
        let content = try GameContent(bundle: .main)
        let ride = try RecordedRides.all().first { $0.name == "cutback_carve" }!
        let session = try GameSession(content: content.riding(wave: ride.wave), options: ride.options)
        let view = RideView()
        var k = 0
        let t0 = CACurrentMediaTime()
        for _ in 0..<600 {
            _ = session.advance(1 / 60.0, input: { defer { k += 1 }; return k < ride.inputs.count ? ride.inputs[k] : FreeInput() })
            view.draw(session: session, dt: 1 / 60.0, goofy: false, right: true, size: CGSize(width: 390, height: 844))
        }
        let per = (CACurrentMediaTime() - t0) / 600
        print("RideView frame cost (simulator, rules included): \(String(format: "%.2f", per * 1000)) ms")
        XCTAssertLessThan(per, 0.05)
    }
}
