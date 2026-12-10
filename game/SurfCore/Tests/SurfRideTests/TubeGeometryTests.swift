// Barrel overhaul (owner 2026-12-10), wave geometry: the drawn tube must agree with the rules' tube. Whenever the rules
// have the surfer in the tube, the drawn lip is over the rider with room for a crouched surfer under it, and the
// curling-lip chamber is never tighter than the build 5 roof it replaces.
import XCTest
import SurfCore
@testable import SurfRide

extension PlaytestFilmTests {
    func testDrawnTubeFitsRulesTube() throws {
        func n(_ r: [String: Any], _ k: String) -> Double { (r[k] as? Double) ?? Double(r[k] as? Int ?? 0) }
        let crouch = RideScene.RIG_K * 0.6
        for (wv, secs) in [("tube_lab", 10.0), ("newport-8@10", 30.0), ("newport-12@10", 30.0)] {
            for goofy in [true, false] {
                var minRoom: [Bool: Double] = [:]
                for curl in [false, true] {
                    World.curlLip = curl
                    defer { World.curlLip = true }
                    let name = "\(wv) \(goofy ? "bs" : "fs") curl=\(curl)"
                    let rows = try film(Scenario(name: name, wave: wv, goofy: goofy, right: false, options: FreeOptions(), seconds: secs, cam: true) { Self.barrelLine($0) }, into: nil)
                    let tube = rows.filter { n($0, "inTube") == 1 }
                    XCTAssertGreaterThan(tube.count, 10, "\(name): the line rider should get barrelled")
                    for r in tube where curl {
                        XCTAssertEqual(n(r, "covered"), 1, "\(name) f\(r["f"]!): rules tube, no drawn lip over the rider")
                        XCTAssertGreaterThan(n(r, "lipAbove"), crouch, "\(name) f\(r["f"]!): no room for a crouched surfer")
                    }
                    minRoom[curl] = tube.map { n($0, "lipAbove") }.min() ?? 0
                }
                XCTAssertGreaterThanOrEqual(minRoom[true]! + 0.05, minRoom[false]!, "\(wv) \(goofy ? "bs" : "fs"): chamber tighter than the old roof")
            }
        }
    }
}
