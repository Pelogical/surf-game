// Garment patterns on the code rig, ported from tools/art/sprites/patterns.mjs (WS05). Contract and traps:
// art/cosmetics/PATTERNS.md; fixtures: art/cosmetics/pattern_fixtures.json.
import Foundation

public enum GarmentPattern {
    public enum Paint: Int { case base = 0, acc, acc2 }
    public typealias Out = (paint: Paint, tone: Int)

    /// rig2's integer hash; the second multiply runs in double precision, as in JavaScript.
    static func hsh(_ a: Int, _ b: Int) -> Double {
        var h = Int32(truncatingIfNeeded: Int64(a) &* 374_761_393 &+ Int64(b) &* 668_265_263)
        let x = Int32(bitPattern: UInt32(bitPattern: h) ^ (UInt32(bitPattern: h) >> 13))
        let p = Double(x) * 1_274_126_177.0
        h = Int32(truncatingIfNeeded: Int64(p))
        let u = UInt32(bitPattern: h) ^ (UInt32(bitPattern: h) >> 16)
        return Double(u) / 4_294_967_296.0
    }
    @inline(__always) static func fr(_ v: Double) -> Double { ((v.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1) }
    @inline(__always) static func jm(_ a: Double, _ b: Double) -> Double { a.truncatingRemainder(dividingBy: b) }
    @inline(__always) static func fl(_ v: Double) -> Int { Int(v.rounded(.down)) }
    @inline(__always) static func sgn(_ v: Double) -> Double { v > 0 ? 1 : v < 0 ? -1 : 0 }
    static func A(_ t: Int) -> Out { (.acc, t) }
    static func A2(_ t: Int) -> Out { (.acc2, t) }
    static func B(_ t: Int) -> Out { (.base, t) }

    public static let animated: Set<String> = ["circuit", "lava", "aurora", "stars", "holo", "prism"]
    public static let absolute: Set<String> = ["circuit", "sunset", "lava", "aurora", "stars", "holo", "prism"]

    static func star(_ a: Double, _ q: Double, _ k: String, _ ph: Double, _ n: Double) -> Double {
        let u = fl(a * n), v = fl((q + 1) * n / 2)
        let h = hsh(u + (k == "legB" ? 50 : k == "hip" ? 90 : k == "torso" ? 130 : 0), v)
        return h > 0.9 ? jm(h * 7 + ph * 3, 1) : -1
    }

    /// pattern(id, kind, t, s, {phase, x, y}) in patterns.mjs. kind: hip, legF, legB, torso, arm.
    public static func at(_ id: String, _ kind: String, _ a: Double, _ q: Double, phase ph: Double = 0, x: Int = 0, y: Int = 0) -> Out? {
        let k = kind == "arm" ? "legB" : kind
        guard let d = raw(id, k, a, q, x, y, ph) else { return nil }
        return (d.paint, min(2, d.tone))
    }

    static func raw(_ id: String, _ k: String, _ a: Double, _ q: Double, _ x: Int, _ y: Int, _ ph: Double) -> Out? {
        switch id {
        case "piping": return k != "hip" && abs(q) > 0.6 ? A(1) : (k == "legF" && a > 0.42 && a < 0.6 && q > -0.15 && q < 0.3 ? A2(1) : nil)
        case "stripe": return k == "hip" && abs(q) < 0.3 ? A(1) : nil
        case "hibiscus":
            let u = a * (k == "hip" ? 2.4 : 2.6) + (k == "legB" ? 0.5 : 0), v = (q + 1) * (k == "hip" ? 0.8 : 1.1), cu = fl(u), cv = fl(v)
            let fu = u - Double(cu) - (0.3 + 0.4 * hsh(cu, cv)), fv = v - Double(cv) - (0.3 + 0.4 * hsh(cv, cu + 7)), d = hypot(fu, fv * 1.3)
            if hsh(cu, cv + 3) < 0.2 { return nil }
            if d < 0.1 { return A2(0) }
            let an = atan2(fv, fu), pet = 0.36 + 0.13 * cos(an * 5)
            return d < pet ? A(d < pet * 0.6 ? 0 : 1) : nil
        case "sunset":
            let g = k == "hip" ? (q + 1) * 0.18 : 0.36 + a * 0.64, dz = Double((x + y) & 1) * 0.05
            return g + dz < 0.4 ? B(1) : g + dz < 0.72 ? A(1) : A2(1)
        case "circuit":
            let u = k == "hip" ? q : a
            let on = abs(q - 0.25) < 0.12 || (k != "hip" && abs(jm(a * 5, 1) - 0.5) < 0.1 && q > 0.25) || (k == "hip" && abs(q) < 0.15)
            if !on { return B(3) }
            let w = fr(u * 1.6 - ph)
            return A(w < 0.12 ? 0 : w < 0.3 ? 1 : w < 0.55 ? 2 : 3)
        case "sidepanel": return k != "hip" && q > 0.25 ? A(1) : nil
        case "hem": return k != "hip" && a > 0.78 ? A(1) : (k != "hip" && a > 0.72 && a <= 0.78 ? A2(1) : nil)
        case "twin": return k != "hip" && (abs(q - 0.45) < 0.09 || abs(q - 0.7) < 0.09) ? A(1) : nil
        case "waist": return k == "hip" || k == "torso" && a < 0.18 ? A(1) : nil
        case "patch": return k == "legB" && a > 0.35 && a < 0.55 && q > -0.3 && q < 0.25 ? A(abs(a - 0.45) < 0.04 ? 0 : 1) : nil
        case "chevron": return k != "hip" && abs(a - 0.8 + abs(q) * 0.15) < 0.06 ? A(1) : nil
        case "check": return (fl(a * (k == "hip" ? 3 : 5)) + fl((q + 1) * 2)) % 2 != 0 ? A(1) : nil
        case "plaid":
            let P = abs(jm(a * 5, 1) - 0.5) < 0.14, Q = abs(jm((q + 1) * 2, 1) - 0.5) < 0.14
            return P && Q ? A2(1) : P || Q ? A(1) : nil
        case "waves":
            let w = fr(a * 4 + 0.18 * sin((q + 1) * 5))
            return w < 0.22 ? A(w < 0.08 ? 0 : 1) : nil
        case "polka":
            let u = a * 5, v = (q + 1) * 2, fu = u - u.rounded(.down) - 0.5, fv = v - v.rounded(.down) - 0.5
            return hypot(fu, fv * 1.3) < 0.26 ? A(1) : nil
        case "pinstripe": return abs(fr(a * 6 + q * 1.5) - 0.5) < 0.08 ? A(1) : nil
        case "palms":
            let u = a * 2.2, v = (q + 1) * 1.2, cu = fl(u), cv = fl(v), fu = u - Double(cu) - 0.5, fv = v - Double(cv) - 0.5
            let an = atan2(fv, fu), r = hypot(fu, fv)
            if hsh(cu, cv + 11) < 0.25 { return nil }
            let leaf = abs(fr(an * 6 / Double.pi) - 0.5) < 0.18 && r < 0.42 && r > 0.06
            return leaf ? A(r < 0.25 ? 1 : 2) : nil
        case "tiedye":
            let r = hypot(a - 0.5, q * 0.5) * 6 + 0.6 * hsh(fl(a * 6), fl((q + 1) * 3)), b = fl(r) % 3
            return b == 0 ? nil : (b == 1 ? A(1) : A2(1))
        case "leopard":
            let u = a * 5, v = (q + 1) * 2.2, cu = fl(u), cv = fl(v)
            let fu = u - Double(cu) - 0.35 - 0.3 * hsh(cu, cv), fv = v - Double(cv) - 0.35 - 0.3 * hsh(cv, cu), d = hypot(fu, fv * 1.2)
            return d < 0.12 ? A2(2) : d < 0.22 ? A(1) : nil
        case "split": return k == "legF" || (k != "legB" && q > 0) ? A(1) : nil
        case "bands3":
            let g = k == "hip" ? 0.1 : k == "torso" ? a * 0.5 : 0.2 + a * 0.8
            return g < 0.45 ? nil : g < 0.7 ? A(1) : A2(1)
        case "bolt":
            let m = jm(a * 3, 1)
            return k != "hip" && abs(q - 0.35 * sgn(m - 0.5) * (abs(m - 0.5) * 2)) < 0.16 ? A(abs(q) < 0.06 ? 0 : 1) : nil
        case "teeth": return k != "hip" && a > 0.62 && ((a - 0.62) * 7) < 1 - abs(fr((q + 1) * 3) - 0.5) * 2 ? A(1) : nil
        case "flames":
            if k == "hip" { return nil }
            let f = 0.55 + 0.18 * sin((q + 1) * 7) + 0.08 * sin((q + 1) * 17)
            return a > f ? (a > f + 0.18 ? .acc2 : .acc, 1) : nil
        case "koi":
            if k != "legF" && k != "torso" { return nil }
            let d = hypot((a - 0.45) * 1.4, (q - 0.1) * 0.8)
            return d < 0.22 ? A(d < 0.1 ? 0 : 1) : (d < 0.28 && q < 0.1 ? A2(1) : nil)
        case "lava":
            let w = fr(a * 3 + 0.25 * sin((q + 1) * 4) - ph)
            return A(w < 0.15 ? 0 : w < 0.4 ? 1 : w < 0.7 ? 2 : 3)
        case "aurora":
            let w = fr((q + 1) * 0.8 + 0.3 * sin(a * 6 + ph * 6.28) - ph)
            return w < 0.5 ? A(fl(w * 8) % 4) : B(3)
        case "stars":
            let t = star(a, q, k, ph, 9)
            return t < 0 ? B(3) : A(t < 0.3 ? 0 : t < 0.6 ? 1 : 3)
        case "holo":
            let w = fr(a * 2 + q * 0.7 - ph)
            return (w < 0.33 ? .base : w < 0.66 ? .acc : .acc2, jm(w, 0.33) < 0.1 ? 0 : 1)
        case "camo":
            let n = hsh(fl(a * 4 + (k == "legB" ? 2 : 0)), fl((q + 1) * 2)) + 0.3 * hsh(fl(a * 9), fl((q + 1) * 4))
            return n > 0.95 ? A2(1) : n > 0.6 ? A(1) : nil
        case "pinline": return k == "hip" ? nil : (q > 0.74 && q < 0.86) || (a > 0.84 && a < 0.9) ? A(1) : nil
        case "cobble":
            let u = a * 5, v = (q + 1) * 2.4, cu = fl(u), off = Double(cu % 2) * 0.5, cv = fl(v + off)
            let fu = u - Double(cu) - 0.5, fv = (v + off) - Double(cv) - 0.5, d = max(abs(fu) * 1.1, abs(fv)) + 0.18 * hypot(fu, fv)
            if d > 0.5 { return A(2) }
            if fu < -0.22 && fv < -0.12 && d > 0.34 { return A(0) }
            return nil
        case "sandbar":
            let w = fr(a * 2.2 - q * 0.6 + (k == "legB" ? 0.3 : 0))
            return w < 0.16 ? A(1) : w < 0.22 ? A(2) : nil
        case "cape":
            if k == "hip" { return nil }
            let c = k == "torso" ? 0.7 - a * 1.2 : 0.85 - a * 1.6, d = abs(q - c)
            return d < 0.09 ? A(d < 0.03 ? 0 : 1) : nil
        case "cliff":
            if k == "hip" { return nil }
            let step = fl((q + 1) * 3.5), top = 0.56 + 0.08 * Double((step * 5) % 3)
            if a > top { return A(a < top + 0.05 ? 0 : 1) }
            if step == 3 && a > top - 0.1 && abs(fr((q + 1) * 3.5) - 0.5) < 0.14 { return A(1) }
            return nil
        case "reef":
            let w = fr(a * 3 + 0.08 * sin((q + 1) * 9) + 0.04 * sin((q + 1) * 23))
            return w < 0.1 ? A(1) : w < 0.14 ? A(2) : nil
        case "bay": return (k != "hip" && a > 0.78) || (k != "hip" && abs(abs(q) - 0.42) < 0.13) ? A(1) : nil
        case "tow":
            if k == "hip" { return nil }
            let d = abs(q - (a * 1.4 - 0.6))
            return d < 0.1 ? A(fl(a * 14 + q * 3) % 2 != 0 ? 0 : 1) : nil
        case "fog":
            let m = [0, 0.5, 0.75, 0.25][(x & 1) + ((y & 1) << 1)]
            let g = k == "torso" ? 1 - a / 0.4 : k == "hip" ? 0 : (a - 0.74) / 0.26
            return g > 0.66 ? A(1) : g > m * 0.66 && g > 0 ? A(1) : nil
        case "prism":
            let w = fr(a * 1.5 - q * 0.9 - ph)
            return w < 0.25 ? A(0) : w < 0.5 ? A(1) : w < 0.75 ? A2(1) : B(1)
        default: return nil
        }
    }
}
