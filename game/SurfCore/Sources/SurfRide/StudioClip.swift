// Studio interop (owner brief 2026-12-10, section 5): motion from the Created Good studio rig (Pelogical/surfexe-media,
// render/blender cg_mannequin + cg_pose) arrives as surfstyle-clip/1 files (tools/studio-interop/CONTRACT.md) and is
// retargeted here onto the game's code rig, then played as an ordinary Surf Style move. Nothing about the renderer or
// the animation architecture changes: a clip becomes keys.
//
// Retarget, per frame:
//   space   studio rider space (metres, +Z up, nose +X regular / -X goofy, rider faces -Y)
//           -> rig stance space (body heights, x nose, y toes, z up): x * nose sign, -y, z; scaled so the studio leg
//           (thigh + calf) is the rig's 0.49; translated so the ankles' midpoint sits on the rig's feet midpoint.
//   front   the foot nearer the nose (regular: left; goofy: right), so goofy clips land on the same rig pose.
//   joints  pelvis = midpoint of the hip joints, hip yaw from the hip line; knees -> IK pole hints; shoulder centre ->
//           spine direction, shoulder line -> shoulder yaw and tilt; wrists -> hand targets; head forward -> gaze.
//   feet    the rig keeps its own deck stance (fa/ba); the clip's stance width is normalised away.
//   board   reference only: the rules own the board's attitude and travel (no root motion).
import Foundation

public struct StudioClip: Decodable {
    public struct Frame: Decodable {
        public let t: Double
        public let joints: [String: [Double]]
        public let headForward: [Double]
    }
    public struct Skeleton: Decodable { public let source: String; public let heightM: Double; public let lengths: [String: Double] }
    public struct Phase: Decodable { public let name: String; public let start: Double; public let end: Double }
    public struct Provenance: Decodable { public let type: String; public let rightsRecord: String?; public let clearedFor: [String] }
    public struct Maneuver: Decodable { public let family: String; public let side: String }

    public let format: String, id: String, stance: String
    public let fps: Int, seconds: Double
    public let maneuver: Maneuver
    public let skeleton: Skeleton
    public let phases: [Phase]
    public let frames: [Frame]
    public let provenance: Provenance

    public enum ClipError: Error, Equatable { case format(String), notCleared(String), missingJoint(String) }

    public static func load(_ url: URL) throws -> StudioClip {
        let c = try JSONDecoder().decode(StudioClip.self, from: Data(contentsOf: url))
        guard c.format == "surfstyle-clip/1" else { throw ClipError.format(c.format) }
        // Only original or licensed motion may reach the (public) game: footage-derived motion stays in the studio.
        let ok = c.provenance.type == "hand_keyed_original" || c.provenance.type == "captured_original"
            || (c.provenance.type == "licensed" && c.provenance.rightsRecord != nil)
        guard ok && c.provenance.clearedFor.contains("game") else { throw ClipError.notCleared(c.id) }
        return c
    }

    public static let rigFeet = (front: V3(0.23, 0, 0.035), back: V3(-0.27, 0, 0.035))

    var scale: Double {
        let leg = ((skeleton.lengths["thigh_l"] ?? 0.43) + (skeleton.lengths["calf_l"] ?? 0.42))
        return 0.49 / leg
    }
    var front: String { stance == "goofy" ? "r" : "l" }
    var back: String { stance == "goofy" ? "l" : "r" }

    /// The clip's joints for frame i in rig stance space (feet midpoint on the rig's).
    public func rigJoints(_ i: Int) throws -> [String: V3] {
        let f = frames[i], k = scale, nx: Double = stance == "goofy" ? -1 : 1
        func raw(_ n: String) throws -> V3 {
            guard let a = f.joints[n], a.count == 3 else { throw ClipError.missingJoint(n) }
            return V3(a[0] * nx * k, -a[1] * k, a[2] * k)
        }
        let aF = try raw("foot_" + front), aB = try raw("foot_" + back)
        let T = (StudioClip.rigFeet.front + StudioClip.rigFeet.back) * 0.5 - (aF + aB) * 0.5
        var out: [String: V3] = [:]
        for side in ["l", "r"] {
            let tag = side == front ? "F" : "B"
            for (n, short) in [("thigh_", "hip"), ("calf_", "knee"), ("foot_", "ankle"), ("upperarm_", "shoulder"), ("lowerarm_", "elbow"), ("hand_", "wrist")] {
                out[short + tag] = try raw(n + side) + T
            }
        }
        for n in ["pelvis", "neck_01", "head", "head_top"] { out[n] = try raw(n) + T }
        let hf = f.headForward
        out["lookDir"] = norm(V3(hf[0] * nx, -hf[1], hf[2]))
        return out
    }

