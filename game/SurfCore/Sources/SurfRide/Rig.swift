// The articulated rider and board, drawn as pixel art. A line-by-line port of tools/art/pixel-look/v4/rig1.js
// (the approved code rig): pose -> skeleton (two-bone IK for legs and arms) -> capsules, head and board shapes ->
// a small canvas of parts and tones with a dark outline. Golden test: tests/fixtures/ride/rig_*.json.
import Foundation

public typealias V2 = SIMD2<Double>
public typealias V3 = SIMD3<Double>

@inline(__always) func dot(_ a: V3, _ b: V3) -> Double { (a * b).sum() }
@inline(__always) func dot2(_ a: V2, _ b: V2) -> Double { (a * b).sum() }
@inline(__always) func len(_ a: V3) -> Double { (a * a).sum().squareRoot() }
@inline(__always) func len2(_ a: V2) -> Double { (a * a).sum().squareRoot() }
/// Normalised; a zero vector stays zero (JS: `|| 1`).
@inline(__always) func norm(_ a: V3) -> V3 { let l = len(a); return a / (l == 0 ? 1 : l) }
@inline(__always) func mix3(_ a: V3, _ b: V3, _ t: Double) -> V3 { a + (b - a) * t }
@inline(__always) func cross(_ a: V3, _ b: V3) -> V3 {
    V3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)
}
/// JavaScript Math.round.
@inline(__always) func jround(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

public typealias RGB = SIMD3<Double>

func hexRGB(_ h: String) -> RGB {
    let v = Int(h.dropFirst(), radix: 16)!
    return RGB(Double((v >> 16) & 255), Double((v >> 8) & 255), Double(v & 255))
}

/// One rider pose in the rig's stance space: x toward the nose, y toward the side the rider faces (toes), z up off
/// the deck, in body heights. th/pi/ro orient the board (degrees). Field names follow rig1.js.
public struct RigPose: Equatable {
    public var th = 0.0, pi = 0.0, ro = 0.0
    public var P = V3(0, 0, 0.39)
    public var hy = 0.0, sw = 0.0, st = 0.0
    public var sp = V3(0, 0, 1)
    public var hf = V3(0.36, 0.2, 0.5), hb = V3(-0.3, 0.22, 0.42)
    public var lk = V3(1, 0, 0)
    public var fa: V3? = nil, ba: V3? = nil, kf: V3? = nil, kb: V3? = nil
    public var lift = 0.0
    public init() {}
}

public enum RigPart: UInt8 { case none = 0, skin, hair, shorts, suit, panel, gfx, gfx2, deck, pad, bottom, ink, fx, shadow, top, hat, acc, acc2 }
enum RigDebugPart: UInt8 { case none, torso, pelvis, frontThigh, rearThigh, shins, arms, board, head }
enum RigGroup: UInt8 { case none = 0, legF, legB, torso, armF, armB, head, board }

public struct RigLook: Equatable {
    public var skin = "skinLight", hair = "mop", hairCol = "hairBrown", shorts: String? = "long", shortsCol = "pink"
    public var suit: String? = nil, suitCol = "navy", panelCol = "coral", gfx = "stripe", gfxCol = "coral", gfx2Col = "navy"
    /// Rashguard / tee / vest over the torso (no wetsuit), and a hood, cap or band.
    public var top: String? = nil, topCol = "navy", head: String? = nil, hatCol = "navy", accCol = "gold"
    /// Garment patterns (WS05 patterns.mjs ids) and the second accent colour.
    public var pat: String? = nil, suitPat: String? = nil, topPat: String? = nil, acc2Col: String? = nil
    public init() {}

    /// A look from wearables' look fields (data/collection.json `look`) and the free appearance. Fields the code rig
    /// can't draw yet (patterns) are ignored; hair styles map to the nearest of crop, mop and long.
    public static func wearing(_ looks: [[String: String]], hair: String?, hairCol: String?, skin: String?) -> RigLook {
        var l = RigLook.rider
        l.shorts = "long"
        for f in looks {
            for (k, v) in f {
                switch k {
                case "shorts": l.shorts = v
                case "shortsCol": l.shortsCol = v
                case "suit": l.suit = v; l.shorts = nil; l.top = nil
                case "suitCol": l.suitCol = v
                case "panelCol": l.panelCol = v
                case "top": l.top = v
                case "topCol": l.topCol = v
                case "head": l.head = v
                case "hatCol": l.hatCol = v
                case "accCol": l.accCol = v
                case "acc2Col": l.acc2Col = v
                case "pat": l.pat = v
                case "suitPat": l.suitPat = v
                case "topPat": l.topPat = v
                default: break
                }
            }
        }
        if l.suit != nil { l.shorts = nil; l.top = nil }
        if let h = hair {
            switch h {
            case "buzz", "crop", "shaved": l.hair = "crop"
            case "long", "bun", "ponytail", "mullet": l.hair = "long"
            default: l.hair = "mop"
            }
        }
        if let c = hairCol { l.hairCol = c }
        if let s = skin { l.skin = s }
        return l
    }
    /// What the riding view uses (surfer.js drawRider).
    public static var rider: RigLook { var l = RigLook(); l.skin = "skinTan"; l.hair = "mop"; l.hairCol = "hairBrown"; l.shortsCol = "coral"; return l }
}

public enum Rig {
    static let D = Double.pi / 180
    static let AZ = 0.25, EL = 0.56
    static let CE = cos(EL), SE = sin(EL)
    static let INK = hexRGB("#1A1F3A")
    static let RAMP: [String: [RGB]] = [
        "skinLight": ["#FFE9A3", "#F2C58A", "#C98860"], "skinTan": ["#F2C58A", "#C98860", "#8A5A3A"], "skinDeep": ["#B07A4E", "#7A4638", "#4E2A2A"],
        "hairBrown": ["#8A5A2E", "#3A2416", "#2B1A14"], "hairBlond": ["#FFE9A3", "#FCD265", "#C9953A"], "hairBlack": ["#48506F", "#2C324E", "#1A1F3A"],
        "pink": ["#FF8FA3", "#FF5D7A", "#B8407A"], "violet": ["#B8407A", "#7B2B7F", "#4A1A6B"], "teal": ["#BFF3E0", "#63D6C0", "#2BB3A6"], "gold": ["#FFE9A3", "#FCD265", "#F79A4B"],
        "coral": ["#F2A19A", "#E8615F", "#B8407A"], "orange": ["#FCD265", "#F79A4B", "#E8615F"], "navy": ["#48506F", "#2C324E", "#1A1F3A"],
        "deck": ["#FAF4E6", "#F7EFE2", "#ACA8A9"], "pad": ["#48506F", "#2C324E", "#1A1F3A"], "bottom": ["#F7EFE2", "#D8D2CC", "#ACA8A9"],
        // Wearable and appearance colours from rig2.mjs (its first three tones), for the cosmetics catalogue.
        "skinFair": ["#FFF0DC", "#F8D6BC", "#E3AE8E"], "skinOlive": ["#E8C08E", "#C99A66", "#9E7046"], "skinBrown": ["#B98058", "#8E5A3A", "#663A26"],
        "hairAuburn": ["#D9794A", "#A84E2E", "#76301E"], "hairPlatinum": ["#FFFFFF", "#EDE6D0", "#C9BFA0"], "hairPink": ["#FFC2DA", "#FF7AAE", "#C9457E"],
        "lime": ["#F0FFB8", "#C6F26A", "#86C23A"], "sky": ["#E6F7FF", "#9BD8F7", "#4FA6DA"], "magenta": ["#FFB3E6", "#F052B6", "#B02A86"],
        "olive": ["#D9D9A0", "#A6A86A", "#73753E"], "purple": ["#D9B8FF", "#9C6BF0", "#6A3EBA"], "slate": ["#B9C2CF", "#7E8A9C", "#545F72"],
        "lava": ["#FFF3A0", "#FFB23F", "#F0563A"], "aurora": ["#C8FFE8", "#5CF2B0", "#3E9CF0"], "gold2": ["#FFF6C2", "#FFD95A", "#D9A12E"],
        "acid": ["#E9FFB0", "#B7F04A", "#5FB82E"], "cyan": ["#D8FFFF", "#5CF2FF", "#1FA8D8"], "sand": ["#FFF2D6", "#EBD3A8", "#C4A57A"],
        "black": ["#5A6078", "#33384E", "#22263A"], "white": ["#FFFFFF", "#EEF2F6", "#C9D1DB"], "red": ["#FF9C8A", "#F0564A", "#B8303A"],
    ].mapValues { $0.map(hexRGB) }

    /// Legendary colours cycle through a loop at 6 fps (art/sprites/ride_cosmetics.json `cycle`): tone t shows
    /// loop[(t + step) % 4]. Only Legendary items use these keys.
    static let CYCLE: [String: [RGB]] = [
        "lava": ["#FBF0A3", "#FBBA59", "#E06650", "#692935"], "aurora": ["#C8FBE6", "#71F2B9", "#539DE0", "#65459A"],
        "glow": ["#F1FBD0", "#CBFB6F", "#6BE1AE", "#3690B2"],
    ].mapValues { $0.map(hexRGB) }

    /// The colour key a part takes from a look.
    static func key(_ part: RigPart, _ look: RigLook) -> String {
        switch part {
        case .skin: return look.skin
        case .hair: return look.hairCol
        case .shorts: return look.shortsCol
        case .suit: return look.suitCol
        case .panel: return look.panelCol
        case .gfx: return look.gfxCol
        case .gfx2: return look.gfx2Col
        case .top: return look.topCol
        case .hat: return look.hatCol
        case .acc: return look.accCol
        case .acc2: return look.acc2Col ?? look.accCol
        case .pad: return "pad"
        case .bottom: return "bottom"
        default: return "deck"
        }
    }

    /// The colour with Legendary cycling at a step (0...3); nil when the part's colour doesn't cycle.
    public static func cycling(_ part: RigPart, _ tone: Int, _ look: RigLook, step: Int) -> RGB? {
        guard let loop = CYCLE[key(part, look)] else { return nil }
        return loop[(tone + step) % loop.count]
    }

    /// The colour of a part and tone for a look (rig1.js color()).
    public static func color(_ part: RigPart, _ tone: Int, _ look: RigLook) -> RGB {
        switch part {
        case .ink: return INK
        case .fx: return hexRGB(tone != 0 ? "#BFF3E0" : "#F4FFF9")
        case .shadow: return hexRGB("#123A58")
        default: break
        }
        let key: String
        switch part {
        case .skin: key = look.skin
        case .hair: key = look.hairCol
        case .shorts: key = look.shortsCol
        case .suit: key = look.suitCol
        case .panel: key = look.panelCol
        case .gfx: key = look.gfxCol
        case .gfx2: key = look.gfx2Col
        case .top: key = look.topCol
        case .hat: key = look.hatCol
        case .acc: key = look.accCol
        case .acc2: key = look.acc2Col ?? look.accCol
        case .deck: key = "deck"
        case .pad: key = "pad"
        case .bottom: key = "bottom"
        default: key = "deck"
        }
        return (RAMP[key] ?? RAMP["navy"]!)[tone]
    }

    // MARK: skeleton

    struct Frame3 { var X: V3, Y: V3, Z: V3 }

    static func frame(_ p: RigPose) -> Frame3 {
        let t = p.th * D, f = p.pi * D, r = p.ro * D
        let X = V3(-sin(t), cos(t), 0), Y = V3(cos(t), sin(t), 0), Z = V3(0, 0, 1)
        let X1 = X * cos(f) + Z * sin(f), Z1 = X * -sin(f) + Z * cos(f)
        return Frame3(X: X1, Y: Y * cos(r) + Z1 * sin(r), Z: Y * -sin(r) + Z1 * cos(r))
    }

    static func ik(_ a: V3, _ c: V3, _ l1: Double, _ l2: Double, _ hint: V3) -> (V3, V3) {
        let d = c - a
        var L = len(d)
        let dir = norm(d)
        L = min(L, l1 + l2 - 1e-3)
        let al = (l1 * l1 - l2 * l2 + L * L) / (2 * L), hg = max(0, l1 * l1 - al * al).squareRoot()
        let pr = norm(hint - dir * dot(hint, dir))
        return (a + dir * al + pr * hg, a + dir * L)
    }

    public struct Joints {
        public var hF, hB, aF, aB, kF, kB, sd, N, sF, sB, eF, wF, eB, wB, up, H, lk, P: V3
    }

    /// Signed sagittal thigh angle relative to the downward spine. Positive points
    /// toward the chest; negative points behind it. Angles are in degrees.
    /// Returns nil when the thigh has no meaningful projection into that plane.
    public static func signedHipAngle(_ p: RigPose, thigh: V3) -> Double? {
        let spine = norm(p.sp)
        let yaw = p.sw * D
        let chest = V3(-sin(yaw), cos(yaw), 0)
        let tangent = chest - spine * dot(chest, spine)
        guard len(tangent) > 1e-6 else { return nil }
        let forward = norm(tangent)
        let x = dot(thigh, forward), y = dot(thigh, spine * -1)
        guard x*x + y*y > 1e-12 else { return nil }
        return atan2(x, y) / D
    }

    public static func skeleton(_ p: RigPose) -> Joints {
        let hy = p.hy * D, sw = p.sw * D, hA = V3(cos(hy), sin(hy), 0), P = p.P
        let hF = P + hA * 0.075, hB = P - hA * 0.075
        let (kF, aF) = ik(hF, p.fa ?? V3(0.23, 0, 0.035), 0.245, 0.245, p.kf ?? V3(0.35, 1, 0.25))
        let (kB, aB) = ik(hB, p.ba ?? V3(-0.27, 0, 0.035), 0.245, 0.245, p.kb ?? V3(-0.35, 1, 0.25))
        let sd = norm(p.sp), N = P + sd * 0.3
        let sA = norm(V3(cos(sw), sin(sw), p.st)), ch = V3(-sin(sw), cos(sw), 0)
        let sF = N + sA * 0.14 + sd * -0.025, sB = N - sA * 0.14 + sd * -0.025
        let (eF, wF) = ik(sF, p.hf, 0.16, 0.155, ch * -0.6 + V3(0.35, 0, -1))
        let (eB, wB) = ik(sB, p.hb, 0.16, 0.155, ch * -0.6 + V3(-0.35, 0, -1))
        let up = norm(sd * 0.6 + V3(0, 0, 0.4))
        return Joints(hF: hF, hB: hB, aF: aF, aB: aB, kF: kF, kB: kB, sd: sd, N: N, sF: sF, sB: sB, eF: eF, wF: wF, eB: eB, wB: wB,
                      up: up, H: N + up * 0.1, lk: norm(p.lk), P: P)
    }

    // MARK: canvas and shapes

    struct Hit { var part: RigPart? = nil; var tone: Int? = nil; var n = V2(0, 0); var t: Double? = nil; var s: Double? = nil }
    /// A garment pattern on a capsule: (along, across, rig tone, x, y) -> new part and tone, or nil to keep the pixel.
    typealias Decor = (Double, Double, Int, Int, Int) -> (RigPart, Int)?

    struct Shape {
        var part: RigPart
        var grp: RigGroup
        var sep = false
        var root = false
        var band = false
        var bb: (Double, Double, Double, Double)
        var z = 0.0
        var decor: Decor? = nil
        var debug: RigDebugPart = .none
        var f: (V2) -> Hit?
    }

    public struct Canvas {
        public let w: Int, h: Int
        public var part: [RigPart]
        public var tone: [UInt8]
        var grp: [RigGroup]
        var debug: [RigDebugPart]
        public var ox = 0, oy = 0
        public var look = RigLook()
        init(_ w: Int, _ h: Int) {
            self.w = w; self.h = h
            part = Array(repeating: .none, count: w * h); tone = Array(repeating: 0, count: w * h); grp = Array(repeating: .none, count: w * h); debug = Array(repeating: .none, count: w * h)
        }
    }

    static func put(_ cv: inout Canvas, _ sh: Shape, _ S: Double) {
        let x0 = max(0, Int(sh.bb.0.rounded(.down))), y0 = max(0, Int(sh.bb.1.rounded(.down)))
        let x1 = min(cv.w - 1, Int(sh.bb.2.rounded(.up))), y1 = min(cv.h - 1, Int(sh.bb.3.rounded(.up)))
        guard x0 <= x1, y0 <= y1 else { return }
        var m: [(Int, Hit)] = []
        var set = Set<Int>()
        for y in y0...y1 { for x in x0...x1 {
            if let r = sh.f(V2(Double(x) + 0.5, Double(y) + 0.5)) { let i = y * cv.w + x; m.append((i, r)); set.insert(i) }
        } }
        for (i, r) in m {
            var part = r.part ?? sh.part
            var t: Int
            if let tt = r.tone { t = tt } else {
                let n = r.n, nz = max(0, 1 - n.x * n.x - n.y * n.y).squareRoot(), d = -n.y * CE + nz * SE
                t = d > 0.62 ? 0 : d < 0.02 ? 2 : 1
            }
            let g0 = cv.grp[i]
            if sh.sep && g0 != .none && g0 != sh.grp && !(sh.root && (r.t ?? 1) < 0.3)
                && !(cv.part[i] == part && (g0 == .torso || sh.grp == .torso)) {
                let edge = !set.contains(i - 1) || !set.contains(i + 1) || !set.contains(i - cv.w) || !set.contains(i + cv.w)
                if edge { if S >= 45 { part = .ink } else { t = 2 } }
            }
            if let dec = sh.decor, part != .ink, let tt = r.t, let ss = r.s, let d = dec(max(0, min(1, tt)), ss, t, i % cv.w, i / cv.w) { part = d.0; t = d.1 }
            cv.part[i] = part; cv.tone[i] = UInt8(t); cv.grp[i] = sh.grp; cv.debug[i] = sh.debug == .none && sh.grp == .board ? .board : sh.debug
        }
    }

    static func cap(_ a: V2, _ b: V2, _ ra: Double, _ rb: Double, part: RigPart, grp: RigGroup, root: Bool = false, sq: Bool = false) -> Shape {
        let ab = b - a, l2raw = dot2(ab, ab), l2 = l2raw == 0 ? 1e-6 : l2raw, R = max(ra, rb) + 1, sl = l2.squareRoot()
        return Shape(part: part, grp: grp, sep: true, root: root,
                     bb: (min(a.x, b.x) - R, min(a.y, b.y) - R, max(a.x, b.x) + R, max(a.y, b.y) + R)) { p in
            let tr = dot2(p - a, ab) / l2, t = max(0, min(1, tr)), q = a + ab * t, r = max(0.75, ra + (rb - ra) * t), v = p - q
            if sq {
                if tr < 0 || tr > 1 + 0.5 / sl { return nil }
                if abs(v.x * ab.y - v.y * ab.x) / sl > r { return nil }
            } else if len2(v) > r { return nil }
            return Hit(n: v / r, t: tr, s: (v.x * ab.y - v.y * ab.x) / (sl * r))
        }
    }

    enum BoardMode { case deck, bottom, rail, shadow }

    static func gfx(_ name: String, _ t: Double, _ u: Double) -> RigPart? {
        switch name {
        case "stripe": return u < -0.3 && u > -0.78 ? .gfx : nil
        case "dip": return t > 0.38 ? .gfx : t > 0.3 ? .gfx2 : nil
        case "slash": let k = t - u * 0.4; return abs(k - 0.05) < 0.17 ? .gfx : abs(k + 0.24) < 0.05 ? .gfx2 : nil
        default: return nil
        }
    }

    static func boardShape(_ c: V2, _ hv: V2, _ wv: V2, _ mode: BoardMode, _ look: RigLook, _ big: Bool, _ fu: Double) -> Shape {
        let det = hv.x * wv.y - hv.y * wv.x, R = len2(hv) + len2(wv) + 2
        return Shape(part: .deck, grp: .board, bb: (c.x - R, c.y - R, c.x + R, c.y + R)) { p in
            let v = p - c, t = (v.x * wv.y - v.y * wv.x) / det
            var u = (hv.x * v.y - hv.y * v.x) / det
            if abs(t) > 1 { return nil }
            let pr = t > 0 ? pow(cos(t * Double.pi / 2), 0.62) : 1 - 0.4 * pow(max(0, (-t - 0.55) / 0.45), 2)
            if abs(u) > pr { return nil }
            u *= fu
            switch mode {
            case .shadow: return Hit(part: .shadow, tone: 0)
            case .rail: return Hit(part: .deck, tone: 2)
            case .bottom:
                if (abs(t + 0.78) < 0.07 && abs(abs(u) - 0.6) < 0.13) || (abs(t + 0.88) < 0.06 && abs(u) < 0.1) { return Hit(part: .ink, tone: 0) }
                return Hit(part: .bottom, tone: abs(u) < 0.06 && big ? 2 : 1)
            case .deck:
                if t < -0.5 && abs(u) < 0.8 * pr {
                    return Hit(part: .pad, tone: big && (abs(u) < 0.07 || abs((t * 8).truncatingRemainder(dividingBy: 1)) < 0.2) ? 2 : 1)
                }
                if let g = gfx(look.gfx, t, u) { return Hit(part: g, tone: 1) }
                if big && abs(u) < 0.05 { return Hit(part: .deck, tone: 2) }
                if big && abs(t - 0.2) < 0.03 && abs(u - 0.45) < 0.12 { return Hit(part: .gfx2, tone: 1) }
                return Hit(part: .deck, tone: abs(u) > 0.8 * pr ? 0 : 1)
            }
        }
    }

    public struct Options {
        public var goofy = false
        public var noShadow = true
        /// Test-only rendering of the same pose without rear limbs for occlusion checks.
        var omitRearLimbs = false
        /// World-space mapping: a rig-space vector to [screen x, screen y (down), depth].
        public var view: (V3) -> V3
        /// Direction toward the camera in the rig's world frame (decides which side of the board is seen).
        public var toCam: V3
        /// Animated patterns' loop position, 0..1 over 2 s.
        public var phase = 0.0
        public init(goofy: Bool, view: @escaping (V3) -> V3, toCam: V3, phase: Double = 0) { self.goofy = goofy; self.view = view; self.toCam = toCam; self.phase = phase }
    }

    /// One rider + board sprite. S = pixels per body height (rig1.js sprite()).
    public static func sprite(_ p: RigPose, look: RigLook, S: Double, opt: Options) -> Canvas {
        let big = S >= 45, W = Int((S * 2.3).rounded(.up)), H = Int((S * 2.1).rounded(.up))
        let ox = Int(jround(Double(W) / 2)), oy = Int(jround(Double(H) * 0.7))
        var cv = Canvas(W, H); cv.ox = ox; cv.oy = oy; cv.look = look
        let view = opt.view, F = frame(p), sg: Double = opt.goofy ? -1 : 1, J = skeleton(p)
        let tw = { (q: V3) -> V3 in F.X * q.x + F.Y * (sg * q.y) + F.Z * q.z }
        let tv = { (q: V3) -> V3 in view(tw(q)) }
        let px = { (q: V3) -> V2 in let v = tv(q); return V2(Double(ox) + v.x * S, Double(oy) + v.y * S) }
        let dep = { (q: V3) -> Double in tv(q).z }
        var list: [Shape] = []
        func pattern(_ id: String?, _ kind: String, _ base: RigPart) -> Decor? {
            guard let id, !id.isEmpty else { return nil }
            let absolute = GarmentPattern.absolute.contains(id), ph = opt.phase
            return { t, s, tone, x, y in
                guard let o = GarmentPattern.at(id, kind, t, s, phase: ph, x: x, y: y) else { return nil }
                let part: RigPart = o.paint == .base ? base : o.paint == .acc ? .acc : .acc2
                return (part, absolute ? o.tone : min(2, o.tone + (tone > 0 ? 1 : 0)))
            }
        }
        func C(_ a: V3, _ b: V3, _ ra: Double, _ rb: Double, _ part: RigPart, _ grp: RigGroup, root: Bool = false, sq: Bool = false, zb: Double = 0, band: Bool = false, decor: Decor? = nil, debug: RigDebugPart = .none) {
            var s = cap(px(a), px(b), ra * S, rb * S, part: part, grp: grp, root: root, sq: sq)
            s.z = (dep(a) + dep(b)) / 2 + zb
            s.band = band
            s.debug = debug == .none ? (grp == .armF || grp == .armB ? .arms : grp == .torso ? .torso : .none) : debug
            s.decor = decor
            list.append(s)
        }
        let suit = look.suit, full = suit == "full"
        let top = suit == nil ? look.top : nil
        let bp: RigPart = suit != nil ? .suit : top != nil ? .top : .skin
        for s in 0..<2 {
            let front = s == 0
            let h = front ? J.hF : J.hB, k = front ? J.kF : J.kB, a = front ? J.aF : J.aB, g: RigGroup = front ? .legF : .legB
            let toe = front ? V3(0.035, 0.07, 0) : V3(0, 0.08, 0)
            C(k, a, 0.04, 0.028, .skin, g, debug: .shins)
            if full { C(k, mix3(k, a, 0.92), 0.041, 0.03, .suit, g, zb: -0.001) }
            C(a - V3(toe.x * 0.4, toe.y * 0.4, 0.012), a + V3(toe.x, toe.y, -0.012), 0.026, 0.022, .skin, g, zb: -0.002)
            C(h, k, 0.058, 0.044, .skin, g, root: true, debug: front ? .frontThigh : .rearThigh)
            if suit != nil { C(h, full ? k : mix3(h, k, 0.62), 0.059, full ? 0.045 : 0.05, .suit, g, root: true, sq: !full, zb: -0.001,
                               decor: pattern(look.suitPat, front ? "legF" : "legB", .suit)) }
            if suit == nil, let sh = look.shorts {
                let SH: (Double, Double, Double) = sh == "mid" ? (0.55, 0.058, 0.050) : sh == "short" ? (0.38, 0.058, 0.050)
                    : sh == "pro" ? (0.65, 0.058, 0.050) : (0.70, 0.058, 0.050)
                C(h, mix3(h, k, SH.0), SH.1, SH.2, .shorts, g, root: true, sq: false, zb: -0.003, decor: pattern(look.pat, front ? "legF" : "legB", .shorts), debug: front ? .frontThigh : .rearThigh)
            }
        }
        C(J.hF, J.hB, 0.08, 0.08, suit != nil ? .suit : look.shorts != nil ? .shorts : .skin, .torso, zb: -0.002,
          decor: suit != nil ? pattern(look.suitPat, "hip", .suit) : look.shorts != nil ? pattern(look.pat, "hip", .shorts) : nil, debug: .pelvis)
        let w0 = J.P + J.sd * 0.035, n0 = J.N - J.sd * 0.05
        C(w0, n0, 0.074, 0.09, bp, .torso, decor: suit != nil ? pattern(look.suitPat, "torso", .suit) : top != nil ? pattern(look.topPat, "torso", .top) : nil)
        C(J.sF, J.sB, 0.045, 0.045, bp, .torso, zb: -0.001)
        if suit == nil && look.shorts != nil {
            let waist = J.P + J.sd * 0.045
            C(J.P, waist, 0.075, 0.074, .shorts, .torso, zb: -0.004, debug: .pelvis)
        }
        for s in 0..<2 {
            let front = s == 0
            let sh = front ? J.sF : J.sB, e = front ? J.eF : J.eB, w = front ? J.wF : J.wB, g: RigGroup = front ? .armF : .armB
            let hd = w + norm(w - e) * 0.03
            C(sh, e, 0.038, 0.03, .skin, g, root: true)
            C(e, w, 0.03, 0.023, .skin, g, zb: -0.001)
            C(w, hd, 0.027, 0.025, .skin, g, zb: -0.002)
            if let t = top, t != "vest" {
                C(sh, t == "rash" ? e : mix3(sh, e, 0.55), 0.04, 0.032, .top, g, root: true, zb: -0.003, decor: pattern(look.topPat, "arm", .top))
                if t == "rash" { C(e, mix3(e, w, 0.92), 0.031, 0.025, .top, g, zb: -0.004) }
            }
            if suit != nil {
                C(sh, e, 0.04, 0.032, .panel, g, root: true, zb: -0.003)
                if full { C(e, mix3(e, w, 0.95), 0.031, 0.025, .suit, g, zb: -0.004) }
            }
        }
        C(J.N, J.H, 0.03, 0.03, .skin, .head, root: true)
        // head: a sphere, face where the surface faces the look direction
        let hc = px(J.H), hr = 0.068 * S, rx = hr * 0.92, ry = hr * 1.06, lv = tv(J.lk), uv = tv(J.up), hs = look.hair
        let hx = hs == "crop" ? 1.08 : hs == "mop" ? 1.3 : 1.16
        let bk = norm(V3(-J.lk.x, -J.lk.y, 0))
        if hs == "mop" { C(J.H + bk * 0.03, J.H + bk * 0.07 + J.up * -0.075, 0.05, 0.034, look.head == "hood" ? .hat : .hair, .head, zb: 0.002) }
        if hs == "long" && look.head != "hood" { C(J.H + bk * 0.035, J.N - J.sd * 0.13 + bk * 0.075, 0.062, 0.04, .hair, .head, zb: 0.002) }
        func headAt(_ hairSlot: Bool) -> Shape {
            var s = Shape(part: .hair, grp: .head, sep: true,
                          bb: (hc.x - rx * hx - 1, hc.y - ry * hx - 1, hc.x + rx * hx + 1, hc.y + ry * hx + 1)) { q in
                let e = V2((q.x - hc.x) / rx, (q.y - hc.y) / ry), d2 = e.x * e.x + e.y * e.y
                if d2 <= 1 {
                    let n3 = V3(e.x, e.y, -(1 - d2).squareRoot()), fc = dot(n3, lv), tp = dot(n3, uv)
                    let hood = look.head == "hood", lid = look.head == "cap" && tp > 0.3, band = look.head == "band" && tp > 0.25 && tp < 0.5
                    if hood && fc <= 0.55 { return hairSlot ? Hit(part: .hat, n: e, t: 1) : Hit(part: .skin, n: e, t: 1) }
                    if fc > 0.28 && !(tp > 0.5 && fc < 0.85) && !lid && !band { return hairSlot ? nil : Hit(part: .skin, n: e, t: 1) }
                    let hp: RigPart = lid || hood ? .hat : band ? .acc : .hair
                    return hairSlot ? Hit(part: hp, n: e, t: 1) : Hit(part: .skin, n: e, t: 1)
                }
                if hairSlot && d2 <= hx * hx {
                    let n3 = V3(e.x / hx, e.y / hx, 0)
                    if look.head == "hood" || look.head == "cap" && dot(n3, uv) > 0.2 {
                        return dot(n3, lv) > 0.7 ? nil : Hit(part: .hat, n: V2(e.x / hx, e.y / hx), t: 1)
                    }
                    if dot(n3, lv) > 0.55 || (dot(n3, uv) < -0.6 && hs == "crop") { return nil }
                    return Hit(part: .hair, n: V2(e.x / hx, e.y / hx), t: 1)
                }
                return nil
            }
            s.z = dep(J.H) - 0.01 - (hairSlot ? 0.001 : 0)
            return s
        }
        list.append(headAt(false)); list.append(headAt(true))
        // Keep the rear limbs behind the torso even when a bent limb's average depth crosses it.
        // This prevents a back knee or hand from painting over the chest in compressed poses.
        let torsoDepth = list.filter { $0.grp == .torso }.map(\.z).max() ?? (dep(w0) + dep(n0)) / 2
        for i in list.indices where list[i].grp == .legB || list[i].grp == .armB {
            list[i].z = max(list[i].z, torsoDepth + 0.0001)
        }
        // stable sort, far to near (Array.prototype.sort is stable)
        list = list.enumerated().sorted { $0.element.z != $1.element.z ? $0.element.z > $1.element.z : $0.offset < $1.offset }.map(\.element)
        // board
        let c = V2(Double(ox), Double(oy))
        let vX = view(F.X), vY = view(F.Y), vZ = view(F.Z)
        let hv = V2(vX.x, vX.y) * (0.52 * S), wv = V2(vY.x, vY.y) * (0.135 * S)
        let deckUp = dot(F.Z, opt.toCam) > 0
        let th = V2(vZ.x, vZ.y) * (-(deckUp ? 1.0 : -1.0) * max(1, S * 0.03))
        let fu: Double = opt.goofy ? -1 : 1
        if !opt.noShadow { put(&cv, boardShape(c + V2(S * 0.03, S * (0.06 + p.lift * 0.8)), hv, wv * 1.15, .shadow, look, big, 1), S) }
        func drawBoard() {
            put(&cv, boardShape(c + th, hv, wv, .rail, look, big, fu), S)
            put(&cv, boardShape(c, hv, wv, deckUp ? .deck : .bottom, look, big, fu), S)
        }
        if deckUp { drawBoard() }
        for var sh in list {
            if opt.omitRearLimbs && (sh.grp == .legB || sh.grp == .armB) { continue }
            if sh.band { let f0 = sh.f; sh.f = { q in f0(q).map { Hit(part: nil, tone: 2, n: $0.n, t: $0.t) } } }
            put(&cv, sh, S)
        }
        if !deckUp { drawBoard() }
        // full dark outline
        func solid(_ i: Int) -> Bool { let p = cv.part[i]; return p != .none && p != .fx && p != .shadow }
        var ad: [Int] = []
        for y in 0..<H { for x in 0..<W {
            let i = y * W + x
            if solid(i) { continue }
            if (x > 0 && solid(i - 1)) || (x < W - 1 && solid(i + 1)) || (y > 0 && solid(i - W)) || (y < H - 1 && solid(i + W)) { ad.append(i) }
        } }
        for i in ad { cv.part[i] = .ink; cv.tone[i] = 0 }
        return cv
    }
}
