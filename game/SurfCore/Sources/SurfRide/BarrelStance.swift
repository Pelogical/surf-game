// Barrel riding stances (owner brief 2026-12-08, "Authentic Barrel Riding Biomechanics"). Backside is a pig dog: deep
// hip and knee compression, rear knee to the deck toward the front foot, trailing hand on the outside rail, back and
// shoulders laid across the board into the face (heel side), head to the exit. Frontside is chest to the face,
// compact, toe rail, optional trailing-hand drag, eyes on the exit.
//
// The targets are data (art/production/anim/barrel_poses.json, made by the art workstream): for each side and phase an
// open entry and a tight entry in the rig's stance space. The stance is blended between them by how much room there is
// under the lip for this body (clearance ratio), and the phases advance on the wave's geometry and the surfer's state,
// never on a timer; only the ease between two phase targets takes real time. The rider is never shrunk and the barrel
// never widened: when the body cannot fit, the lip touches the surfer (TubeState.lipContact).
import Foundation

public struct BarrelPoses: Decodable {
    public struct Entry: Decodable {
        public var comp = 0.35, hipDrop = 0.0, hipShift = [0.0, 0.0]
        public var spine = [0.0, 0.0, 1.0], spineWeight = 0.0
        public var kb: [Double]? = nil, kbWeight = 0.0
        public var hb: [Double]? = nil, hbFrame = "hip", hbWeight = 0.0
        public var hf: [Double]? = nil, hfWeight = 0.0
        public var look: [Double]? = nil
        public var swDeg: Double? = nil, hyDeg: Double? = nil
        public var handDrag = false, railGrab = false
        public var headTop = 0.85

        enum K: String, CodingKey { case comp, hipDrop, hipShift, spine, spineWeight, kb, kbWeight, hb, hbFrame, hbWeight, hf, hfWeight, look, swDeg, hyDeg, handDrag, railGrab, headTop }
        public init() {}
        public init(from d: Decoder) throws {
            let c = try d.container(keyedBy: K.self)
            func v<T: Decodable>(_ k: K, _ def: T) throws -> T { try c.decodeIfPresent(T.self, forKey: k) ?? def }
            comp = try v(.comp, comp); hipDrop = try v(.hipDrop, hipDrop); hipShift = try v(.hipShift, hipShift)
            spine = try v(.spine, spine); spineWeight = try v(.spineWeight, spineWeight)
            kb = try c.decodeIfPresent([Double].self, forKey: .kb); kbWeight = try v(.kbWeight, kbWeight)
            hb = try c.decodeIfPresent([Double].self, forKey: .hb); hbFrame = try v(.hbFrame, hbFrame); hbWeight = try v(.hbWeight, hbWeight)
            hf = try c.decodeIfPresent([Double].self, forKey: .hf); hfWeight = try v(.hfWeight, hfWeight)
            look = try c.decodeIfPresent([Double].self, forKey: .look)
            swDeg = try c.decodeIfPresent(Double.self, forKey: .swDeg); hyDeg = try c.decodeIfPresent(Double.self, forKey: .hyDeg)
            handDrag = try v(.handDrag, handDrag); railGrab = try v(.railGrab, railGrab); headTop = try v(.headTop, headTop)
        }
    }
    public struct Pair: Decodable { public var open: Entry, tight: Entry }
    public var version: Int
    public var phases: [String]
    public var sides: [String: [String: Pair]]
    public var minFit: [String: Double]

    public static func load(_ data: Data) throws -> BarrelPoses { try JSONDecoder().decode(BarrelPoses.self, from: data) }
}

public enum BarrelPhase: String, CaseIterable {
    case normal, approach, compress, engage, grab, lean, hold, release, extend, exit
}

/// The stance the body is in this frame: one blended target plus how strongly it applies.
struct BarrelTarget {
    var e = BarrelPoses.Entry()
    var weight = 0.0
}

func lerpE(_ a: BarrelPoses.Entry, _ b: BarrelPoses.Entry, _ t: Double) -> BarrelPoses.Entry {
    func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * t }
    func la(_ x: [Double]?, _ y: [Double]?) -> [Double]? {
        guard let a = x ?? y else { return nil }
        let b = y ?? a
        return zip(a, b).map { l($0, $1) }
    }
    var e = b
    e.comp = l(a.comp, b.comp); e.hipDrop = l(a.hipDrop, b.hipDrop); e.hipShift = la(a.hipShift, b.hipShift)!
    e.spine = la(a.spine, b.spine)!; e.spineWeight = l(a.spineWeight, b.spineWeight)
    e.kb = la(a.kb, b.kb); e.kbWeight = l(a.kbWeight, b.kbWeight)
    e.hb = la(a.hb, b.hb); e.hbWeight = l(a.hbWeight, b.hbWeight)
    e.hf = la(a.hf, b.hf); e.hfWeight = l(a.hfWeight, b.hfWeight)
    e.look = la(a.look, b.look)
    if let x = a.swDeg ?? b.swDeg, let y = b.swDeg ?? a.swDeg { e.swDeg = l(x, y) }
    if let x = a.hyDeg ?? b.hyDeg, let y = b.hyDeg ?? a.hyDeg { e.hyDeg = l(x, y) }
    e.headTop = l(a.headTop, b.headTop)
    // a frame switch (deck <-> hip) or a flag takes the side the blend is nearer to
    if t < 0.5 { e.hbFrame = a.hbFrame; e.handDrag = a.handDrag; e.railGrab = a.railGrab }
    return e
}

