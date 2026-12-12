// The approved wave (Jack approved wave4 on 2026-12-07) and its sky, drawn into a 130 x 282 pixel buffer.
// Line-by-line port of tools/art/pixel-look/v5/world.js + parts_head.js. World axes: X down the line, Y up,
// Z shoreward; 1 world unit = 2 ft. The wave is a chain of cross-sections, each running the lifecycle (swell,
// shoulder, steepening face, pocket, pitching lip, impact) at an offset along X so the break peels.
import Foundation

/// hsh() in parts_head.js, reproducing JavaScript's double arithmetic and int32 wrapping bit for bit.
@inline(__always) func toInt32(_ d: Double) -> Int32 { Int32(truncatingIfNeeded: Int64(d)) }
func hsh(_ a: Double, _ b: Double) -> Double {
    var h = toInt32(a * 374761393 + b * 668265263)
    let x = h ^ Int32(bitPattern: UInt32(bitPattern: h) >> 13)
    h = toInt32(Double(x) * 1274126177)
    let r = UInt32(bitPattern: h ^ Int32(bitPattern: UInt32(bitPattern: h) >> 16))
    return Double(r) / 4294967296
}
@inline(__always) func hsh(_ a: Int, _ b: Int) -> Double { hsh(Double(a), Double(b)) }
@inline(__always) func sstep(_ t: Double) -> Double { t <= 0 ? 0 : t >= 1 ? 1 : t * t * (3 - 2 * t) }
@inline(__always) func bez3(_ a: V2, _ b: V2, _ c: V2, _ d: V2, _ t: Double) -> V2 {
    let u = 1 - t
    return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t)
}
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) func clamp(_ v: Double, _ a: Double, _ b: Double) -> Double { max(a, min(b, v)) }
/// Smooth 1D value noise.
func vn(_ x: Double, _ s: Double) -> Double {
    let i = x.rounded(.down), f = x - i, u = f * f * (3 - 2 * f)
    return lerp(hsh(i, s), hsh(i + 1, s), u)
}
/// Uint8ClampedArray store: clamp, round half to even.
@inline(__always) func byte(_ v: Double) -> UInt8 {
    if !(v > 0) { return 0 }
    if v >= 255 { return 255 }
    return UInt8(v.rounded(.toNearestOrEven))
}

public enum Palette: String, CaseIterable { case day, gold }

public struct PaletteColors {
    public let sky: [RGB], cloud: [RGB], sea: [RGB], face: [RGB], dash: [RGB], flat: [RGB], foam: [RGB]
    public let ink: RGB, sun: RGB, glint: RGB
    public let ramp: [RGB]
    static let day = PaletteColors(
        sky: ["#7EC8F0", "#9ED6F4", "#C2E6F8", "#E4F5FC"].map(hexRGB), cloud: ["#FFFFFF", "#D8EEF8"].map(hexRGB),
        sea: ["#2160A8", "#2C74BC", "#3B8ACB"].map(hexRGB),
        face: ["#0F2E5C", "#143E78", "#1A5194", "#2366AE", "#2F7EC4", "#4096D4", "#58AEE0"].map(hexRGB),
        dash: ["#6CC0EA", "#9AD8F2", "#2A6AB0"].map(hexRGB), flat: ["#3C9AD6", "#58B2E2", "#7CC8EC"].map(hexRGB),
        foam: ["#FFFFFF", "#E6FBFF", "#A8E8F8", "#5FB6E6"].map(hexRGB), ink: hexRGB("#0B2448"), sun: hexRGB("#FFF6D0"), glint: hexRGB("#E6FBFF"),
        ramp: ["#0A2550", "#0E3366", "#13437C", "#185590", "#1C68A0", "#217BAE", "#2A8FB9", "#38A3C2", "#4FB7CB", "#70CAD4", "#98DCE0"].map(hexRGB))
    static let gold = PaletteColors(
        sky: ["#56688A", "#A8707A", "#E08A5C", "#F4B46A"].map(hexRGB), cloud: ["#F6C27A", "#D9806A"].map(hexRGB),
        sea: ["#2A3F66", "#34587A", "#3F6E86"].map(hexRGB),
        face: ["#132A44", "#183652", "#1F4762", "#285A72", "#346E80", "#46848C", "#5E9A98"].map(hexRGB),
        dash: ["#F4C47A", "#FFE6A8", "#2C4C66"].map(hexRGB), flat: ["#4A7E8C", "#5E9294", "#7AA8A0"].map(hexRGB),
        foam: ["#FFF4DC", "#F2E2C8", "#B8C8C8", "#7A98A4"].map(hexRGB), ink: hexRGB("#101E34"), sun: hexRGB("#FFF2B0"), glint: hexRGB("#FFE6A8"),
        ramp: ["#0F1C30", "#13253C", "#183048", "#1E3D54", "#264B60", "#30596A", "#3E6874", "#52797C", "#6A8C84", "#86A08C", "#A8B896"].map(hexRGB))
    public static func of(_ p: Palette) -> PaletteColors { p == .day ? day : gold }
}

/// Break types: how far and how thick the lip throws.
public enum BreakKind: String, CaseIterable {
    case point, reef, beach
    var reach: Double { switch self { case .point: return 1.0; case .reef: return 1.32; case .beach: return 0.86 } }
    var thick: Double { switch self { case .point: return 1.0; case .reef: return 1.3; case .beach: return 0.9 } }
}

/// One cross-section of the wave at X. pts: (z, y, region, arc distance from the lip tip, normal y, normal z).
/// Regions: 0 flats, 1 back of the wave, 2 face, 3 crest and lip top, 4 lip underside (barrel ceiling).
public struct Section {
    public struct Pt { public let z, y: Double; public let reg: Int; public let w, ny, nz: Double }
    public let pts: [Pt]
    public let ph, raw, h, fw, q, tz, ty: Double
    public let FT: V2
}

