// Performance maneuver animation (Jack 2026-12-12, "Performance Surfing Animation Production Sprint").
//
// A maneuver clip is a keyframed body-and-board performance laid over the procedural riding pose (RideScene.buildPose)
// while the rules run a trick. The clips are data (art/production/anim/maneuvers.json), authored in the rig's stance
// space (x nose, y toes, z up off the deck, body heights; RigPose), one clip per maneuver and side (frontside /
// backside; regular / goofy come from the rig's toe-side sign, so the front foot never swaps). The rules' own clock
// drives the clip, never a timer of its own: the assisted turn's setup is the preparation, the swing (trT / trSwing)
// runs compression, initiation, peak and release, and the regather (trT - trSwing over trDur - trSwing) runs recovery
// and the return to normal surfing. So the clip is exactly as long as the rules' move, the regather lands after the
// whip, and the player never waits on an animation.
//
// Channels (all optional per key; offsets default to 0, targets blend by their weight):
//   hip [x,y,z]        offset added to the hips (P); z < 0 = lower centre of mass
//   spine [x,y,z]      target spine direction, blended by spineW (0..1)
//   sw, hy, st         shoulder yaw, hip yaw (degrees, added) and shoulder tilt (added): shoulders lead, hips follow
//   hf, hb [x,y,z]     front / back hand targets relative to the hips, blended by hfW / hbW
//   kf, kb [x,y,z]     knee bend-direction hints, blended by kfW / kbW (rear knee in = kb toward +x, down = -z)
//   look [x,y,z]       gaze target, blended by lookW
//   roll, pitch, yaw   extra board attitude (degrees) on top of the physics' banking: rail set, tail release, layback
//   spray              a key with spray fires a burst as the clip passes it ("fan" off the tail, "lip", "landing")
// Presentation only: nothing here writes the rules. Styles change amplitude and timing (variants), never mechanics.
import Foundation

/// What the body is performing this frame (set by RideAdapter from the rules, read by RideScene).
public struct ManeuverCue: Equatable {
    /// The move family the rules are running: "turn" (top turn / snap / layback), "carve", "cutback", "floater".
    public var kind: String
    /// The rules' animation id for top turns (data/free.json animations: check, snap, hack, gouge, massive) or "".
    public var anim: String
    public var tier: Int
    /// Clip time: -1..0 preparation (assisted setup), 0..1 the swing, 1..2 the regather.
    public var t: Double
    /// The turn's power 0..1 (speed, steepness, lip): scales amplitude a little and the spray.
    public var power: Double
    /// Set by RideScene: the clip it picked (for films and tests).
    public var clip: String = ""
    public var weight: Double = 0
    public init(kind: String, anim: String, tier: Int, t: Double, power: Double) {
        self.kind = kind; self.anim = anim; self.tier = tier; self.t = t; self.power = power
    }
}

public struct ManeuverLibrary: Decodable {
    public struct Key: Decodable {
        public var t: Double
        public var phase: String?
        public var hip: [Double]?
        public var spine: [Double]?, spineW: Double?
        public var sw: Double?, hy: Double?, st: Double?
        public var hf: [Double]?, hfW: Double?, hb: [Double]?, hbW: Double?
        public var kf: [Double]?, kfW: Double?, kb: [Double]?, kbW: Double?
        public var look: [Double]?, lookW: Double?
        public var roll: Double?, pitch: Double?, yaw: Double?
        public var spray: String?
    }
    public struct Trigger: Decodable {
        public var kind: String
        public var anims: [String]?
        public var minTier: Int?
        public var side: String
    }
    public struct Clip: Decodable {
        public var id: String
        public var name: String
        public var family: String
        public var side: String
        public var status: String
        public var trigger: Trigger
        public var keys: [Key]
    }
    /// A style's take on every clip: amplitude, extra compression, arm activity, board attitude, timing lag.
    public struct Variant: Decodable {
        public var amp: Double?, comp: Double?, arms: Double?, board: Double?, lag: Double?
    }
    public var version: Int
    public var clips: [Clip]
    public var variants: [String: Variant]
    /// Riding style id -> variant id (data/riding_styles.json styles are body expression only).
    public var styleVariant: [String: String]

    public static func load(_ data: Data) throws -> ManeuverLibrary {
        let lib = try JSONDecoder().decode(ManeuverLibrary.self, from: data)
        for c in lib.clips {
            precondition(!c.keys.isEmpty, "maneuver clip \(c.id) has no keys")
            for (a, b) in zip(c.keys, c.keys.dropFirst()) { precondition(a.t < b.t, "maneuver clip \(c.id): keys out of order at t=\(b.t)") }
        }
        return lib
    }