/// The phase machine and the blend. Owned by RideScene; advanced once per drawn frame after the barrel space is known.
struct BarrelStance {
    var poses: BarrelPoses?
    private(set) var phase = BarrelPhase.normal
    /// Clearance ratio: room under the lip over the body's height (body heights), and the open/tight blend from it.
    private(set) var ratio = 9.0, wTight = 0.0
    private(set) var cur = BarrelTarget()
    private var from = BarrelPoses.Entry(), fromW = 0.0, ease = 1.0
    private var wasCovered = false

    mutating func reset() { phase = .normal; cur = BarrelTarget(); ease = 1; fromW = 0; wasCovered = false; ratio = 9; wTight = 0 }

    func pair(_ fs: Bool, _ ph: BarrelPhase) -> BarrelPoses.Pair? {
        guard let p = poses, ph != .normal else { return nil }
        return p.sides[fs ? "FS" : "BS"]?[ph.rawValue]
    }

    func minFit(_ fs: Bool) -> Double { poses?.minFit[fs ? "FS" : "BS"] ?? (fs ? 0.587 : 0.558) }

    /// - Parameters:
    ///   - now/fore/far: the space at the surfer now, ~0.6 s ahead and ~1.2 s ahead.
    ///   - comp: the body's current compression.
    mutating func advance(fs: Bool, now: TubeState.Space, fore: TubeState.Space?, far: TubeState.Space?, comp: Double, rail: Double,
                          air: Bool, wipe: Bool, rigK: Double, dt: Double) {
        let open = pair(fs, .hold)?.open.headTop ?? 0.78
        let room = now.covered ? now.clearance : (fore?.covered == true ? fore!.clearance : 99)
        ratio = room / rigK
        let tight = minFit(fs)
        wTight = max(0, min(1, (open + 0.05 - ratio) / max(0.05, open - tight)))
        let soon = fore?.covered == true && fore!.cls != .noRoom
        let later = far?.covered == true
        let covered = now.covered && now.cls != .none
        let cur0 = phase
        var next = phase
        if air || wipe { next = .normal } else {
            switch phase {
            case .normal:
                if covered { next = .compress } else if soon || later { next = .approach }
            case .approach:
                if covered || soon || (fore?.covered == true && ratio < open) { next = .compress }
                else if !later { next = .normal }
            case .compress:
                let target = lerpE(pair(fs, .compress)?.open ?? .init(), pair(fs, .compress)?.tight ?? .init(), wTight).comp
                if comp >= target - 0.08 { next = .engage }
                else if !covered && !soon && !later { next = .normal }
            case .engage:
                if !fs && abs(rail) > 0.05 || !fs && covered { next = .grab }
                else if fs && covered { next = .lean }
                else if !covered && !soon && !later { next = .release }
            case .grab:
                if covered { next = .lean } else if !soon && !later { next = .release }
            case .lean:
                if !covered { next = .extend }
                else if ease >= 0.95 { next = .hold }
            case .hold:
                if !covered { next = .extend }
                else if fore?.covered == false { next = .release }
            case .release:
                if !covered { next = .extend } else if fore?.covered == true && !wasCovered { next = .hold }
            case .extend:
                if covered { next = .lean } else if ease >= 0.95 { next = .exit }
            case .exit:
                if covered { next = .compress } else if ease >= 0.95 { next = .normal }
            }
        }
        wasCovered = covered
        if next != cur0 {
            from = cur.e; fromW = cur.weight; ease = 0; phase = next
        }
        // ease between phase targets over ~0.15 s of real time
        ease = min(1, ease + dt / 0.15)
        let k = ease * ease * (3 - 2 * ease)
        if let p = pair(fs, phase) {
            let tgt = lerpE(p.open, p.tight, wTight)
            let w: Double = phase == .exit ? 0 : 1
            cur.e = lerpE(fromW > 0 ? from : tgt, tgt, k); cur.weight = fromW + (w - fromW) * k
        } else {
            cur.weight = fromW * (1 - k)
            if cur.weight < 0.001 { cur.weight = 0 }
        }
    }

    /// The body is taller than the room under the lip: the lip lands on the surfer (no shrinking, no widening).
    func noFit(fs: Bool) -> Bool { ratio < minFit(fs) + 0.02 }
}