public struct Camera {
    public var x = 0.0, y = 5.6, z = 2.0, yaw = 0.38, pitch = 0.31, F = 160.0
    public var cx = Double(World.W) / 2, cy = Double(World.H) * 0.40
    var f = V3(1, 0, 0), r = V3(0, 0, -1), u = V3(0, 1, 0)
    public mutating func basis() {
        let t = pitch, p2 = yaw, ct = cos(t), st = sin(t), cp = cos(p2), sp = sin(p2)
        f = V3(ct * cp, -st, -ct * sp); r = V3(-sp, 0, -cp); u = V3(st * cp, ct, -st * sp)
    }
    /// Screen x, y (down) and depth, or nil behind the near plane.
    @inline(__always) public func proj(_ x0: Double, _ y0: Double, _ z0: Double) -> V3? {
        let dx = x0 - x, dy = y0 - y, dz = z0 - z
        let zc = dx * f.x + dy * f.y + dz * f.z
        if zc < 0.2 { return nil }
        return V3(cx + F * (dx * r.x + dy * r.y + dz * r.z) / zc, cy - F * (dx * u.x + dy * u.y + dz * u.z) / zc, zc)
    }
}

public final class World {
    /// The internal art-pixel grid. 130 x 282 is the approved look; the graphics evaluation (WS05 GPU branch) sets other
    /// sizes before creating a scene to measure the CPU renderer at 1.5x, 2x and 3x. Set it before any World exists.
    public static var W = 130, H = 282
    /// Camera focal length scale for a grid other than 130 wide (1 for the approved look, so its pixels are unchanged).
    public static var pixelScale: Double { Double(W) / 130 }
    public let W = World.W, H = World.H
    // wave size drives everything: height, how long a section takes to pitch, how fast the break peels
    public private(set) var waveFt = 6.0, H0 = 3.0, LP = 4.2, PEEL = 6.0, SZ = 1.0
    /// The break point: sections with X < Xb are pitching or broken.
    public var Xb = 0.0
    public var kind = BreakKind.point { didSet { resetFW() } }
    public var palette = Palette.day { didSet { pal = PaletteColors.of(palette) } }
    /// How hollow the lip throws at X, 0..1 (1 on the sections the rules make barrels): the lip pitches further out and
    /// holds its height longer, so there is real room under it. This is the wave's shape, not a scaled rider or tube.
    public var hollowAt: ((Double) -> Double)? = nil
    /// 0..1, how open the barrel's mouth is at X (1 over the last metres before the rules' tube ends, 0 deeper in):
    /// there the curtain lifts and pulls back so the view down the line shows a ring of open water and sky.
    public var mouthAt: ((Double) -> Double)? = nil
    public var hollowReach = 0.75, hollowHold = 0.3
    /// Barrel anticipation (Jack 2026-12-12): 0..1, how much the wave at X belongs to a barrel section the wave record
    /// lays out (RideAdapter.formingAt, from FreeSim.barrelZones). Fixed in X before the ride. Ahead of the break it
    /// develops as the break point nears: within formingLeadWU the face steepens and stands taller, the wall turns
    /// concave, the trough deepens, the crest thickens and, close to the break, starts to lean forward. Nothing covers the
    /// rider here: the lip only throws where the rules throw it (hollowAt). Nil = today's wave.
    public var formingAt: ((Double) -> Double)? = nil
    /// How far ahead of the break point the forming shows (world units); the adapter sets it from the peel speed.
    public var formingLeadWU = 40.0
    /// The forming look at full development (multipliers, as WaveLookK).
    public static var formingLook: WaveLookK = { var k = WaveLookK(); k.height = 1.08; k.steep = 1.5; k.reach = 1.15; k.thick = 1.45; k.crumble = 0; return k }()
    /// 0..1, eased up while the rules have the surfer in the tube (RideAdapter): the barrel span's lip is thrown over
    /// the tube ahead of the break point too. 0 = the approved shape (only the break point pitches).
    public var tubePitch = 0.0
    /// Readable sections (WaveShape): the composed wave's section looks along X. Nil keeps the approved shape exactly.
    /// Inside the rules' barrel span (hollowAt) the look eases back to neutral so the tube room stays the rules' own.
    public var shape: WaveShape? = nil { didSet { resetFW() } }
    /// Readable crest (integrated review 2026-12-10: "the crest is a thin dark line"): the crest's silhouette is drawn as a
    /// light lip edge instead of ink, and ahead of the break a light feathered band along the crest grows as the section
    /// steepens toward pitching, so the pocket, the shoulder and the lip to come read at a glance. Off keeps the approved
    /// look exactly; the game turns it on with the wave design (behind the same flag) until the owner approves it.
    public var readableCrest = false
    /// Free movement (Jack 2026-12-11): the default wave is a big, open, forgiving face with a soft crumbling lip, and
    /// it only pitches where the rules throw a barrel (hollowAt). These multiply each section's look (steep and reach
    /// as factors, crumble as a floor, height as a factor) outside the hollow span. Nil keeps the approved shape.
    public var openFace: WaveLookK? = nil { didSet { resetFW() } }
    /// The land behind the break: Newport's hazy headland, or Lower Trestles (sandstone bluffs topped with coastal sage
    /// scrub, the cobblestone beach, the railroad trestle over San Mateo Creek with reeds in the creek mouth).
    public var scenery = Scenery.newport
    public enum Scenery: String { case newport, trestles }
    private(set) var pal = PaletteColors.of(.day)
    /// Water circulation, slow surface motion and the clock in ms (flowT, propT, tms in the reference).
    public var flowT = 0.0, propT = 0.0, tms = 0.0
    public var cam = Camera()
    public var buf: [UInt8]
    public var zbuf: [Float]
    var rbuf: [UInt8]
    public private(set) var horizonY = 60
    var fwCache: [Int: Double] = [:]
    /// Flat memo of FWX around where the frame first asks (a dictionary lookup per pixel was most of drawWave's cost).
    var fwFlat = [Double](repeating: .nan, count: 1024), fwBase: Int? = nil
    func resetFW() {
        fwCache.removeAll()
        if fwBase != nil { for i in 0..<fwFlat.count { fwFlat[i] = .nan }; fwBase = nil }
    }
    /// The silhouette mask, kept between frames.
    var silBuf = [Bool](repeating: false, count: World.W * World.H)
    static let BAYER: [Double] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5].map { ($0 + 0.5) / 16 }
    static let SHOW_PH = 1.35
    /// Points along the lip's outer surface and along its underside (the old look had 6 and 5: a faceted roof).
    static let LIP_N = 10, UNDER_N = 12
    /// The curling lip (barrel overhaul, 2026-12-10). false = the build 5 roof, for before/after films.
    public static var curlLip = true
    /// How far a barrel section (hollowAt) is pitched at least, as a phase: 0.6 = thrown out and open, tip still high.
    static let hollowPitch = 0.6
    static let FOAM: UInt8 = 5
    static let LIGHT: V3 = { let v = V3(-0.25, 0.75, 0.6); return v / len(v) }()

    public init() {
        buf = Array(repeating: 0, count: World.W * World.H * 4)
        zbuf = Array(repeating: 0, count: World.W * World.H)
        rbuf = Array(repeating: 0, count: World.W * World.H)
        cam.basis()
    }

    public func setSize(_ ft: Double) {
        waveFt = ft; H0 = ft * 0.5; LP = 1.4 * H0; PEEL = 6.0 * (H0 / 3).squareRoot(); SZ = 0.45 + 0.55 * pow(H0 / 3, 1.1)
        resetFW()
    }
    /// Per-frame memo of the face widths (the reference clears it every frame).
    public func newFrame() { resetFW() }

    @inline(__always) func put(_ x: Int, _ y: Int, _ c: RGB) {
        if x < 0 || y < 0 || x >= W || y >= H { return }
        let i = (y * W + x) * 4
        buf[i] = byte(c.x); buf[i + 1] = byte(c.y); buf[i + 2] = byte(c.z); buf[i + 3] = 255
    }

    // MARK: geometry

    /// Lifecycle phase: < 0 ahead (swell, shoulder, steepening), 0 pocket, 0..1 lip pitching, 1 impact.
    @inline(__always) func rawPhase(_ X: Double) -> Double { (Xb - X) / LP }

    public func section(_ X: Double) -> Section {
        let hl = hollowAt.map { min(1, max(0, $0(X))) } ?? 0
        // Inside the rules' barrel span the lip is thrown over the whole tube, also ahead of the break point (a barrel
        // section pitches before it closes): otherwise a surfer deep in the rules' tube rides under open sky.
        let raw0 = rawPhase(X), pitchPh = hl * World.hollowPitch * tubePitch
        // A soft max: the thrown span eases into the unpitched shoulder instead of meeting it in a crease.
        let sk = World.curlLip ? 0.6 * min(1, pitchPh / 0.2) : 0
        let ph = min(World.SHOW_PH, 0.5 * (raw0 + pitchPh + ((raw0 - pitchPh) * (raw0 - pitchPh) + sk * sk).squareRoot()))
        let ahead = ph < 0 ? 1 + 0.16 * sin(X * 0.13) * sstep(-ph / 2) : 1
        var K = shape?.at(X) ?? WaveLookK()
        if let o = openFace {
            K.steep *= o.steep; K.reach *= o.reach; K.height *= o.height; K.thick *= o.thick; K.crumble = max(K.crumble, o.crumble)
        }
        // Forming (barrel anticipation): development D of the section at X toward its barrel, by how near the break is.
        var D = 0.0, pre = 0.0
        if let fa = formingAt {
            let f = min(1, max(0, fa(X)))
            // Ahead of the break it builds as the break nears; behind it (pitching) the rules' own barrel (hollowAt) is
            // the only throw, so the forming look hands over within half a phase and never throws a lip the rules don't.
            if f > 0 { let toBreak = X - Xb; D = f * (toBreak <= 0 ? max(0, 1 - 2 * raw0) : sstep(1 - toBreak / max(1, formingLeadWU))) }
            if D > 0 { K = WaveLookK.mix(K, World.formingLook, D) }
            // the crest only starts to lean out over the last stretch before the break (about a second at the peel)
            if raw0 < 0 { pre = D * sstep((raw0 + 2.2) / 2.2) } else if D > 0 { pre = D }
        }
        if hl > 0 { K = WaveLookK.mix(K, WaveLookK(), hl) }
        var h: Double, fw: Double, q = 0.0
        if ph < 0 { h = H0 * K.height * (0.3 + 0.7 * exp(ph * 0.22)) * ahead; fw = h * (0.85 / K.steep + 1.9 * (1 - exp(ph * 0.3))) }
        else { h = H0 * K.height; fw = h * 0.85 / K.steep; q = min(1, ph) }
        let org = vn(X * 0.55, 11), reach = (0.62 + 0.22 * org) * H0 * kind.reach * (1 + hollowReach * hl) * K.reach * (1 - 0.55 * K.crumble)
        let lean = ph < 0 ? 0.16 * h * pre : 0                       // the forming crest leaning out (not a thrown lip)
        let tz = reach * sstep(min(1, q * 1.45)) + lean, ty = h * (1 - q * q * (1 - hollowHold * hl) * (1 + 0.3 * K.crumble)) - 0.05 * lean
        let thick = max((0.1 + 0.08 * vn(X * 0.8, 23)) * h * sstep(q * 3) * kind.thick * K.thick, ph < 0 ? 0.55 * lean : 0)
        // A forming wall is concave: steeper at the top, the trough scooped out below it.
        let cv = D * (raw0 < 0 ? sstep((raw0 + 4) / 4) : 1)
        let crest = V2(0, h), FT = V2(0.12 * h * (1 - 0.45 * cv), (0.78 + 0.08 * cv) * h)
        var P: [(Double, Double, Int)] = []
        P.reserveCapacity(34)
        P.append((-40 * H0, 0, 1)); P.append((-12 * H0, 0, 1)); P.append((-2.4 * h, 0, 1)); P.append((-1.3 * h, 0.35 * h, 1)); P.append((-0.55 * h, 0.82 * h, 1))
        P.append((crest.x, crest.y, 3))
        if World.curlLip {
            // Barrel overhaul (owner 2026-12-10): the lip is one curling sheet, not a roof. Outer surface: a cubic thrown
            // forward and up off the crest, falling onto the tip. Inner surface: from the tip up the curtain, along a
            // vaulted ceiling and down into the face at FT with the face's own slope, so the inner wall, ceiling and
            // curtain are one continuous curve around a real chamber. The face (FT to fw) is untouched: it is where the
            // rules put the surfer (RideScene.faceFrame).
            // A hollow lip throws further out and taller, so its curtain can fall all the way to the water (a water wall
            // opposite the face, a ring around the mouth) without closing in on the surfer.
            let mo = hl * (mouthAt.map { min(1, max(0, $0(X))) } ?? 0)
            let hc = hl * sstep(q * 1.6) * (1 - mo)
            let tzC = tz * (1 + 0.45 * hc - 0.05 * mo), tyC = max(0.02 * h + thick, ty * (1 - 0.7 * hc)) + 0.45 * h * mo
            let u = sstep(min(1, q * 2.2)), lift = h * (0.06 + 0.18 * hl + 0.30 * mo) * u, drop = h - tyC
            let T = V2(tzC + 0.25 * thick, tyC)
            let P1 = V2(crest.x + 0.45 * tzC, h + lift * 1.6), P2 = V2(T.x + 0.05 * tzC, T.y + 0.7 * drop + lift)
            for i in 1...World.LIP_N { let b = bez3(crest, P1, P2, T, Double(i) / Double(World.LIP_N)); P.append((b.x, b.y, 3)) }
            P.append((T.x - 0.15 * thick, T.y - 0.6 * thick, 3))
            let S = V2(T.x - thick * 0.9, T.y - 0.3 * thick)
            var dz = fw - FT.x, dy = -2 * FT.y
            let dl = max(1e-6, hypot(dz, dy)); dz /= dl; dy /= dl
            let k2 = 0.38 * h * u + 0.12 * h
            let Q1 = V2(S.x + 0.02 * tzC, S.y + 0.62 * drop + lift - thick * 2.2 + 0.30 * h * mo), Q2 = V2(FT.x - dz * k2, FT.y - dy * k2)
            for i in 1...World.UNDER_N {
                let b = bez3(S, Q1, Q2, FT, Double(i) / Double(World.UNDER_N))
                P.append((b.x, b.y, q > 0.02 ? 4 : 2))
            }
        } else {
            for i in 1...World.LIP_N {
                let t = Double(i) / Double(World.LIP_N), a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t
                P.append((a * crest.x + b * tz * 0.85 + c * tz, a * crest.y + b * (h * 1.08) + c * ty, 3))
            }
            P.append((tz + thick * 0.3, ty - thick, 3))
            for i in 1...World.UNDER_N {
                let t = Double(i) / Double(World.UNDER_N), a = (1 - t) * (1 - t), b = 2 * (1 - t) * t, c = t * t, sz = tz - thick * 0.2, sy = ty - thick
                P.append((a * sz + b * (sz * 0.55 + FT.x * 0.45) + c * FT.x, a * sy + b * (sy * 0.2 + FT.y * 0.75) + c * FT.y, q > 0.02 ? 4 : 2))
            }
        }
        for i in 1...9 { let s = Double(i) / 9; P.append((FT.x + (fw - FT.x) * s, FT.y * (1 - s) * (1 - s), 2)) }
        P.append((fw + 0.5 * h, -0.035 * h * (1 + 1.4 * cv), 2)); P.append((fw + 1.2 * h, -0.05 * h * (1 + 1.4 * cv), 2)); P.append((fw + 2.4 * h, -0.025 * h, 0)); P.append((fw + 4.5 * h, 0, 0))
        P.append((fw + 9 * H0, 0, 0)); P.append((fw + 20 * H0, 0, 0)); P.append((fw + 45 * H0, 0, 0))
        let tipI = 6 + World.LIP_N
        var w = Array(repeating: 0.0, count: P.count)
        for i in (tipI + 1)..<P.count { w[i] = w[i - 1] + hypot(P[i].0 - P[i - 1].0, P[i].1 - P[i - 1].1) }
        for i in stride(from: tipI - 1, through: 0, by: -1) { w[i] = w[i + 1] + hypot(P[i].0 - P[i + 1].0, P[i].1 - P[i + 1].1) }
        var out: [Section.Pt] = []
        out.reserveCapacity(P.count)
        for i in 0..<P.count {
            let a = P[max(0, i - 1)], b = P[min(P.count - 1, i + 1)]
            var dz = b.0 - a.0, dy = b.1 - a.1
            let lraw = hypot(dz, dy), l = lraw == 0 ? 1 : lraw
            dz /= l; dy /= l
            var ny = dz
            let nz = -dy
            if P[i].2 == 4 { ny = -abs(ny) }
            out.append(Section.Pt(z: P[i].0, y: P[i].1, reg: P[i].2, w: w[i], ny: ny, nz: nz))
        }
        return Section(pts: out, ph: ph, raw: rawPhase(X), h: h, fw: fw, q: q, tz: tz, ty: ty, FT: FT)
    }

    /// The tube at X for cameras and checks (read-only, from the same section the renderer draws), or nil where the
    /// lip isn't thrown. The chamber is approximated by the ellipse between the back wall (the face top, FT) and the
    /// inside of the curtain, from the water up to the ceiling's highest point. A point inside this ellipse shrunk by
    /// about 15% is in air, not water.
    public struct TubeShape: Equatable {
        /// Ellipse centre (z across the wave, y up) and semi-axes: a across, b up (world units).
        public let cz, cy, a, b: Double
        /// The lip tip (where the curtain meets the water when it closes).
        public let tipZ, tipY: Double
        /// Clear height of the mouth under the tip, and the ceiling's highest point.
        public let opening, ceiling: Double
        /// 0..1: how far the lip has pitched (the section's q).
        public let coverage: Double
        /// Hollow enough to ride in: thrown, with room under the tip.
        public let open: Bool
    }

    public func tube(_ X: Double) -> TubeShape? {
        let S2 = section(X)
        guard S2.q >= 0.08, let first = S2.pts.firstIndex(where: { $0.reg == 4 }) else { return nil }
        let tip = S2.pts[first - 1]
        var ceil = 0.0
        for p in S2.pts[first...] where p.reg == 4 { ceil = max(ceil, p.y) }
        let back = S2.FT.x, inner = max(back + 0.2, S2.pts[first].z)
        let a = (inner - back) / 2, b = max(0.1, ceil / 2)
        let opening = max(0, tip.y)
        return TubeShape(cz: back + a, cy: b, a: a, b: b, tipZ: tip.z, tipY: tip.y, opening: opening, ceiling: ceil,
                         coverage: min(1, S2.q), open: opening > 0.22 * S2.h && ceil > 0.45 * S2.h)
    }

    /// The X of the tube's mouth down the line from `fromX` (the first section ahead that isn't thrown), within 40 units.
    public func tubeExit(fromX X0: Double) -> Double? {
        guard tube(X0) != nil else { return nil }
        var X = X0
        while X < X0 + 40 { X += 0.25; if tube(X) == nil { return X } }
        return nil
    }

    func FWX(_ X: Double) -> Double {
        let k = Int(jround(X * 4))
        if fwBase == nil { fwBase = k - 256 }
        let j = k - fwBase!
        if j >= 0 && j < fwFlat.count {
            let m = fwFlat[j]
            if !m.isNaN { return m }
            let v = section(Double(k) / 4).fw
            fwFlat[j] = v
            return v
        }
        if let v = fwCache[k] { return v }
        let v = section(Double(k) / 4).fw
        if fwCache.count > 4000 { fwCache.removeAll() }
        fwCache[k] = v
        return v
    }

    // MARK: shading

    /// One continuous ocean value per pixel mapped through the 11-tone ramp with a 4x4 ordered dither; foam returns early.
    func water(_ px: Int, _ py: Int, _ reg: Int, _ X: Double, _ w: Double, _ z: Double, _ y: Double, _ ny: Double, _ nz: Double,
               _ ph: Double, _ raw: Double, _ dist: Double) -> (RGB, Bool) {
        let p = pal, R = p.ramp, bay = World.BAYER[(py & 3) * 4 + (px & 3)]
        let fog = min(1, dist / 70)
        // Close to the lens a world-sized texture cell covers many art pixels (big checker blocks at 10-12 ft): the
        // curling lip's water and foam cells get finer near the camera so they stay about pixel-sized.
        let zm = World.curlLip ? min(3, max(1, (8 / max(1, dist)).rounded(.down))) : 1   // capped: chunky pixel foam, not static
        let und = sin(X * 0.45 + z * 0.3 - propT * 1.3) * 0.5 + sin(X * 0.21 - z * 0.52 + propT * 0.8) * 0.5
        let lam = max(0, ny * World.LIGHT.y + nz * World.LIGHT.z) + und * 0.06 * (reg == 0 ? 1 : 0.3)
        let fwh = FWX(X)
        var v = reg == 0 ? 5.5 + lam * 0.6 - 2.0 * exp(-max(0, z - fwh) / 2.6) : 2.3 + lam * 1.2
        if reg == 2 || reg == 3 { v += max(0, y) / H0 * (reg == 3 && ph > 0 ? 3.0 : 4.4) }
        if reg == 2 {
            // The face eases into the trough's shading across a band around the foot instead of switching at it: a
            // hard switch drew a long straight seam under the surfer (QA 2026-12-11, faceted face).
            let t = World.curlLip ? sstep((z - fwh) / (0.6 * H0) + 0.5) : (z > fwh ? 1 : 0)
            if t > 0 { v = lerp(v, 5.5 + lam * 0.6 - 2.0 * exp(-max(0, z - fwh) / 2.6) + min(0, y) * 4, t) }
        }
        if reg == 1 { v = 3.2 + lam * 1.4 - (z < -2 ? 0.5 : 0) }
        if reg == 4 { v = 0.4 + max(0, y) / H0 * 1.2 }
        // Light at the end of the tube: past the mouth (World.mouthAt) the open face and water ahead are lit, so the
        // exit reads as a bright opening ringed by the darker curl, not a window cut in a wall.
        if World.curlLip, let mA = mouthAt, (reg == 0 || reg == 2) {
            let m = min(1, max(0, mA(X))), hX = hollowAt.map { min(1, max(0, $0(X))) } ?? 0
            if m > 0 { v += 1.3 * m * (1 - hX) * (1 - fog) }
            // Water seen under the lifted curtain sits in the curl's shadow: no pale flat wedge beside the rider.
            if reg == 0 && hX > 0 { v -= 1.4 * hX * (1 - fog) }
        }
        if World.curlLip && ph > 0 {
            let th = sstep(min(1, ph) * 2)
            // The thrown lip is a sheet of water lit from above, not a white slab: shade it by its normal, with the
            // top of the curl brightest. The curtain near the tip glows (thin water, light through it). The face under
            // the lip, the chamber's back wall, sits in the lip's shadow.
            if reg == 3 { v = 2.6 + lam * 1.4 + max(0, y) / H0 * 0.6 }
            // Ceiling: bright where the curtain is thin (near the tip), darkest at the vault, lighter again as it turns
            // down into the back wall: the curvature reads from inside.
            if reg == 4 { v = 0.4 + 2.8 * exp(-w / (0.3 * H0)) * th + 1.4 * sstep((w - 0.9 * H0) / (1.1 * H0)) + max(0, y) / H0 * 0.3 }
            if reg == 2 && y > 0.05 { v -= 1.9 * th * min(1, y / (0.45 * H0)) }   // deeper toward the back wall
        }
        if reg == 2 || reg == 3 || reg == 4 {
            let laneF = X * 7 * zm, lane = laneF.rounded(.down), thin = laneF - lane < (World.curlLip && ph > 0 ? 0.2 : 0.36)
            let spd = 0.8 + 0.5 * hsh(lane, 5), segL = 0.45 + max(0, y) * 0.14
            let k = (w + flowT * spd) * zm / segL, sk = k.rounded(.down), fr = k - sk, sv = hsh(lane, sk)
            let near = sstep(1 + ph * 1.2) * (0.35 + 0.65 * min(1, max(0, y) / (0.9 * H0)))
            if thin && fr < 0.7 && sv > 0.82 - 0.3 * near { v += 1.5 + near }
            // Water running up the back wall and over the ceiling: steady moving streaks overhead inside the tube.
            if World.curlLip && reg == 4 && thin && fr < 0.55 && sv > 0.55 { v += 1.3 }
            if thin && sv < 0.04 { v -= 1.2 }
        }
        // Surface ripples: the face fades them out going up instead of cutting them off at a fixed height (a contour seam).
        let rg = reg == 2 ? (World.curlLip ? sstep((0.4 - y) / 0.3) : (y < 0.25 ? 1 : 0)) : 1
        if reg == 0 || reg == 1 || (reg == 2 && rg > 0) {
            let rz = z * 2.2 - propT * 2 + sin(X * 0.7) * 0.6, rp = rz - rz.rounded(.down)
            let dens = 1 - fog * 0.9, cell = hsh((X * (1.6 - fog)).rounded(.down), rz.rounded(.down))
            let xs2 = X * (1.6 - fog) - (X * (1.6 - fog)).rounded(.down)
            if rp < 0.18 && xs2 < 0.45 && cell < 0.45 * dens * rg { v += 1.4 * dens }
            if rp > 0.55 && rp < 0.65 && cell > 1 - 0.15 * rg { v -= 0.8 * dens }
        }
        v = lerp(v, 5.3, fog * 0.75)
        let c = R[max(0, min(R.count - 1, Int((v + (bay - 0.5) * 0.35).rounded(.down))))]
        if reg == 3 && readableCrest && ph < 0 {
            // steepening ahead: a feathered light band on the crest, wider and brighter as the section nears pitching
            let st = sstep(1 + ph / 1.6), band = (0.25 + 0.85 * st) * H0 / 3
            if w < band {
                let n = hsh((X * 7).rounded(.down), ((w + flowT * 0.4) * 11).rounded(.down))
                if n < 0.35 + 0.6 * st { return (n < 0.25 * st ? p.foam[1] : n < 0.5 * st + 0.1 ? p.foam[2] : R[min(R.count - 1, 9 + (n < 0.5 ? 1 : 0))], false) }
            }
        }
        if World.curlLip && reg == 4 && ph > 0, let mA = mouthAt {
            // The mouth's rim: the inside of the lip near the tip feathers white as the curtain opens toward the exit.
            let m = min(1, max(0, mA(X))) * (hollowAt.map { min(1, max(0, $0(X))) } ?? 0)
            if m > 0.15 && w < (0.06 + 0.22 * m) * H0 {
                let n = hsh((X * 6 * zm).rounded(.down), ((w + flowT * 0.6) * 9 * zm).rounded(.down))
                if n > 0.75 - 0.4 * m * (1 - w / ((0.06 + 0.22 * m) * H0)) { return (n > 0.85 ? p.foam[0] : p.foam[1], true) }
            }
        }
        // Free movement's crumbling sections (openFace, outside the rules' hollow spans): the breaking lip spills as
        // whitewater down the top of the face instead of throwing a dark curl, so a crumbling section never reads as a barrel.
        if let o = openFace, ph > 0, reg == 2 || reg == 3 || reg == 4 {
            let hX = hollowAt.map { min(1, max(0, $0(X))) } ?? 0
            let cr = max(o.crumble, shape?.at(X).crumble ?? 0) * (1 - hX)
            if cr > 0.3 {
                let spill = cr * (0.3 + 0.45 * min(1, ph))
                if reg != 2 || y > H0 * (1 - spill) {
                    let n = hsh((X * 5 * zm).rounded(.down), ((w + z + flowT * 0.9) * 6 * zm).rounded(.down))
                    let keep = reg == 2 ? 0.25 + 0.6 * (1 - (y / H0 - (1 - spill)) / max(0.05, spill)) : 0.12
                    if n > keep * (1.3 - cr) { return (n > 0.8 ? p.foam[0] : n > 0.5 ? p.foam[1] : p.foam[2], true) }
                }
            }
        }
        if reg == 3 {
            // The curling lip keeps a thin feathered white edge at its tip; the build 5 roof had a broad foam sheet.
            let edge = ph < 0 ? sstep(1 + ph / 0.5) * 0.18
                : World.curlLip ? (0.10 + 0.16 * min(1, ph) + 0.12 * vn(X * 1.4, 31)) * H0 / 3
                : 0.22 + 0.55 * min(1, ph) + 0.25 * vn(X * 1.4, 31)
            if w < edge {
                let n = hsh((X * 6 * zm).rounded(.down), ((w + flowT * 0.6) * 9 * zm).rounded(.down))
                if (ph >= 0 && (!World.curlLip || n > 0.3)) || n > 0.55 { return (n > 0.5 ? p.foam[0] : p.foam[1], true) }
            }
            if ph > 0.05 && w < edge + (World.curlLip ? 0.25 * H0 / 3 : 0.35) {
                let n = hsh((X * 8 * zm).rounded(.down), ((w + flowT) * 7 * zm).rounded(.down))
                if n > 0.7 { return (p.foam[2], true) }
            }
        }
        if raw > 1 && (reg == 0 || reg == 2) && y < 0.4 {
            let age = min(raw, World.SHOW_PH) - 1, z0 = H0 * 0.95, spread = z0 + age * 1.6 * H0 + 0.4
            if z > z0 - 0.5 && z < spread {
                let fz = (z - (z0 - 0.5)) / (spread - z0 + 0.5)
                let n = vn(X * 2.2, 41 + (z * 2.5).rounded(.down)) * 0.6 + hsh((X * 5 * zm).rounded(.down), ((z * 5 - propT * 3) * zm).rounded(.down)) * 0.45
                let keep = 0.35 + age * 0.9 + fz * 0.35
                if n > keep { return (n > keep + 0.3 ? p.foam[0] : n > keep + 0.12 ? p.foam[1] : p.foam[2], true) }
            }
        }
        return (c, false)
    }

    /// A projected vertex: screen x, y, depth, then the attributes interpolated across the triangle.
    struct Vtx { var sx, sy, zc, X, w, z, y: Double; var reg: Int; var ny, nz, ph, raw: Double; var ok = true }

    /// A triangle with a corner behind the camera's near plane: cut it at the plane (attributes interpolated in the
    /// world) and draw what is in front.
    func clipTri(_ a: Vtx, _ b: Vtx, _ c: Vtx) {
        let nearZ = 0.25
        @inline(__always) func depth(_ v: Vtx) -> Double { (v.X - cam.x) * cam.f.x + (v.y - cam.y) * cam.f.y + (v.z - cam.z) * cam.f.z }
        @inline(__always) func mix(_ p: Vtx, _ q: Vtx, _ t: Double) -> Vtx? {
            let X = p.X + (q.X - p.X) * t, y = p.y + (q.y - p.y) * t, z = p.z + (q.z - p.z) * t
            guard let pr = cam.proj(X, y, z) else { return nil }
            return Vtx(sx: pr.x, sy: pr.y, zc: pr.z, X: X, w: p.w + (q.w - p.w) * t, z: z, y: y, reg: p.reg,
                       ny: p.ny + (q.ny - p.ny) * t, nz: p.nz + (q.nz - p.nz) * t, ph: p.ph + (q.ph - p.ph) * t, raw: p.raw + (q.raw - p.raw) * t)
        }
        let vs = [a, b, c], ds = vs.map(depth)
        var poly: [Vtx] = []
        for i in 0..<3 {
            let p = vs[i], q = vs[(i + 1) % 3], dp = ds[i], dq = ds[(i + 1) % 3]
            if dp >= nearZ, let v = mix(p, p, 0) { poly.append(v) }
            if (dp >= nearZ) != (dq >= nearZ), let v = mix(p, q, (nearZ - dp) / (dq - dp)) { poly.append(v) }
        }
        if poly.count < 3 { return }
        for i in 1..<(poly.count - 1) { tri(poly[0], poly[i], poly[i + 1]) }
    }

    func tri(_ a: Vtx, _ b: Vtx, _ c: Vtx) {
        let minX = max(0, Int(min(a.sx, b.sx, c.sx).rounded(.down))), maxX = min(W - 1, Int(max(a.sx, b.sx, c.sx).rounded(.up)))
        let minY = max(0, Int(min(a.sy, b.sy, c.sy).rounded(.down))), maxY = min(H - 1, Int(max(a.sy, b.sy, c.sy).rounded(.up)))
        let den = (b.sy - c.sy) * (a.sx - c.sx) + (c.sx - b.sx) * (a.sy - c.sy)
        if abs(den) < 1e-6 || minX > maxX || minY > maxY { return }
        let reg = a.reg
        for y in minY...maxY { for x in minX...maxX {
            let px = Double(x) + 0.5, py = Double(y) + 0.5
            let l1 = ((b.sy - c.sy) * (px - c.sx) + (c.sx - b.sx) * (py - c.sy)) / den
            let l2 = ((c.sy - a.sy) * (px - c.sx) + (a.sx - c.sx) * (py - c.sy)) / den
            let l3 = 1 - l1 - l2
            if l1 < -1e-4 || l2 < -1e-4 || l3 < -1e-4 { continue }
            let i1 = l1 / a.zc, i2 = l2 / b.zc, i3 = l3 / c.zc, zc = 1 / (i1 + i2 + i3), k = y * W + x
            if zc >= Double(zbuf[k]) { continue }
            zbuf[k] = Float(zc)
            let (col, foam) = water(x, y, reg, (a.X * i1 + b.X * i2 + c.X * i3) * zc, (a.w * i1 + b.w * i2 + c.w * i3) * zc,
                                    (a.z * i1 + b.z * i2 + c.z * i3) * zc, (a.y * i1 + b.y * i2 + c.y * i3) * zc,
                                    (a.ny * i1 + b.ny * i2 + c.ny * i3) * zc, (a.nz * i1 + b.nz * i2 + c.nz * i3) * zc,
                                    (a.ph * i1 + b.ph * i2 + c.ph * i3) * zc, (a.raw * i1 + b.raw * i2 + c.raw * i3) * zc, zc)
            rbuf[k] = foam ? World.FOAM : UInt8(reg)
            put(x, y, col)
        } }
    }

    public func drawWave() {
        for i in 0..<zbuf.count { zbuf[i] = 1e9 }
        for i in 0..<rbuf.count { rbuf[i] = 255 }
        // Slices march away from the camera along X in the direction it looks; looking across the wave (a camera ahead
        // of the surfer looking back into the tube) they march both ways, so the wave behind the camera X is there too.
        let cx = cos(cam.yaw)
        let dirs: [Double] = abs(cx) < 0.35 ? [1, -1] : [cx >= 0 ? 1 : -1]
        // Every slice vertex keeps its world point; one behind the near plane has no screen position (ok false).
        func rowAt(_ X: Double) -> [Vtx] {
            let S2 = section(X)
            return S2.pts.map { v in
                let pr = cam.proj(X, v.y, v.z)
                return Vtx(sx: pr?.x ?? 0, sy: pr?.y ?? 0, zc: pr?.z ?? 0, X: X, w: v.w, z: v.z, y: v.y, reg: v.reg, ny: v.ny, nz: v.nz,
                           ph: S2.ph, raw: S2.raw, ok: pr != nil)
            }
        }
        for dir in dirs {
        // The march starts one slice behind the camera's X (marching both ways, from the other pass's first slice) and
        // triangles that cross the near plane are clipped, not dropped: dropping them left flat triangles of the sea
        // backdrop at the foot of the frame where the face passes under the camera (QA 2026-12-11, faceted face).
        var prev: [Vtx]? = dirs.count > 1 ? (dir < 0 ? rowAt(cam.x + 0.6) : nil) : rowAt(cam.x - dir * 0.6)
        for i in 0..<(dirs.count > 1 ? 64 : 84) {
            let X = cam.x + dir * (0.6 + 0.05 * pow(Double(i), 1.74))
            let row = rowAt(X)
            if let prev = prev {
                for j in 0..<(row.count - 1) {
                    var A = prev[j], B = prev[j + 1], C = row[j], D = row[j + 1]
                    let reg = B.reg
                    A.reg = reg; B.reg = reg; C.reg = reg; D.reg = reg
                    if A.ok && B.ok && C.ok && D.ok { tri(A, B, C); tri(B, D, C) }
                    else if A.ok || B.ok || C.ok || D.ok { clipTri(A, B, C); clipTri(B, D, C) }
                }
            }
            prev = row
        }
        }
        let RR = pal.ramp
        // silhouette lines: a pixel on the near side of a depth break gets a dark line
        for k in 0..<silBuf.count { silBuf[k] = false }
        for y in 1..<(H - 1) { for x in 1..<(W - 1) {
            let k = y * W + x, z0 = Double(zbuf[k])
            if z0 > 1e8 { continue }
            let lim = z0 * 1.22 + 0.8
            @inline(__always) func far(_ n: Int) -> Bool { let z1 = Double(zbuf[n]); return z1 <= 1e8 && z1 > lim }
            if far(k - 1) || far(k + 1) || far(k - W) || far(k + W) { silBuf[k] = true }
        } }
        let sil = silBuf
        let lipEdge = RR[min(RR.count - 1, 9)]
        for k in 0..<(W * H) where sil[k] && rbuf[k] != World.FOAM {
            // The curling lip's own folds (lip over lip, lip over its underside) get a soft mid-tone line, not ink:
            // inked folds read as a hard crease in the sheet.
            let c = readableCrest && rbuf[k] == 3 ? lipEdge : World.curlLip && (rbuf[k] == 3 || rbuf[k] == 4) ? RR[min(RR.count - 1, 4)] : RR[1]
            let i = k * 4; buf[i] = byte(c.x); buf[i + 1] = byte(c.y); buf[i + 2] = byte(c.z)
        }
        for y in 1..<(H - 1) { for x in 1..<(W - 1) {
            let k = y * W + x
            if rbuf[k] == World.FOAM || rbuf[k] == 255 { continue }
            if (rbuf[k - 1] == World.FOAM || rbuf[k + 1] == World.FOAM || rbuf[k - W] == World.FOAM || rbuf[k + W] == World.FOAM) && rbuf[k] != 3 { put(x, y, RR[1]) }
        } }
    }

    public func drawSky() {
        let p = pal, R = p.ramp
        let hz = cam.proj(cam.x + 5000 * cos(cam.yaw), 0, cam.z - 5000 * sin(cam.yaw))
        let hy = hz.map { Int(jround($0.y)) } ?? 60
        horizonY = hy
        let par = cam.x * 0.15
        for y in 0..<H { for x in 0..<W {
            let bay = World.BAYER[(y & 3) * 4 + (x & 3)]
            if y < hy {
                let t = Double(y) / Double(max(1, hy)), b = min(3, Int((t * 3.2 + bay * 0.8).rounded(.down)))
                var c = p.sky[b]
                let cl = vn((Double(x) + par * 0.3 + tms / 900) / 9, Double((y >> 2) + 50)) + vn((Double(x) + par * 0.3) / 17, Double((y >> 3) + 70)) * 0.6
                if y > 6 && y < hy - 10 && cl > 1.05 + bay * 0.12 { c = p.cloud[cl > 1.2 ? 0 : 1] }
                put(x, y, c)
            } else {
                let r = Double(y - hy) / Double(max(1, H - hy))
                let v = 5.6 - r * 2.2 + (hsh(((Double(x) + par) / (2 + r * 4)).rounded(.down), Double(y)) > 0.93 ? 1.2 : 0)
                put(x, y, R[max(0, min(10, Int((v + bay - 0.5).rounded(.down))))])
            }
        } }
        // distant headland on the shore side, hazed, with its own slower parallax
        for x in 0..<W {
            let lx = Double(x) + cam.x * 0.05, hgt = max(0, 7 * vn(lx / 14, 3) + 4 * vn(lx / 5, 4) - 3 - Double(x) * 0.09)
            var k = 0.0
            while k < hgt {
                let yy = hy - 1 - Int(k)
                if yy >= 0 { put(x, yy, k < 1 ? R[4] : palette == .gold ? RGB(92, 84, 110) : RGB(96, 140, 170)) }
                k += 1
            }
        }
        if scenery == .trestles { drawTrestles(hy) }
        if palette == .gold {
            for y in (hy - 9)..<hy { for x in 40..<62 where hypot(Double(x - 51), Double(y - hy + 1) * 1.3) < 9 { put(x, y, p.sun) } }
        }
    }

    /// Lower Trestles from the water (pixel scale, hazed by distance, same slow parallax as the headland): the bluffs,
    /// a gap where San Mateo Creek comes out (reeds), the trestle crossing the gap, and the cobblestone beach.
    func drawTrestles(_ hy: Int) {
        let gold = palette == .gold, sky = pal.sky[3]
        func haze(_ c: RGB, _ k: Double) -> RGB { c + (sky - c) * k }
        let sand = haze(gold ? RGB(150, 118, 96) : RGB(196, 170, 128), 0.35), sandD = haze(gold ? RGB(126, 98, 84) : RGB(170, 144, 108), 0.35)
        let sage = haze(gold ? RGB(84, 88, 70) : RGB(110, 124, 80), 0.3), sageD = haze(gold ? RGB(64, 70, 58) : RGB(84, 100, 64), 0.3)
        let reed = haze(gold ? RGB(96, 96, 64) : RGB(120, 140, 76), 0.25)
        let iron = haze(gold ? RGB(52, 44, 48) : RGB(70, 64, 62), 0.2), rail = haze(gold ? RGB(120, 92, 80) : RGB(150, 140, 128), 0.2)
        let stones = [RGB(158, 148, 134), RGB(120, 112, 104), RGB(176, 166, 150), RGB(104, 98, 92)].map { haze(gold ? $0 * 0.78 : $0, 0.25) }
        for x in 0..<W {
            let lx = Double(x) + cam.x * 0.05
            // The creek mouth: a 30-px gap every 180 px of parallax travel, the trestle across it.
            let m = lx - 180 * (lx / 180).rounded(.down), inGap = m > 60 && m < 90
            let edge = inGap ? 0 : min(1, min(abs(m - 60), abs(m - 90)) / 6)
            let bluff = max(0, (8 + 3 * vn(lx / 11, 7) + 2 * vn(lx / 4, 8) - Double(x) * 0.06) * (inGap ? 0.25 : 0.4 + 0.6 * edge))
            var k = 0
            while Double(k) < bluff {
                let yy = hy - 2 - k
                if yy >= 0 {
                    let top = Double(k) >= bluff - 2.2
                    let n = hsh(Int(lx.rounded(.down)), yy + 300)
                    put(x, yy, inGap ? reed : top ? (n > 0.5 ? sage : sageD) : (n > 0.7 ? sandD : sand))
                }
                k += 1
            }
            // cobblestones at the water's edge
            for yy in [hy - 1, hy - 2] where yy >= 0 && (yy == hy - 1 || bluff < 1) {
                put(x, yy, stones[Int(hsh(Int(lx.rounded(.down)), yy + 911) * 3.99)])
            }
            // the trestle: a deck on piers, a rail line on top
            if m > 52 && m < 98 {
                let deck = hy - 7
                if deck - 1 >= 0 { put(x, deck - 1, rail); put(x, deck, iron) }
                if Int(m.rounded(.down)) % 5 == 0 { for yy in (deck + 1)..<(hy - 1) where yy >= 0 { put(x, yy, iron) } }
            }
        }
    }
}
