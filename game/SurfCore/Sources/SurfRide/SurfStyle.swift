// Surf Style: the player's animation loadout (owner brief 2026-12-10, "Surf Style, Animation Collection and
// Progression"). The rules (SurfCore FreeSim) decide WHAT the surfer does: which maneuver, when, how far, how fast and
// what it scores. A Surf Style move only changes HOW the body expresses it: a keyframed overlay on the rider's pose over
// the maneuver's own phase. It never reaches the rules, so it cannot change speed, line, timing, grip or score.
//
// Board contact is kept by construction: the board's attitude comes from the rules, the feet stay on the deck (only
// longboard moves may walk them along it, and never off it), and the hips are pulled back inside leg reach.
//
// Data: data/surf_style.json (authored in tools/surf-style/library.py). Pose vocabulary is the barrel stances'
// (art/production/anim/barrel_poses.json): rig stance space, x toward the nose, y toward the toes, z up, body heights.
import Foundation

/// The loadout slots. Each is fed by a different moment of the ride (see RideAdapter.styleMoment).
public enum StyleSlot: String, CaseIterable, Codable {
    case cruise, pump, bottomTurn = "bottom_turn", topTurnFS = "top_turn_fs", topTurnBS = "top_turn_bs", carve, air
    case barrelFS = "barrel_fs", barrelBS = "barrel_bs", longboard, takeoff, celebration, kickout, wipeout
}

/// Which slot is playing now and where in it (0..1), and how strongly (0..1, eased in and out by the driver).
public struct StyleMoment: Equatable {
    public var slot: StyleSlot
    public var u: Double
    public var weight: Double
    public init(slot: StyleSlot, u: Double, weight: Double = 1) { self.slot = slot; self.u = u; self.weight = weight }
}

/// One authored key: targets at phase u. Every field is optional; a field missing from a key has no effect there and
/// the move eases into and out of it between keys.
public struct StyleKey: Decodable, Equatable {
    public init(u: Double) { self.u = u }
    public var u: Double
    public var comp: Double?
    public var hipShift: [Double]?, hipDrop: Double?
    /// Absolute targets (studio clips, StudioClip.swift): the pelvis centre, and shoulder / hip yaw in degrees.
    public var hip: [Double]?, swDeg: Double?, hyDeg: Double?
    public var spine: [Double]?, spineWeight: Double?
    public var hf: [Double]?, hfFrame: String?, hfWeight: Double?
    public var hb: [Double]?, hbFrame: String?, hbWeight: Double?
    public var kf: [Double]?, kfWeight: Double?
    public var kb: [Double]?, kbWeight: Double?
    public var look: [Double]?, lookWeight: Double?
    public var swAdd: Double?, hyAdd: Double?
    /// Longboard only: front / back foot on the deck [x, y]; z is always the deck.
    public var fa: [Double]?, ba: [Double]?
}

/// One collectable animation.
public struct StyleMove: Decodable, Equatable {
    public let id: String, slot: StyleSlot, name: String, rarity: String
    public var blurb: String?
    /// Status: "in_game" (the ride plays it), "preview_only" (the slot's in-game hook is not built yet).
    public var status: String
    /// Keys are authored for frontside / toward the wave = +y; on backside y is mirrored (the wave is on the heel side).
    public var mirrorBS: Bool?
    /// Board classes it suits (nil = all).
    public var boards: [String]?
    /// Seconds for one pass (loops and previews; one-shot moves follow the rules' own timing in the game).
    public var seconds: Double
    public var loop: Bool?
    /// Ease in / out as a share of the pass (one-shot moves).
    public var easeIn: Double?, easeOut: Double?
    public var keys: [StyleKey]
    /// A studio clip (data/studio_clips/<id>.json, surfstyle-clip/1) that provides the keys at load time.
    public var clip: String?
    public var isDefault: Bool { keys.isEmpty && clip == nil }
}

/// The whole library (data/surf_style.json).
public struct StyleLibrary: Decodable {
    public let version: Int
    public var moves: [StyleMove]
    public func move(_ id: String) -> StyleMove? { moves.first { $0.id == id } }
    public func moves(in slot: StyleSlot) -> [StyleMove] { moves.filter { $0.slot == slot } }
    public static func load(_ data: Data) throws -> StyleLibrary { try JSONDecoder().decode(StyleLibrary.self, from: data) }
    /// Loads the library and turns studio-clip moves into keys (clips from `clips`, default data/studio_clips).
    public static func load(_ url: URL, clips: URL? = nil) throws -> StyleLibrary {
        var lib = try load(try Data(contentsOf: url))
        let dir = clips ?? url.deletingLastPathComponent().appendingPathComponent("studio_clips")
        for i in lib.moves.indices {
            guard let c = lib.moves[i].clip else { continue }
            let clip = try StudioClip.load(dir.appendingPathComponent(c + ".json"))
            lib.moves[i].keys = try clip.styleKeys()
        }
        return lib
    }
}

