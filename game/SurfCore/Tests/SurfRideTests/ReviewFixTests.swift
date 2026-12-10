// Integrated review at rc 3d3befb (game feel): the barrel exit camera must never end up inside the water, and a fall
// plays a wipeout (thrown, tumbling, flailing, then under) instead of the riding pose vanishing after 0.55 s.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class ReviewFixTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    struct Frame { let tick: Int; let inTube: Bool; let fell: Bool; let fallT: Double }

    /// Replays a recorded ride through the real rules into a RideScene (as SnapshotTests does) and calls back each frame.
    func replay(_ name: String, goofy: Bool, _ each: (RideScene, Frame) -> Void) throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
        let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(waveLife: false))
        let sc = RideScene()
        try sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
        sc.stance = goofy ? .goofy : .regular
        var ad = RideAdapter()
        var fallT = 0.0
        for (t, rec) in (fx["inputs"] as! [[Any]]).enumerated() {
            let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
            if sim.st.mode != .done { _ = sim.step(inp) } else { fallT += 1.0 / 60 }
            if t % 2 == 1 {
                let fell = sim.st.mode == .done && sim.outcome != "completed"
                ad.apply(sim.st, waveHeightMm: wave.heightMm, inBarrel: sim.st.inTube != 0, barrelAhead: sim.hollowAhead() != nil,
                         fell: fell, fallT: fallT, barrelSpanMm: sim.barrelLength > 0 ? (0, unitsToMm(sim.barrelLength) + 3000) : sim.hollowAhead().map { (unitsToMm($0.distance), unitsToMm($0.distance) + 30000) },
                         to: sc, dt: 2.0 / 60)
                sc.frame(dt: 2.0 / 60, body: ad.body)
                each(sc, Frame(tick: t, inTube: sim.st.inTube != 0, fell: fell, fallT: fallT))
            }
            if fallT > 1.5 { break }
        }
    }

    /// Through the barrel and out (both stances): the camera is never below the water outside the open hollow, and for
    /// the second after the exit the rider stays on screen.
    func testBarrelExitCameraStaysOutOfTheWater() throws {
        for (name, goofy) in [("barrel_clean", true), ("barrel_clean", false), ("barrel_newport", false), ("barrel_newport", true)] {
            var wasIn = false, exitT: Int? = nil, checked = 0, offScreen = 0, lifts = 0
            try replay(name, goofy: goofy) { sc, f in
                if f.inTube { wasIn = true; exitT = nil }
                if wasIn && !f.inTube && exitT == nil { exitT = f.tick }
                lifts = sc.camLifted
                let p = sc.camS.p
                if !sc.inHollow(p, 0) {
                    XCTAssertGreaterThanOrEqual(p.y, sc.waterTop(p.x, p.z) - 1e-6, "\(name) \(goofy ? "goofy" : "regular") tick \(f.tick): camera in the water")
                }
                if let e = exitT, f.tick - e <= 60, !f.fell {
                    checked += 1
                    let r = sc.riderPx
                    if r.x < 0 || r.y < 0 || r.x >= Double(World.W) || r.y >= Double(World.H) { offScreen += 1 }
                }
            }
            print("EXITCAM| \(name) \(goofy ? "goofy" : "regular"): barrel \(wasIn) exit frames \(checked) rider off screen \(offScreen) camera lifts \(lifts)")
            if wasIn { XCTAssertEqual(offScreen, 0, "\(name): rider lost on the way out") }
        }
    }

    /// A fall plays a wipeout: the body leaves the riding pose (arms thrown up), the rig is thrown off the face point,
    /// it stays drawn past the old 0.55 s cut and goes under the water before it disappears.
    func testWipeoutAnimates() throws {
        for name in ["barrel_fall_high", "barrel_fall_foam"] {
            var riding: RigPose? = nil, maxThrow = 0.0, flailed = false, clipped = false, drawnLate = false
            try replay(name, goofy: false) { sc, f in
                if !f.fell { riding = sc.lastPose; return }
                maxThrow = max(maxThrow, (sc.wipeOff * sc.wipeOff).sum().squareRoot())
                if f.fallT > 0.2 && sc.lastPose.hf.z > 0.55 && sc.lastPose.hb.z > 0.55 { flailed = true }
                if sc.waterClipY != nil { clipped = true }
                if f.fallT > 0.7 && f.fallT < RideScene.wipeGone { drawnLate = true }
            }
            print("WIPEOUT| \(name): throw \(String(format: "%.2f", maxThrow)) flailed \(flailed) under \(clipped)")
            XCTAssertNotNil(riding)
            XCTAssertGreaterThan(maxThrow, 0.8, "\(name): thrown off the face point")
            XCTAssertTrue(flailed, "\(name): arms up, not the riding pose")
            XCTAssertTrue(clipped, "\(name): goes under the water")
            XCTAssertTrue(drawnLate, "\(name): still drawn after 0.7 s")
        }
    }
}
