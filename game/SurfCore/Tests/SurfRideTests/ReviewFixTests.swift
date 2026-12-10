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
    /// it stays drawn past the old 0.55 s cut and goes under the water before it disappears. High on the face (over the
    /// top) and lower down (lip / foam).
    func testWipeoutAnimates() throws {
        for s0 in [0.2, 0.6] {
            let sc = Self.wipeScene(s: s0)
            let riding = sc.lastPose
            var maxThrow = 0.0, flailed = false, clipped = false, drawnLate = false
            let dt = 1.0 / 60
            var t = 0.0
            while t < 1.3 {
                t += dt
                sc.rs.wipe = t
                sc.placeOnFace()
                sc.frame(dt: dt, body: BodyCommand())
                maxThrow = max(maxThrow, (sc.wipeOff * sc.wipeOff).sum().squareRoot())
                if t > 0.2 && sc.lastPose.hf.z > 0.55 && sc.lastPose.hb.z > 0.55 { flailed = true }
                if sc.waterClipY != nil { clipped = true }
                if t > 0.7 && t < RideScene.wipeGone { drawnLate = true }
            }
            print("WIPEOUT| s \(s0): riding hands z \(String(format: "%.2f %.2f", riding.hf.z, riding.hb.z)) throw \(String(format: "%.2f", maxThrow)) flailed \(flailed) under \(clipped)")
            XCTAssertGreaterThan(maxThrow, 0.8, "s \(s0): thrown off the face point")
            XCTAssertTrue(flailed, "s \(s0): arms up, not the riding pose")
            XCTAssertTrue(clipped, "s \(s0): goes under the water")
            XCTAssertTrue(drawnLate, "s \(s0): still drawn after 0.7 s")
        }
    }

    /// A rider on a 6 ft face, settled for half a second, about to fall.
    static func wipeScene(s: Double) -> RideScene {
        let sc = RideScene()
        sc.world.setSize(6); sc.world.Xb = 0
        sc.rs.X = 3; sc.rs.s = s; sc.rs.psi = 4; sc.rs.phi = 4; sc.rs.v = sc.world.PEEL
        sc.placeOnFace()
        for _ in 0..<30 { sc.frame(dt: 1.0 / 60, body: BodyCommand()) }
        return sc
    }
}
