// Wearables on the code rig: each catalogue look draws, changes the rider's pixels, and never crashes on a colour
// the ramps don't know.
import XCTest
import Foundation
@testable import SurfRide

final class RiderLookTests: XCTestCase {
    static let repo = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../..").standardized

    func pixels(_ look: RigLook) -> [UInt8] {
        let sc = RideScene()
        sc.world.setSize(6); sc.world.Xb = 0
        sc.rs.X = 3; sc.rs.s = 0.4; sc.rs.psi = 4; sc.rs.phi = 4; sc.rs.v = sc.world.PEEL
        sc.look = look
        sc.placeOnFace()
        for _ in 0..<20 { sc.frame(dt: 1.0 / 60, body: BodyCommand()) }
        return sc.world.buf
    }

    func testEveryCatalogueLookDraws() throws {
        guard let data = try? Data(contentsOf: Self.repo.appendingPathComponent("data/collection.json")) else { throw XCTSkip("no collection.json") }
        let d = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        let items = (d["cosmetics"] as! [[String: Any]]).filter { ["water_bottom", "water_full", "water_top", "head"].contains($0["slot"] as? String ?? "") }
        XCTAssertGreaterThan(items.count, 50)
        let base = pixels(RigLook.wearing([], hair: nil, hairCol: nil, skin: nil))
        var changed = 0
        for it in items {
            let look = (it["look"] as? [String: Any] ?? [:]).compactMapValues { $0 as? String }
            let l = RigLook.wearing([look], hair: nil, hairCol: nil, skin: nil)
            if pixels(l) != base { changed += 1 }
        }
        // Nearly every wearable shows (a few share the base colours).
        XCTAssertGreaterThan(changed, items.count * 8 / 10, "\(changed) of \(items.count)")
    }

    func testWetsuitReplacesShortsAndTop() {
        let l = RigLook.wearing([["shorts": "short", "shortsCol": "red"], ["top": "rash", "topCol": "sky"], ["suit": "full", "suitCol": "black"]],
                                hair: "dreads", hairCol: "hairPink", skin: "skinDeep")
        XCTAssertEqual(l.suit, "full"); XCTAssertNil(l.shorts); XCTAssertNil(l.top)
        XCTAssertEqual(l.hair, "mop"); XCTAssertEqual(l.hairCol, "hairPink"); XCTAssertEqual(l.skin, "skinDeep")
        XCTAssertEqual(Rig.color(.hair, 1, RigLook.wearing([], hair: nil, hairCol: "nope", skin: nil)), Rig.color(.suit, 1, RigLook()))
    }

    func testLegendaryColoursCycle() {
        let band = RigLook.wearing([["head": "band", "hatCol": "lava"]], hair: nil, hairCol: nil, skin: nil)
        let a = Rig.cycling(.hat, 0, band, step: 0), b = Rig.cycling(.hat, 0, band, step: 1)
        XCTAssertNotNil(a); XCTAssertNotEqual(a, b)
        XCTAssertEqual(Rig.cycling(.hat, 1, band, step: 3), Rig.cycling(.hat, 0, band, step: 0))
        XCTAssertNil(Rig.cycling(.shorts, 0, band, step: 2))
    }
}