    /// The clip for this move on this side, the most specific trigger first (anims and tier beat a bare kind).
    public func clip(for cue: ManeuverCue, fs: Bool) -> Clip? {
        let side = fs ? "FS" : "BS"
        var best: (Clip, Int)? = nil
        for c in clips where c.trigger.kind == cue.kind && (c.trigger.side == side || c.trigger.side == "any") {
            if let a = c.trigger.anims, !a.contains(cue.anim) { continue }
            if let m = c.trigger.minTier, cue.tier < m { continue }
            let score = (c.trigger.anims != nil ? 4 : 0) + (c.trigger.minTier ?? 0) + (c.trigger.side == side ? 1 : 0)
            if best == nil || score > best!.1 { best = (c, score) }
        }
        return best?.0
    }
}

/// One sampled frame of a clip: every channel, ready to lay over a pose.
struct ManeuverSample {
    var hip = V3(0, 0, 0)
    var spine = V3(0, 0, 1), spineW = 0.0
    var sw = 0.0, hy = 0.0, st = 0.0
    var hf = V3(0, 0, 0), hfW = 0.0, hb = V3(0, 0, 0), hbW = 0.0
    var kf = V3(0, 0, 0), kfW = 0.0, kb = V3(0, 0, 0), kbW = 0.0
    var look = V3(1, 0, 0), lookW = 0.0
    var roll = 0.0, pitch = 0.0, yaw = 0.0
}

enum ManeuverSampler {
    /// Catmull-Rom through the keys that set a channel (clamped at the ends), so motion flows through the keys instead
    /// of stopping at each one. `get` returns nil where a key leaves the channel out.
    static func curve(_ keys: [ManeuverLibrary.Key], _ t: Double, _ def: Double, _ get: (ManeuverLibrary.Key) -> Double?) -> Double {
        let pts = keys.compactMap { k in get(k).map { (k.t, $0) } }
        if pts.isEmpty { return def }
        if t <= pts[0].0 { return pts[0].1 }
        if t >= pts[pts.count - 1].0 { return pts[pts.count - 1].1 }
        var i = 0
        while i < pts.count - 2 && t > pts[i + 1].0 { i += 1 }
        let (t1, p1) = pts[i], (t2, p2) = pts[i + 1]
        let p0 = i > 0 ? pts[i - 1].1 : p1, p3 = i + 2 < pts.count ? pts[i + 2].1 : p2
        let u = (t - t1) / max(1e-6, t2 - t1), u2 = u * u, u3 = u2 * u
        return 0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u2 + (-p0 + 3 * p1 - 3 * p2 + p3) * u3)
    }
    static func vec(_ keys: [ManeuverLibrary.Key], _ t: Double, _ def: V3, _ get: (ManeuverLibrary.Key) -> [Double]?) -> V3 {
        V3(curve(keys, t, def.x) { get($0).map { $0[0] } }, curve(keys, t, def.y) { get($0).map { $0[1] } },
           curve(keys, t, def.z) { get($0).map { $0.count > 2 ? $0[2] : 0 } })
    }
    /// A weight channel: 0 where no key sets it at either end of the clip, eased between keys that do.
    static func weight(_ keys: [ManeuverLibrary.Key], _ t: Double, _ get: (ManeuverLibrary.Key) -> Double?) -> Double {
        max(0, min(1, curve(keys, t, 0, get)))
    }

    static func sample(_ c: ManeuverLibrary.Clip, _ t: Double) -> ManeuverSample {
        let k = c.keys
        var s = ManeuverSample()
        s.hip = vec(k, t, V3(0, 0, 0)) { $0.hip }
        s.spine = norm(vec(k, t, V3(0, 0, 1)) { $0.spine }); s.spineW = weight(k, t) { $0.spineW }
        s.sw = curve(k, t, 0) { $0.sw }; s.hy = curve(k, t, 0) { $0.hy }; s.st = curve(k, t, 0) { $0.st }
        s.hf = vec(k, t, V3(0.3, 0.1, 0)) { $0.hf }; s.hfW = weight(k, t) { $0.hfW }
        s.hb = vec(k, t, V3(-0.3, 0.1, 0)) { $0.hb }; s.hbW = weight(k, t) { $0.hbW }
        s.kf = vec(k, t, V3(0.35, 1, 0.25)) { $0.kf }; s.kfW = weight(k, t) { $0.kfW }
        s.kb = vec(k, t, V3(-0.35, 1, 0.25)) { $0.kb }; s.kbW = weight(k, t) { $0.kbW }
        s.look = norm(vec(k, t, V3(1, 0, 0)) { $0.look }); s.lookW = weight(k, t) { $0.lookW }
        s.roll = curve(k, t, 0) { $0.roll }; s.pitch = curve(k, t, 0) { $0.pitch }; s.yaw = curve(k, t, 0) { $0.yaw }
        return s
    }
}