/// What the rider has equipped: one move per slot (missing slots = the plain riding pose).
public struct SurfStyleLoadout: Equatable {
    public var moves: [StyleSlot: StyleMove] = [:]
    public init() {}
    public init(_ lib: StyleLibrary, equipped: [String: String]) {
        for (k, id) in equipped { if let s = StyleSlot(rawValue: k), let m = lib.move(id), m.slot == s { moves[s] = m } }
    }
}

/// A move's overlay at one phase, every target with its own weight (0 = leave the pose alone).
struct StyleEffect {
    var comp = 0.0, hip = V3(0, 0, 0)
    var spine = V3(0, 0, 1), spineW = 0.0
    var hf = V3(0, 0, 0), hfDeck = false, hfW = 0.0
    var hb = V3(0, 0, 0), hbDeck = false, hbW = 0.0
    var kf = V3(0, 0, 0), kfW = 0.0, kb = V3(0, 0, 0), kbW = 0.0
    var look = V3(1, 0, 0), lookW = 0.0
    var sw = 0.0, hy = 0.0
    var fa: V3? = nil, ba: V3? = nil, feetW = 0.0
    var hipAbs = V3(0, 0, 0), hipAbsW = 0.0, swAbs = 0.0, swAbsW = 0.0, hyAbs = 0.0, hyAbsW = 0.0
}

extension StyleMove {
    static func v3(_ a: [Double]) -> V3 { V3(a[0], a.count > 1 ? a[1] : 0, a.count > 2 ? a[2] : 0) }

    /// The overall envelope at u: one-shot moves ease in and out; loops don't.
    func envelope(_ u: Double) -> Double {
        if loop == true { return 1 }
        let a = easeIn ?? 0.15, b = easeOut ?? 0.2
        let i = a > 0 ? sstep(min(1, max(0, u / a))) : 1, o = b > 0 ? sstep(min(1, max(0, (1 - u) / b))) : 1
        return min(i, o)
    }

    /// One field sampled along the keys: the value between the two keys around u (smooth step) and how present the field
    /// is (1 where a key has it, 0 where a key lacks it). Loops wrap from the last key to the first.
    func track<T>(_ u0: Double, _ get: (StyleKey) -> T?, _ lerp: (T, T, Double) -> T) -> (T, Double)? {
        guard !keys.isEmpty else { return nil }
        let have = keys.compactMap { get($0) }
        guard let any = have.first else { return nil }
        let wrap = loop == true
        let u = wrap ? u0 - u0.rounded(.down) : min(1, max(0, u0))
        // the keys before and after u
        var ia = -1
        for (i, k) in keys.enumerated() where k.u <= u { ia = i }
        let a: StyleKey, b: StyleKey, ua: Double, ub: Double
        if ia < 0 {
            b = keys[0]; ub = b.u
            if wrap { a = keys[keys.count - 1]; ua = a.u - 1 } else { a = b; ua = ub - 1 }
        } else if ia == keys.count - 1 {
            a = keys[ia]; ua = a.u
            if wrap { b = keys[0]; ub = b.u + 1 } else { b = a; ub = ua + 1 }
        } else { a = keys[ia]; b = keys[ia + 1]; ua = a.u; ub = b.u }
        let t = ub > ua ? sstep((u - ua) / (ub - ua)) : 0
        let va = get(a), vb = get(b)
        let value: T
        switch (va, vb) {
        case let (x?, y?): value = lerp(x, y, t)
        case let (x?, nil): value = x
        case let (nil, y?): value = y
        default: value = any
        }
        let w = (va == nil ? 0 : 1) * (1 - t) + (vb == nil ? 0 : 1) * t
        return (value, w)
    }

