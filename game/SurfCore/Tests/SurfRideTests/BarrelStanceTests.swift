import XCTest
@testable import SurfRide

/// The barrel stances from the art workstream's data (snapshot in tests/fixtures/ride/barrel_poses.json; the live file
/// is art/production/anim/barrel_poses.json and is checked against the snapshot when present).
final class BarrelStanceTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()
    static func poses() throws -> Data { try Data(contentsOf: repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")) }

    func testDataDecodes() throws {
        let p = try BarrelPoses.load(Self.poses())
        XCTAssertEqual(p.phases, ["approach", "compress", "engage", "grab", "lean", "hold", "release", "extend", "exit"])
        for side in ["BS", "FS"] { for ph in p.phases { XCTAssertNotNil(p.sides[side]?[ph], "\(side) \(ph)") } }
        let live = Self.repo.appendingPathComponent("art/production/anim/barrel_poses.json")
        if let d = try? Data(contentsOf: live) { XCTAssertEqual(try BarrelPoses.load(d).version, p.version, "snapshot is stale") }
    }

    /// The covered spot under the lip (relative to the break point) whose room, in body heights, is nearest `want`.
    func findBarrel(_ sc: RideScene, want: Double) -> (rel: Double, s: Double, ratio: Double)? {
        var best: (Double, Double, Double)? = nil
        for i in 1...80 { for j in 1...39 {
            let rel = -Double(i) * 0.025 * sc.world.LP, s = Double(j) / 40
            sc.world.Xb = 0
            sc.world.newFrame()
            let t = sc.classify(sc.tubeSpace(rel, sc.faceFrame(rel, s).p))
            let r = t.clearance / RideScene.RIG_K
            if t.covered && t.depth > 0.4 && r < 5 && (best == nil || abs(r - want) < abs(best!.2 - want)) { best = (rel, s, r) }
        } }
        return best
    }

    struct Run { var phases: [BarrelPhase] = []; var hold: RigPose? = nil; var holdWeight = 0.0; var contact = false; var tight = 0.0 }

    /// Ride in from the shoulder (the lip catching up), sit in the barrel, ride out.
    func ride(goofy: Bool, want: Double, ft: Double = 12) throws -> Run {
        let sc = RideScene()
        try sc.loadBarrelPoses(Self.poses())
        sc.world.setSize(ft)
        sc.stance = goofy ? .goofy : .regular
        sc.waveDir = .right
        guard let spot = findBarrel(sc, want: want) else { XCTFail("no barrel spot"); return Run() }
        let dt = 1.0 / 30, PEEL = sc.world.PEEL
        var run = Run()
        var rel = spot.rel + 9, X = 50.0
        func step(_ du: Double) {
            rel += du * dt; X += (PEEL + du) * dt
            sc.world.Xb = X - rel
            sc.rs.X = X; sc.rs.s = spot.s; sc.rs.phi = 0; sc.rs.psi = 0; sc.rs.v = PEEL + du
            sc.placeOnFace()
            var c = BodyCommand(); c.tube = sc.ts.covered; c.lookExit = sc.ts.covered
            sc.frame(dt: dt, body: c)
            if run.phases.last != sc.barrelPhase { run.phases.append(sc.barrelPhase) }
            if sc.barrelPhase == .hold && run.hold == nil && sc.barrelWeight > 0.95 { run.hold = sc.lastPose; run.holdWeight = sc.barrelWeight; run.tight = sc.barrelTight }
            if sc.ts.lipContact { run.contact = true }
        }
        while rel > spot.rel { step(-4) }
        for _ in 0..<45 { step(0) }
        // The pose held at the chosen spot (the curling lip's chamber changes room along the way in, so the first
        // hold frame can be at a roomier place than the spot).
        if sc.barrelPhase == .hold && sc.barrelWeight > 0.95 { run.hold = sc.lastPose; run.holdWeight = sc.barrelWeight; run.tight = sc.barrelTight }
        while rel < spot.rel + 12 { step(5) }
        for _ in 0..<30 { step(0) }
        print("\(Int(ft)) ft \(goofy ? "goofy (BS)" : "regular (FS)") room \(String(format: "%.2f", spot.ratio)): \(run.phases.map(\.rawValue).joined(separator: " > ")) tight=\(String(format: "%.2f", run.tight)) contact=\(run.contact)")
        return run
    }

    func testBacksidePigDog() throws {
        let r = try ride(goofy: true, want: 0.75)
        for ph in [BarrelPhase.compress, .grab, .hold, .extend] { XCTAssertTrue(r.phases.contains(ph), "BS visits \(ph): \(r.phases)") }
        XCTAssertEqual(r.phases.last, .normal)
        let p = try XCTUnwrap(r.hold)
        XCTAssertLessThan(p.sp.y, -0.15, "back and shoulders lean across the board into the face (heel side)")
        XCTAssertLessThan(try XCTUnwrap(p.kb).z, 0, "rear knee drops toward the deck")
        XCTAssertLessThan(abs(p.hb.z - 0.06), 0.08, "trailing hand at the rail")
        XCTAssertGreaterThan(p.lk.x, 0.9, "eyes on the exit")
    }

    func testFrontsideChestToTheFace() throws {
        let r = try ride(goofy: false, want: 0.8)
        XCTAssertTrue(r.phases.contains(.hold), "\(r.phases)")
        XCTAssertFalse(r.phases.contains(.grab), "no rail grab frontside")
        let p = try XCTUnwrap(r.hold)
        XCTAssertGreaterThan(p.sp.y, 0.1, "chest folds toward the face (toe side)")
        XCTAssertGreaterThan(p.lk.x, 0.9)
    }

    func testTightBarrelCompressesDeeperThanOpen() throws {
        let tight = try ride(goofy: true, want: 0.68)   // curling lip: 0.62 now sits on the lip-contact edge on the way in
        let open = try ride(goofy: true, want: 1.0)
        let pt = try XCTUnwrap(tight.hold), po = try XCTUnwrap(open.hold)
        XCTAssertGreaterThan(tight.tight, open.tight)
        XCTAssertLessThan(pt.P.z, po.P.z, "hips lower in the tight barrel")
    }

    func testNoRoomIsLipContactNotAShrunkRider() throws {
        let r = try ride(goofy: true, want: 0.4, ft: 6)
        XCTAssertTrue(r.contact, "the lip lands on a surfer who cannot fit")
    }
}

extension BarrelStanceTests {
    /// The most room under the lip (body heights, at least 0.4 deep) for each break shape and wave size. Printed for
    /// the record: whether a crouched surfer fits is the wave's geometry, never a scaled rider.
    func testRoomByWaveShape() {
        let sc = RideScene()
        var lines: [String] = []
        for kind in BreakKind.allCases {
            sc.world.kind = kind
            var row = "\(kind.rawValue):"
            for ft in [4.6, 5.6, 6.0, 8.0, 12.0] {
                sc.world.setSize(ft)
                row += String(format: " %.1fft %.2f", ft, findBarrel(sc, want: 9)?.ratio ?? 0)
            }
            lines.append(row)
        }
        sc.world.hollowAt = { _ in 1 }
        for kind in BreakKind.allCases {
            sc.world.kind = kind
            var row = "\(kind.rawValue) hollow:"
            for ft in [4.6, 5.6, 6.0, 8.0, 12.0] {
                sc.world.setSize(ft)
                row += String(format: " %.1fft %.2f", ft, findBarrel(sc, want: 9)?.ratio ?? 0)
            }
            lines.append(row)
        }
        print("room under the lip (body heights; BS pig dog needs 0.58, FS 0.61):\n" + lines.joined(separator: "\n"))
    }
}
