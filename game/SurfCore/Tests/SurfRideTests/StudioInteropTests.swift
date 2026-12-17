// Studio interop (StudioClip.swift, tools/studio-interop/CONTRACT.md): three hand-keyed clips made on the Created Good
// studio rig (bottom turn, frontside snap, grab air) retarget onto the game rig with their shape intact, feet on the
// deck, stance conversion exact, timing and phases kept, and uncleared motion refused.
import XCTest
import Foundation
import SurfCore
@testable import SurfRide

final class StudioInteropTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()
    static let ids = ["cg_bottom_turn_fs", "cg_snap_fs", "cg_grab_air_fs"]
    func clip(_ id: String, goofy: Bool = false) throws -> StudioClip {
        try StudioClip.load(goofy ? Self.repo.appendingPathComponent("tests/fixtures/studio/\(id)_goofy.json")
                                  : Self.repo.appendingPathComponent("data/studio_clips/\(id).json"))
    }

    /// The retargeted pose, solved by the game rig, lands its joints where the studio rig had them (after the stance
    /// is normalised). Errors are in body heights (1 = the rider's height, ~1.78 m on the studio's cg_standard).
    func testRetargetKeepsTheShape() throws {
        for id in Self.ids {
            let c = try clip(id)
            XCTAssertEqual(c.frames.count, Int((c.seconds * Double(c.fps)).rounded()) + 1, "\(id): one frame per 1/fps")
            var sum = 0.0, n = 0.0, worst = 0.0, worstName = ""
            var perJoint: [String: Double] = [:]
            for i in c.frames.indices {
                let p = try c.rigPose(i), j = Rig.skeleton(p), s = try c.rigJoints(i)
                // contact: the rig's ankles reach the deck stance
                XCTAssertLessThan(len(j.aF - StudioClip.rigFeet.front), 0.002, "\(id) f\(i) front foot")
                XCTAssertLessThan(len(j.aB - StudioClip.rigFeet.back), 0.002, "\(id) f\(i) back foot")
                // compare in the pelvis frame (the rig re-seats the pelvis to match leg extension on its wider stance)
                let sP = (s["hipF"]! + s["hipB"]!) * 0.5
                let pairs: [(String, V3, V3)] = [
                    ("wristF", j.wF - j.P, s["wristF"]! - sP), ("wristB", j.wB - j.P, s["wristB"]! - sP),
                    ("elbowF", j.eF - j.P, s["elbowF"]! - sP), ("elbowB", j.eB - j.P, s["elbowB"]! - sP),
                    ("shoulderF", j.sF - j.P, s["shoulderF"]! - sP), ("shoulderB", j.sB - j.P, s["shoulderB"]! - sP),
                ]
                for (name, a, b) in pairs {
                    let e = len(a - b); sum += e; n += 1; perJoint[name, default: 0] += e / Double(c.frames.count)
                    if e > worst { worst = e; worstName = "\(name) f\(i)" }
                }
                // compression: each rig leg is as extended as the studio leg
                for (hip, ank, rh, ra) in [("hipF", "ankleF", j.hF, j.aF), ("hipB", "ankleB", j.hB, j.aB)] {
                    let studio = len(s[hip]! - s[ank]!) / 0.49, rig = len(rh - ra) / 0.49
                    XCTAssertEqual(rig, min(studio, 0.484 / 0.49), accuracy: 0.03, "\(id) f\(i) \(hip) extension")
                }
                // gaze and spine directions agree
                XCTAssertGreaterThan(dot(j.lk, s["lookDir"]!), 0.95, "\(id) f\(i) gaze")
            }
            let mean = sum / n
            print(String(format: "studio retarget %@: mean %.3f bh (%.0f mm), worst %.3f (%@); %@", id, mean, mean * 1780, worst, worstName,
                         perJoint.sorted { $0.key < $1.key }.map { String(format: "%@ %.3f", $0.key, $0.value) }.joined(separator: ", ")))
            XCTAssertLessThan(mean, 0.05, "\(id) mean joint error")
            XCTAssertLessThan(worst, 0.12, "\(id) worst joint error \(worstName)")
        }
    }

    /// Regular and goofy: the studio solves the same keys for a goofy rider (nose -X); converted, both are the same rig
    /// pose, because the rig works in stance space (front foot first) and mirrors at draw time.
    func testGoofyConvertsToTheSamePose() throws {
        for id in Self.ids {
            let r = try clip(id), g = try clip(id, goofy: true)
            XCTAssertEqual(g.stance, "goofy")
            for i in r.frames.indices {
                let a = try r.rigPose(i), b = try g.rigPose(i)
                XCTAssertLessThan(len(a.P - b.P), 0.004, "\(id) f\(i) pelvis")
                XCTAssertLessThan(len(a.hf - b.hf), 0.006, "\(id) f\(i) front hand")
                XCTAssertLessThan(len(a.hb - b.hb), 0.006, "\(id) f\(i) back hand")
                XCTAssertEqual(a.sw, b.sw, accuracy: 1, "\(id) f\(i) shoulders")
            }
        }
    }

    /// The clips play as ordinary Surf Style moves: loaded through the library, keyed over the clip's own time, phases
    /// in order and covering the clip, frontside and backside, both feet planted all the way.
    func testClipsPlayAsMoves() throws {
        let lib = try StyleLibrary.load(Self.repo.appendingPathComponent("data/surf_style.json"))
        for (mid, cid) in [("studio_bottom_turn", "cg_bottom_turn_fs"), ("studio_snap_fs", "cg_snap_fs"), ("studio_grab_air", "cg_grab_air_fs")] {
            let m = try XCTUnwrap(lib.move(mid)), c = try clip(cid)
            XCTAssertFalse(m.keys.isEmpty); XCTAssertFalse(m.isDefault)
            XCTAssertEqual(m.seconds, c.seconds)
            XCTAssertEqual(m.keys.first?.u, 0); XCTAssertEqual(m.keys.last?.u ?? 0, 1, accuracy: 1e-9)
            XCTAssertEqual(c.phases.first?.start, 0); XCTAssertEqual(c.phases.last?.end, 1)
            for (a, b) in zip(c.phases, c.phases.dropFirst()) { XCTAssertEqual(a.end, b.start, "\(cid) phases are contiguous") }
            for fs in m.slot == .topTurnFS ? [true] : [true, false] {
                var pv = StylePreview(); pv.frontside = fs
                for i in 0..<30 {
                    let p = pv.pose(m.slot, m, t: Double(i) * m.seconds / 30).0, j = Rig.skeleton(p)
                    XCTAssertLessThan(len(j.aF - (p.fa ?? StudioClip.rigFeet.front)), 0.002)
                    XCTAssertLessThan(len(j.aB - (p.ba ?? StudioClip.rigFeet.back)), 0.002)
                }
            }
        }
    }

    /// Motion reconstructed from footage stays in the studio: the game refuses a clip without a game clearance.
    func testUnclearedMotionIsRefused() throws {
        let url = Self.repo.appendingPathComponent("data/studio_clips/cg_snap_fs.json")
        var j = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        j["provenance"] = ["type": "footage_reconstruction", "source": "src-0001", "rightsRecord": NSNull(), "clearedFor": ["editorial"]]
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("uncleared.json")
        try JSONSerialization.data(withJSONObject: j).write(to: tmp)
        XCTAssertThrowsError(try StudioClip.load(tmp)) { XCTAssertEqual($0 as? StudioClip.ClipError, .notCleared("cg_snap_fs")) }
    }
}