    /// The rig pose that matches frame i.
    public func rigPose(_ i: Int) throws -> RigPose {
        let j = try rigJoints(i)
        let hF = j["hipF"]!, hB = j["hipB"]!, P = (hF + hB) * 0.5
        var p = RigPose()
        p.hy = atan2(hF.y - hB.y, hF.x - hB.x) / Rig.D
        p.P = StudioClip.matchExtension(P, hyDeg: p.hy, extF: len(hF - j["ankleF"]!) / 0.49, extB: len(hB - j["ankleB"]!) / 0.49)
        // the upper body rides on the pelvis: shoulders, hands and gaze move with it
        let dP = p.P - P
        let sF = j["shoulderF"]! + dP, sB = j["shoulderB"]! + dP, sc = (sF + sB) * 0.5
        p.sp = norm(sc - p.P)
        let sA = norm(sF - sB)
        p.sw = atan2(sA.y, sA.x) / Rig.D
        p.st = max(-0.3, min(0.3, sA.z / max(0.2, (sA.x * sA.x + sA.y * sA.y).squareRoot())))
        p.hf = j["wristF"]! + dP; p.hb = j["wristB"]! + dP
        p.lk = j["lookDir"]!
        p.fa = StudioClip.rigFeet.front; p.ba = StudioClip.rigFeet.back
        func pole(_ hip: V3, _ knee: V3, _ ankle: V3) -> V3 { norm(knee - (hip + ankle) * 0.5) }
        p.kf = pole(hF, j["kneeF"]!, j["ankleF"]!)   // pole directions are kept as authored
        p.kb = pole(hB, j["kneeB"]!, j["ankleB"]!)
        return p
    }

    /// Compression is the silhouette: the studio's stance is narrower than the rig's deck stance, so rather than copy
    /// the pelvis height (which would fold the rig's wider legs far deeper), the pelvis is raised or lowered until each
    /// rig leg is as extended (hip-to-ankle over leg length) as the studio's.
    static func matchExtension(_ P0: V3, hyDeg: Double, extF: Double, extB: Double) -> V3 {
        let hy = hyDeg * Rig.D, hA = V3(cos(hy), sin(hy), 0)
        var zs: [Double] = []
        for (off, foot, e) in [(hA * 0.075, rigFeet.front, extF), (hA * -0.075, rigFeet.back, extB)] {
            let h = P0 + off, d = min(0.484, e * 0.49), dx = h.x - foot.x, dy = h.y - foot.y
            let horiz2 = dx * dx + dy * dy
            if d * d > horiz2 { zs.append(foot.z + (d * d - horiz2).squareRoot() - off.z) }
        }
        guard !zs.isEmpty else { return P0 }
        return V3(P0.x, P0.y, zs.reduce(0, +) / Double(zs.count))
    }

    /// Surf Style keys (absolute targets) sampled every `step` frames: the clip plays as a move.
    public func styleKeys(step: Int = 2) throws -> [StyleKey] {
        var keys: [StyleKey] = []
        var idx = Array(stride(from: 0, to: frames.count, by: step))
        if idx.last != frames.count - 1 { idx.append(frames.count - 1) }
        for i in idx {
            let p = try rigPose(i)
            func a(_ v: V3) -> [Double] { [v.x, v.y, v.z] }
            var k = StyleKey(u: frames[i].t / seconds)
            k.hip = a(p.P); k.swDeg = p.sw; k.hyDeg = p.hy
            k.spine = a(p.sp); k.spineWeight = 1
            k.hf = a(p.hf - p.P); k.hfWeight = 1; k.hb = a(p.hb - p.P); k.hbWeight = 1
            k.kf = a(p.kf!); k.kfWeight = 1; k.kb = a(p.kb!); k.kbWeight = 1
            k.look = a(p.lk); k.lookWeight = 1
            keys.append(k)
        }
        return keys
    }
}
