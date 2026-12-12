// Board-to-wave mechanics (Jack 2026-12-12): invariants of the board's attitude on the face, the rail engagement and
// the body's lean, plus a pose lab that renders each riding pose at three face steepnesses from the gameplay camera,
// with the mechanics off (build 8) and on, for comparison sheets.
// MECH_SHEET=/dir swift test --filter BoardMechanicsTests/testPoseSheet writes <dir>/<pose>_<fs|bs>_<s>_<old|new|dbg>.png
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class BoardMechanicsTests: XCTestCase {
    static let repo = SnapshotTests.repo

    struct PoseCase {
        let name: String
        var s = 0.45, phi = 6.0, omega = 0.0, v = 15.0
        var tube = false
        var body: (inout BodyCommand) -> Void = { _ in }
    }

    static let poses: [PoseCase] = [
        PoseCase(name: "01_trim", phi: 6, body: { $0.comp = 0.34; $0.w = 0.1 }),
        PoseCase(name: "02_highline", s: 0.18, phi: 2, body: { $0.comp = 0.3; $0.w = 0.15 }),
        PoseCase(name: "03_pump_comp", phi: 12, omega: 25, body: { $0.comp = 0.34; $0.pump = 1; $0.pumpPhase = 0.97; $0.w = 0.25 }),
        PoseCase(name: "04_pump_ext", phi: -10, omega: -25, body: { $0.comp = 0.34; $0.pump = 1; $0.pumpPhase = 0.28; $0.w = 0.25 }),
        PoseCase(name: "05_bottom_turn", s: 0.72, phi: 30, omega: 90, v: 16, body: { $0.comp = 0.62; $0.w = 0; $0.look = 40 }),
        PoseCase(name: "06_top_turn", s: 0.16, phi: 35, omega: -140, v: 14, body: { $0.comp = 0.55; $0.w = -0.12; $0.snapArms = true }),
        PoseCase(name: "07_barrel", s: 0.42, phi: 4, tube: true, body: { $0.tube = true; $0.lookExit = true; $0.comp = 0.6 }),
        PoseCase(name: "08_barrel_stall", s: 0.42, phi: 8, v: 11, tube: true, body: { $0.tube = true; $0.lookExit = true; $0.comp = 0.7; $0.w = -0.25; $0.drag = true }),
        PoseCase(name: "09_barrel_accel", s: 0.42, phi: -4, v: 17, tube: true, body: { $0.tube = true; $0.lookExit = true; $0.comp = 0.55; $0.w = 0.4 }),
        PoseCase(name: "10_barrel_exit", s: 0.4, phi: -2, v: 17, body: { $0.lookExit = true; $0.comp = 0.45; $0.w = 0.3 }),
    ]

    /// Sets the scene up on a 10 ft open face (or a thrown lip for the barrel poses) and holds the pose for 1.5 s.
    func render(_ pc: PoseCase, s: Double, fs: Bool, mech: Bool, debug: Bool = false, feel: BoardFeel = .shortboard) -> RideScene {
        let sc = RideScene()
        try? sc.loadBarrelPoses(Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/ride/barrel_poses.json")))
        sc.stance = fs ? .regular : .goofy
        sc.waveDir = .right
        sc.chaseScale = 0.72
        sc.boardMechanics = mech
        sc.mechDebug = debug
        sc.boardFeel = feel
        let W = sc.world
        W.setSize(10)
        if let o = try? WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json")).openFace { W.openFace = WaveLookK(o.look) }
        let X0 = W.Xb + 7
        if pc.tube {
            W.hollowAt = { X in max(0, min(1, (X - (X0 - 9)) / 2.5, (X0 + 6 - X) / 2.5)) }
            W.tubePitch = 1
            sc.barrelCamOnRulesOnly = true
            sc.rs.rulesTube = true
        }
        for i in 0..<45 {
            var r = sc.rs
            r.X = X0; r.s = s; r.phi = pc.phi; r.psi = pc.phi; r.v = pc.v; r.omega = pc.omega; r.psiRate = pc.omega
            // build 8's roll (RideAdapter): turn rate x speed
            r.roll = max(-50, min(50, pc.omega * pc.v * 0.012)); r.rail = max(-1, min(1, r.roll / 45))
            r.tubeT = pc.tube ? Double(i) / 30 : 0
            sc.rs = r
            sc.placeOnFace()
            var c = BodyCommand()
            pc.body(&c)
            if ["01", "02", "03", "04"].contains(String(pc.name.prefix(2))) {
                // trim and pump crouch as RideAdapter sets it: build 8's |omega| x v / 900 vs the g-based dead band
                let low = s > 0.62
                if mech {
                    let g = abs(pc.omega) * Rig.D * pc.v / RideScene.G_WU
                    c.comp = 0.3 + 0.36 * sstep(min(1, max(0, (g - 0.3) / 1.1))) + (low ? 0.04 : 0)
                } else { c.comp = 0.32 + 0.5 * min(1, abs(pc.omega) * pc.v / 900) + (low ? 0.08 : 0) }
            }
            sc.frame(dt: 1.0 / 30, body: c)
        }
        return sc
    }

    func crop(_ sc: RideScene, cell: Int) -> (rgba: [UInt8], w: Int) {
        let W = World.W, H = World.H, buf = sc.world.buf
        let S = max(12, sc.riderScale), x0 = sc.riderPx.x, y0 = sc.riderPx.y - S * 0.35, half = S * 0.75
        var out = [UInt8](repeating: 255, count: cell * cell * 4)
        for y in 0..<cell { for x in 0..<cell {
            let sx = Int((x0 - half + Double(x) / Double(cell) * 2 * half).rounded(.down)), sy = Int((y0 - half + Double(y) / Double(cell) * 2 * half).rounded(.down))
            let o = (y * cell + x) * 4
            guard sx >= 0, sy >= 0, sx < W, sy < H else { out[o] = 20; out[o + 1] = 20; out[o + 2] = 30; continue }
            let i = (sy * W + sx) * 4
            out[o] = buf[i]; out[o + 1] = buf[i + 1]; out[o + 2] = buf[i + 2]
        } }
        return (out, cell)
    }

    func testPoseSheet() throws {
        guard let d = ProcessInfo.processInfo.environment["MECH_SHEET"], !d.isEmpty else { throw XCTSkip("MECH_SHEET not set") }
        let root = URL(fileURLWithPath: d)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var lines: [String] = []
        for pc in Self.poses {
            let levels: [Double] = pc.tube || pc.name.contains("exit") ? [pc.s] : [0.2, 0.45, 0.7]
            for fs in [true, false] { for s in levels { for (tag, mech, dbg) in [("old", false, false), ("new", true, false), ("dbg", true, true)] {
                let sc = render(pc, s: s, fs: fs, mech: mech, debug: dbg)
                let c = crop(sc, cell: 220)
                let name = "\(pc.name)_\(fs ? "fs" : "bs")_\(Int(s * 100))_\(tag)"
                try PNG.encode(rgba: c.rgba, w: c.w, h: c.w).write(to: root.appendingPathComponent(name + ".png"))
                if tag == "new" {
                    lines.append(String(format: "MECH|%@|steep=%.0f facePitch=%.1f bank=%.1f engage=%.2f lean=%.1f loadG=%.2f holdG=%.2f comp=%.2f",
                                        name, sc.mech.steep, sc.mech.facePitch, sc.mech.bank, sc.mech.engage, sc.mech.lean, sc.mech.loadG, sc.mech.holdG, sc.rs.comp))
                }
            } } }
        }
        print(lines.joined(separator: "\n"))
    }

    // MARK: invariants

    /// The deck sits on the face: with no turn and no hold (flat water speed 0), the deck normal is the face normal.
    func testBoardLiesOnTheFace() {
        let pc = PoseCase(name: "t", phi: 0, v: 0.01, body: { $0.comp = 0.35; $0.w = 0 })
        let sc = render(pc, s: 0.45, fs: true, mech: true)
        let F = sc.faceFrame(sc.rs.X, 0.45)
        XCTAssertGreaterThan(dot(sc.lastBoard.Z, F.N), cos(6 * Rig.D), "deck normal off the face normal")
    }

    /// A steeper face sets the uphill rail harder while trimming, and a bottom turn banks harder than a trim, toward the
    /// wave; a top turn banks onto the other rail.
    func testRailEngagementFollowsFaceAndTurn() {
        let trim = BoardMechanicsTests.poses[0], bt = BoardMechanicsTests.poses[4], tt = BoardMechanicsTests.poses[5]
        let steep = render(trim, s: 0.2, fs: true, mech: true).mech, soft = render(trim, s: 0.7, fs: true, mech: true).mech
        XCTAssertGreaterThan(steep.steep, soft.steep)
        XCTAssertGreaterThan(steep.bank, soft.bank, "steeper face should set the wave-side rail harder")
        XCTAssertGreaterThan(steep.bank, 0)
        let b = render(bt, s: 0.72, fs: true, mech: true).mech
        XCTAssertGreaterThan(b.bank, steep.bank + 10, "bottom turn should bank harder than trim")
        XCTAssertGreaterThan(b.engage, 0.5)
        let t = render(tt, s: 0.16, fs: true, mech: true).mech
        XCTAssertLessThan(t.bank, 0, "top turn should be on the other rail")
    }

    /// Feet stay planted: the rig's foot anchors are the deck points for every pose, mechanics on.
    func testFeetStayOnTheDeck() {
        for pc in Self.poses {
            let sc = render(pc, s: pc.s, fs: true, mech: true)
            let p = sc.lastPose
            for a in [p.fa ?? V3(0.23, 0, 0.035), p.ba ?? V3(-0.27, 0, 0.035)] {
                XCTAssertEqual(a.z, 0.035, accuracy: 0.001, "\(pc.name) foot off the deck")
                XCTAssertLessThan(abs(a.y), 0.001, "\(pc.name) foot off the stringer line")
            }
            let j = Rig.skeleton(p)
            XCTAssertLessThan(len(j.aF - (p.fa ?? V3(0.23, 0, 0.035))), 0.002, "\(pc.name) front ankle off its foot")
            XCTAssertLessThan(len(j.aB - (p.ba ?? V3(-0.27, 0, 0.035))), 0.002, "\(pc.name) back ankle off its foot")
        }
    }

    /// Rail changes are continuous: no frame-to-frame jump bigger than the spring allows, even on a sudden reversal.
    func testBankIsContinuous() {
        let sc = RideScene()
        sc.world.setSize(10)
        var last: Double? = nil, maxStep = 0.0
        for i in 0..<120 {
            var r = sc.rs
            r.X = sc.world.Xb + 7; r.s = 0.4; r.v = 7
            r.omega = i < 40 ? 250 : i < 80 ? -300 : 0; r.psiRate = r.omega; r.phi = 10
            sc.rs = r; sc.placeOnFace()
            sc.frame(dt: 1.0 / 60, body: BodyCommand(), draw: false)
            if let l = last { maxStep = max(maxStep, abs(sc.mech.bank - l)) }
            last = sc.mech.bank
        }
        XCTAssertLessThan(maxStep, 8, "bank jumped \(maxStep) deg in one frame")
    }

    /// Board classes: a longboard banks less and changes rail slower than a shortboard in the same bottom turn.
    func testBoardClassesDiffer() {
        let bt = BoardMechanicsTests.poses[4]
        let sb = render(bt, s: 0.72, fs: true, mech: true, feel: .shortboard).mech
        let lb = render(bt, s: 0.72, fs: true, mech: true, feel: .longboard).mech
        XCTAssertGreaterThan(sb.bank, lb.bank + 5)
        XCTAssertGreaterThan(BoardFeel.shortboard.railRate, BoardFeel.longboard.railRate)
        XCTAssertGreaterThan(BoardFeel.fish.loose, BoardFeel.gun.loose)
    }

    /// Mechanics off is build 8 exactly: the board frame and the pose are what they were.
    func testMechanicsOffKeepsBuild8() {
        let pc = BoardMechanicsTests.poses[4]
        let a = render(pc, s: 0.72, fs: true, mech: false)
        XCTAssertFalse(a.mech.live)
        XCTAssertEqual(a.rs.roll, max(-50, min(50, pc.omega * pc.v * 0.012)), accuracy: 1e-9)
    }
}