/// The running maneuver: which clip, how strongly it applies, and the spray marks already fired.
struct ManeuverPlayer {
    var lib: ManeuverLibrary? = nil
    var clip: ManeuverLibrary.Clip? = nil
    var lastT = -9.0
    /// Applied weight (eased in and out so a clip never pops on or off).
    var w = 0.0
    var sample = ManeuverSample()
    var variant = ManeuverLibrary.Variant()
    /// The last clip's sample, held while the weight eases out after the rules' move has ended.
    var fading = false

    /// A new ride: drop the clip in progress. The loaded library stays.
    mutating func resetPlayback() {
        clip = nil; lastT = -9; w = 0; sample = ManeuverSample(); fading = false
    }

    /// Advances to this frame's cue. Returns spray bursts to fire (kind, power).
    mutating func update(_ cue: ManeuverCue?, fs: Bool, style: String, dt: Double) -> [(String, Double)] {
        guard let lib else { w = 0; clip = nil; return [] }
        var fire: [(String, Double)] = []
        if let cue, let c = lib.clip(for: cue, fs: fs) {
            if clip?.id != c.id || cue.t < lastT - 0.5 { lastT = cue.t - 1e-6 }   // a new move: start the marks afresh
            clip = c; fading = false
            variant = lib.styleVariant[style].flatMap { lib.variants[$0] } ?? ManeuverLibrary.Variant()
            let t = cue.t - (variant.lag ?? 0)
            sample = ManeuverSampler.sample(c, t)
            for k in c.keys where k.spray != nil && k.t > lastT && k.t <= t { fire.append((k.spray!, 0.6 + 0.4 * cue.power)) }
            lastT = t
            // In over the first moments of the move (or the setup), out over the end of the regather.
            let wIn = min(1, (t - (c.keys.first!.t)) / 0.12 + 0.15), wOut = min(1, max(0, (c.keys.last!.t - t) / 0.3))
            let target = max(0, min(1, min(wIn, wOut)))
            w += (target - w) * min(1, dt * 30)
        } else {
            fading = clip != nil && w > 0.001
            w = max(0, w - dt * 6)
            if w <= 0.001 { clip = nil; w = 0 }
            lastT = -9
        }
        return fire
    }

    /// Lays the clip over a finished riding pose (after the smoothing, so the keys stay crisp).
    func apply(_ p: inout RigPose) {
        guard clip != nil, w > 0.001 else { return }
        let s = sample, amp = (variant.amp ?? 1) * w, arms = variant.arms ?? 1
        let dP = s.hip * amp + V3(0, 0, -(variant.comp ?? 0) * 0.27 * w)
        p.P = p.P + dP; p.hf = p.hf + dP; p.hb = p.hb + dP          // the arms ride with the hips
        p.sp = norm(mix3(p.sp, s.spine, min(1, s.spineW * amp)))
        p.sw += s.sw * amp; p.hy += s.hy * amp; p.st += s.st * amp
        p.hf = mix3(p.hf, p.P + s.hf, min(1, s.hfW * w * arms))
        p.hb = mix3(p.hb, p.P + s.hb, min(1, s.hbW * w * arms))
        if let kf = p.kf { p.kf = norm(mix3(kf, norm(s.kf), min(1, s.kfW * w))) }
        if let kb = p.kb { p.kb = norm(mix3(kb, norm(s.kb), min(1, s.kbW * w))) }
        p.lk = norm(mix3(p.lk, s.look, min(1, s.lookW * w)))
    }

    /// Extra board attitude (degrees): roll about the board's length, pitch about its width, yaw about the deck normal.
    var board: (roll: Double, pitch: Double, yaw: Double) {
        guard clip != nil, w > 0.001 else { return (0, 0, 0) }
        let k = (variant.board ?? 1) * (variant.amp ?? 1) * w
        return (sample.roll * k, sample.pitch * k, sample.yaw * k)
    }
}