    /// The overlay at phase u for frontside (`fs`) or backside.
    func effect(_ u: Double, fs: Bool) -> StyleEffect {
        var e = StyleEffect()
        let my = (mirrorBS ?? true) && !fs ? -1.0 : 1.0
        func m(_ v: V3) -> V3 { V3(v.x, v.y * my, v.z) }
        let lv = { (a: V3, b: V3, t: Double) in a + (b - a) * t }
        let ld = { (a: Double, b: Double, t: Double) in a + (b - a) * t }
        if let (c, w) = track(u, { $0.comp }, ld) { e.comp = c * w }
        if let (s, w) = track(u, { k -> V3? in k.hipShift.map(StyleMove.v3) }, lv) { e.hip = e.hip + m(s) * w }
        if let (d, w) = track(u, { $0.hipDrop }, ld) { e.hip.z += d * w }
        if let (h, w) = track(u, { k -> V3? in k.hip.map(StyleMove.v3) }, lv) { e.hipAbs = m(h); e.hipAbsW = w }
        if let (a, w) = track(u, { $0.swDeg }, ld) { e.swAbs = a * my; e.swAbsW = w }
        if let (a, w) = track(u, { $0.hyDeg }, ld) { e.hyAbs = a * my; e.hyAbsW = w }
        if let (s, w) = track(u, { k -> V3? in k.spine.map(StyleMove.v3) }, lv),
           let (sw, _) = track(u, { $0.spine == nil ? nil : ($0.spineWeight ?? 1) }, ld) { e.spine = m(s); e.spineW = w * sw }
        if let (h, w) = track(u, { k -> V3? in k.hf.map(StyleMove.v3) }, lv),
           let (hw, _) = track(u, { $0.hf == nil ? nil : ($0.hfWeight ?? 1) }, ld) {
            e.hf = m(h); e.hfW = w * hw; e.hfDeck = keys.contains { $0.hfFrame == "deck" }
        }
        if let (h, w) = track(u, { k -> V3? in k.hb.map(StyleMove.v3) }, lv),
           let (hw, _) = track(u, { $0.hb == nil ? nil : ($0.hbWeight ?? 1) }, ld) {
            e.hb = m(h); e.hbW = w * hw; e.hbDeck = keys.contains { $0.hbFrame == "deck" }
        }
        if let (k, w) = track(u, { k -> V3? in k.kf.map(StyleMove.v3) }, lv),
           let (kw, _) = track(u, { $0.kf == nil ? nil : ($0.kfWeight ?? 1) }, ld) { e.kf = m(k); e.kfW = w * kw }
        if let (k, w) = track(u, { k -> V3? in k.kb.map(StyleMove.v3) }, lv),
           let (kw, _) = track(u, { $0.kb == nil ? nil : ($0.kbWeight ?? 1) }, ld) { e.kb = m(k); e.kbW = w * kw }
        if let (l, w) = track(u, { k -> V3? in k.look.map(StyleMove.v3) }, lv),
           let (lw, _) = track(u, { $0.look == nil ? nil : ($0.lookWeight ?? 1) }, ld) { e.look = m(l); e.lookW = w * lw }
        if let (a, w) = track(u, { $0.swAdd }, ld) { e.sw = a * w * my }
        if let (a, w) = track(u, { $0.hyAdd }, ld) { e.hy = a * w * my }
        if slot == .longboard {
            if let (f, w) = track(u, { k -> V3? in k.fa.map(StyleMove.v3) }, lv) { e.fa = m(f); e.feetW = w }
            if let (f, w) = track(u, { k -> V3? in k.ba.map(StyleMove.v3) }, lv) { e.ba = m(f); e.feetW = max(e.feetW, w) }
        }
        return e
    }
}

/// The deck the feet stand on: they never leave it (longboard walking stays on the board's centreline band).
enum StyleDeck {
    static let footZ = 0.035
    static let xRange = -0.42...0.52, yRange = -0.07...0.07
    static func clampFoot(_ f: V3) -> V3 {
        V3(min(xRange.upperBound, max(xRange.lowerBound, f.x)), min(yRange.upperBound, max(yRange.lowerBound, f.y)), footZ)
    }
    /// Leg length (thigh + shin) less a hair, and the hip joint offset from the pelvis centre (Rig.skeleton).
    static let reach = 0.245 + 0.245 - 0.006, hipHalf = 0.075

    /// Moves the pelvis the least distance that keeps both hip joints within leg reach of their feet, so the IK can
    /// always plant both feet on the deck.
    static func keepReach(_ P: V3, hyDeg: Double, fa: V3, ba: V3) -> V3 {
        var P = P
        let hy = hyDeg * Rig.D, hA = V3(cos(hy), sin(hy), 0)
        for _ in 0..<4 {
            var moved = false
            for (off, foot) in [(hA * hipHalf, fa), (hA * -hipHalf, ba)] {
                let h = P + off, d = h - foot, L = len(d)
                if L > reach { P = P - d / L * (L - reach); moved = true }
            }
            if !moved { break }
        }
        return P
    }
}
