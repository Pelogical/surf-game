// A small pixel buffer drawn on the CPU and shown as one nearest-filtered texture: the wave and the water are drawn
// into it at 2 screen points per pixel.
//
// Besides plain fills, the canvas keeps per-pixel layers any pixel-art view can reuse (the riding view uses them; the
// barrel view may):
//  - a surface buffer (`surfaceU`, `surfaceV`, `surfaceKind`): the world coordinates of the water seen at each pixel,
//    written by `surfaceQuad` and read by a shading pass, so bands and textures follow the water, not the screen;
//  - a foam mask (`foamMask`, `foamScale`): which pixels are foam, and how many pixels a metre of that foam spans, for
//    `outlineFoam` and `sprayFromFoam`;
//  - `dithered` for 4 x 4 ordered dither through a colour ramp (`ArtNoise.bayer` in WaveArt.swift).
import SpriteKit

final class PixelCanvas {
    typealias P = (x: Double, y: Double)
    private(set) var w = 1, h = 1
    let node = SKSpriteNode()
    /// Screen points per pixel.
    private(set) var pixel: CGFloat = 2

    // The layers are kept in memory the canvas allocates itself: a Debug build reads and writes them through pointers,
    // which is several times cheaper than array subscripts there, and the riding view touches every pixel a few times
    // a frame.
    /// Pixels, RGBA in memory order.
    private(set) var pixels = UnsafeMutablePointer<UInt32>.allocate(capacity: 1)
    /// The surface buffer: world coordinates (`surfaceU`, `surfaceV`) of the water at each pixel; `surfaceKind` 0
    /// where none.
    private(set) var surfaceU = UnsafeMutablePointer<Float>.allocate(capacity: 1), surfaceV = UnsafeMutablePointer<Float>.allocate(capacity: 1)
    private(set) var surfaceKind = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)
    /// The foam mask: 0 none, otherwise the kind of foam (the caller's numbering); `foamScale` is pixels per metre there.
    private(set) var foamMask = UnsafeMutablePointer<UInt8>.allocate(capacity: 1), foamScale = UnsafeMutablePointer<UInt8>.allocate(capacity: 1)

    init() {
        node.anchorPoint = .zero
        allocate(1)
    }

    deinit { free() }

    private func allocate(_ n: Int) {
        pixels = .allocate(capacity: n); pixels.initialize(repeating: 0, count: n)
        surfaceU = .allocate(capacity: n); surfaceU.initialize(repeating: 0, count: n)
        surfaceV = .allocate(capacity: n); surfaceV.initialize(repeating: 0, count: n)
        surfaceKind = .allocate(capacity: n); surfaceKind.initialize(repeating: 0, count: n)
        foamMask = .allocate(capacity: n); foamMask.initialize(repeating: 0, count: n)
        foamScale = .allocate(capacity: n); foamScale.initialize(repeating: 0, count: n)
    }

    private func free() {
        pixels.deallocate(); surfaceU.deallocate(); surfaceV.deallocate(); surfaceKind.deallocate(); foamMask.deallocate(); foamScale.deallocate()
    }

    /// Copies of the layers, for tests and tools.
    var px: [UInt32] { Array(UnsafeBufferPointer(start: pixels, count: w * h)) }
    var foam: [UInt8] { Array(UnsafeBufferPointer(start: foamMask, count: w * h)) }
    var surfKind: [UInt8] { Array(UnsafeBufferPointer(start: surfaceKind, count: w * h)) }

    /// RGBA in memory order, from 0xRRGGBB.
    static func color(_ hex: Int, alpha: UInt32 = 255) -> UInt32 {
        UInt32((hex >> 16) & 255) | UInt32((hex >> 8) & 255) << 8 | UInt32(hex & 255) << 16 | alpha << 24
    }

    func resize(_ size: CGSize, pixel: CGFloat) {
        self.pixel = pixel
        w = max(1, Int((size.width / pixel).rounded(.up)))
        h = max(1, Int((size.height / pixel).rounded(.up)))
        free()
        allocate(w * h)
        node.size = CGSize(width: CGFloat(w) * pixel, height: CGFloat(h) * pixel)
    }

    /// Scene point (y up) to pixel coordinates (y down).
    func at(_ p: CGPoint) -> (x: Double, y: Double) { (Double(p.x / pixel), Double(h) - Double(p.y / pixel)) }

    func fill(_ c: UInt32) { pixels.update(repeating: c, count: w * h) }

    func rows(_ y0: Int, _ y1: Int, _ c: UInt32) {
        let a = max(0, y0), b = min(h, y1)
        guard a < b else { return }
        (pixels + a * w).update(repeating: c, count: (b - a) * w)
    }

    @inline(__always) func set(_ x: Int, _ y: Int, _ c: UInt32) {
        if x >= 0 && y >= 0 && x < w && y < h { pixels[y * w + x] = c }
    }
    @inline(__always) func get(_ x: Int, _ y: Int) -> UInt32 { x >= 0 && y >= 0 && x < w && y < h ? pixels[y * w + x] : 0 }

    /// Row `y` from `src` (a picture `srcW` wide), starting at its column `x0`; columns past its edges repeat the edge.
    func blitRow(_ y: Int, from src: UnsafePointer<UInt32>, srcW: Int, srcRow: Int, x0: Int) {
        guard y >= 0, y < h else { return }
        let d = pixels + y * w, q = src + srcRow * srcW
        let a = max(0, -x0), b = min(w, srcW - x0)           // columns of the row that come straight from the picture
        if a < b { (d + a).update(from: q + x0 + a, count: b - a) }
        if a > 0 { d.update(repeating: q[0], count: min(a, w)) }
        if b < w { (d + max(0, b)).update(repeating: q[srcW - 1], count: w - max(0, b)) }
    }

    /// Even-odd fill of a polygon in pixel coordinates, by pixel centres.
    func polygon(_ pts: [P], _ c: UInt32) {
        guard pts.count >= 3 else { return }
        var lo = Double.infinity, hi = -Double.infinity
        for p in pts {
            guard p.x.isFinite, p.y.isFinite, abs(p.x) < 1e6, abs(p.y) < 1e6 else { return }
            lo = min(lo, p.y); hi = max(hi, p.y)
        }
        let y0 = max(0, Int(lo.rounded(.down))), y1 = min(h - 1, Int(hi.rounded(.up)))
        guard y0 <= y1 else { return }
        var xs: [Double] = []
        xs.reserveCapacity(8)
        for y in y0...y1 {
            let cy = Double(y) + 0.5
            xs.removeAll(keepingCapacity: true)
            var j = pts.count - 1
            for i in 0..<pts.count {
                let a = pts[i], b = pts[j]
                if (a.y > cy) != (b.y > cy) { xs.append(a.x + (cy - a.y) * (b.x - a.x) / (b.y - a.y)) }
                j = i
            }
            xs.sort()
            var k = 0
            while k + 1 < xs.count {
                let x0 = max(0, Int((xs[k] - 0.5).rounded(.up))), x1 = min(w - 1, Int((xs[k + 1] - 0.5).rounded(.down)))
                if x0 <= x1 { (pixels + y * w + x0).update(repeating: c, count: x1 - x0 + 1) }
                k += 2
            }
        }
    }

    /// Leftmost and rightmost crossing, at a row's pixel centres, of a quad's edges (a fill of the quad taken as
    /// convex, which projected grid cells are). l > r when the row misses it.
    @inline(__always) private static func crossing(_ a: P, _ b: P, _ c: P, _ d: P, _ cy: Double) -> (l: Double, r: Double) {
        var l = Double.infinity, r = -Double.infinity
        if (a.y > cy) != (b.y > cy) { let x = a.x + (cy - a.y) * (b.x - a.x) / (b.y - a.y); if x < l { l = x }; if x > r { r = x } }
        if (b.y > cy) != (c.y > cy) { let x = b.x + (cy - b.y) * (c.x - b.x) / (c.y - b.y); if x < l { l = x }; if x > r { r = x } }
        if (c.y > cy) != (d.y > cy) { let x = c.x + (cy - c.y) * (d.x - c.x) / (d.y - c.y); if x < l { l = x }; if x > r { r = x } }
        if (d.y > cy) != (a.y > cy) { let x = d.x + (cy - d.y) * (a.x - d.x) / (a.y - d.y); if x < l { l = x }; if x > r { r = x } }
        return (l, r)
    }

    /// A convex quad in one colour. With `foamKind`, its pixels are also marked in the foam mask (0 clears it) with
    /// `scale` pixels per metre. `keep` (0...16) drops pixels by ordered dither: 16 keeps all.
    func quad(_ a: P, _ b: P, _ c: P, _ d: P, _ col: UInt32, foamKind: UInt8? = nil, scale: UInt8 = 0, keep: Int = 16) {
        let lo = min(min(a.y, b.y), min(c.y, d.y)), hi = max(max(a.y, b.y), max(c.y, d.y))
        guard lo.isFinite, hi.isFinite, hi - lo < 4000, hi >= 0, lo < Double(h) else { return }
        let left = min(min(a.x, b.x), min(c.x, d.x)), right = max(max(a.x, b.x), max(c.x, d.x))
        guard right >= 0, left < Double(w), right - left < 8000 else { return }
        let y0 = max(0, Int((lo - 0.5).rounded(.up))), y1 = min(h - 1, Int((hi - 0.5).rounded(.down)))
        let W = w, mark = foamKind != nil, kind = foamKind ?? 0
        let p = pixels, f = foamMask, s = foamScale, bayer = ArtNoise.bayerTable
        // A quad smaller than a pixel still shows as the pixel under its centre: thin strips must not leave holes.
        if y0 > y1 || (y1 - y0 < 1 && right - left < 1.5) {
            let x = Int(((a.x + b.x + c.x + d.x) / 4).rounded(.down)), y = Int(((a.y + b.y + c.y + d.y) / 4).rounded(.down))
            guard x >= 0, y >= 0, x < w, y < h else { return }
            if keep < 16 && bayer[(y & 3) << 2 | (x & 3)] >= keep { return }
            p[y * W + x] = col
            if mark { f[y * W + x] = kind; s[y * W + x] = scale }
            return
        }
        for y in y0...y1 {
            let (l, r) = Self.crossing(a, b, c, d, Double(y) + 0.5)
            guard l <= r else { continue }
            let x0 = max(0, Int((l - 0.5).rounded(.up))), x1 = min(W - 1, Int((r - 0.5).rounded(.down)))
            guard x0 <= x1 else { continue }
            let row = y * W
            if keep >= 16 {
                (p + row + x0).update(repeating: col, count: x1 - x0 + 1)
                if mark { (f + row + x0).update(repeating: kind, count: x1 - x0 + 1); (s + row + x0).update(repeating: scale, count: x1 - x0 + 1) }
                continue
            }
            let by = (y & 3) << 2
            for x in x0...x1 where bayer[by | (x & 3)] < keep {
                p[row + x] = col
                if mark { f[row + x] = kind; s[row + x] = scale }
            }
        }
    }

    /// A span of one row that a quad covers, with the world coordinates interpolated across it: `u`, `v` at the
    /// centre of pixel `x0`, changing by `du`, `dv` per pixel. A shader colours the span (in bulk where it can).
    typealias SpanShader = (_ y: Int, _ x0: Int, _ x1: Int, _ u: Double, _ du: Double, _ v: Double, _ dv: Double) -> Void

    /// A convex quad into the surface buffer, as two triangles, with world coordinates (`u`, `v`) at its corners
    /// interpolated across it. Later quads cover earlier ones (draw far to near).
    func surfaceQuad(_ a: P, _ b: P, _ c: P, _ d: P, _ ta: (Double, Double), _ tb: (Double, Double), _ tc: (Double, Double),
                     _ td: (Double, Double), kind: UInt8) {
        let W = w, U = surfaceU, V = surfaceV, K = surfaceKind
        shadedQuad(a, b, c, d, ta, tb, tc, td) { y, x0, x1, u0, du, v0, dv in
            let row = y * W
            (K + row + x0).update(repeating: kind, count: x1 - x0 + 1)
            var u = u0, v = v0
            for x in x0...x1 { U[row + x] = Float(u); V[row + x] = Float(v); u += du; v += dv }
        }
    }

    /// A convex quad, as two triangles, handed to `shade` a span at a time with world coordinates (`u`, `v`)
    /// interpolated from its corners. Later quads cover earlier ones (draw far to near).
    func shadedQuad(_ a: P, _ b: P, _ c: P, _ d: P, _ ta: (Double, Double), _ tb: (Double, Double), _ tc: (Double, Double),
                    _ td: (Double, Double), _ shade: SpanShader) {
        // Wholly off the canvas, or degenerate: nothing to do.
        let lo = min(min(a.y, b.y), min(c.y, d.y)), hi = max(max(a.y, b.y), max(c.y, d.y))
        guard lo.isFinite, hi.isFinite, hi >= 0, lo < Double(h), hi - lo < 4000 else { return }
        let left = min(min(a.x, b.x), min(c.x, d.x)), right = max(max(a.x, b.x), max(c.x, d.x))
        guard right >= 0, left < Double(w), right - left < 8000 else { return }
        triangle(a, b, c, ta, tb, tc, shade)
        triangle(a, c, d, ta, tc, td, shade)
    }

    private func triangle(_ a: P, _ b: P, _ c: P, _ ta: (Double, Double), _ tb: (Double, Double), _ tc: (Double, Double), _ shade: SpanShader) {
        let det = (b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)
        guard abs(det) > 1e-9 else { return }
        let lo = min(a.y, min(b.y, c.y)), hi = max(a.y, max(b.y, c.y))
        let y0 = max(0, Int((lo - 0.5).rounded(.up))), y1 = min(h - 1, Int((hi - 0.5).rounded(.down)))
        guard y0 <= y1 else { return }
        // Attribute planes: value = value at a + dx * (x - a.x) + dy * (y - a.y).
        let udx = ((tb.0 - ta.0) * (c.y - a.y) - (tc.0 - ta.0) * (b.y - a.y)) / det
        let udy = ((tc.0 - ta.0) * (b.x - a.x) - (tb.0 - ta.0) * (c.x - a.x)) / det
        let vdx = ((tb.1 - ta.1) * (c.y - a.y) - (tc.1 - ta.1) * (b.y - a.y)) / det
        let vdy = ((tc.1 - ta.1) * (b.x - a.x) - (tb.1 - ta.1) * (c.x - a.x)) / det
        let W = w
        for y in y0...y1 {
            let (l, r) = Self.crossing(a, b, c, c, Double(y) + 0.5)
            guard l <= r else { continue }
            let x0 = max(0, Int((l - 0.5).rounded(.up))), x1 = min(W - 1, Int((r - 0.5).rounded(.down)))
            guard x0 <= x1 else { continue }
            let fx = Double(x0) + 0.5 - a.x, fy = Double(y) + 0.5 - a.y
            shade(y, x0, x1, ta.0 + udx * fx + udy * fy, udx, ta.1 + vdx * fx + vdy * fy, vdx)
        }
    }

    func clearSurface() { surfaceKind.update(repeating: 0, count: w * h) }
    func clearFoam() { foamMask.update(repeating: 0, count: w * h) }

    /// 4 x 4 ordered dither through a ramp of colours: `t` 0 is the first colour, 1 the last.
    @inline(__always) static func dithered(_ ramp: [UInt32], _ t: Double, _ x: Int, _ y: Int) -> UInt32 {
        let n = ramp.count - 1
        guard n > 0 else { return ramp[0] }
        let f = min(1, max(0, t)) * Double(n)
        let i = min(n - 1, Int(f))
        return Double(ArtNoise.bayer(x, y)) + 0.5 < (f - Double(i)) * 16 ? ramp[i + 1] : ramp[i]
    }

    /// An outline pixel: its index (row-major) and the foam scale of the foam it touches.
    typealias Edge = (i: Int, scale: UInt8)

    /// A one-pixel outline in `c` round every foam pixel (4-neighbours), on rows from `minY` down. Collects the outline
    /// pixels into `all`, and into `tops` those with foam right below them (the spray climbs from these).
    /// `under`: outline pixels with foam only above them take this colour instead (the side view's soft underside).
    func outlineFoam(_ c: UInt32, minY: Int, tops: inout [Edge], all: inout [Edge], under: UInt32? = nil) {
        tops.removeAll(keepingCapacity: true); all.removeAll(keepingCapacity: true)
        let W = w, H = h
        guard H > 2, W > 2 else { return }
        let p = pixels, f = foamMask, s = foamScale
        let raw = UnsafeRawPointer(f)
        @inline(__always) func word(_ i: Int) -> UInt64 { raw.loadUnaligned(fromByteOffset: i, as: UInt64.self) }
        let ones: UInt64 = 0x0101_0101_0101_0101, highs: UInt64 = 0x8080_8080_8080_8080
        for y in max(1, minY)..<(H - 1) {
            let row = y * W
            var x = 1
            while x < W - 1 {
                let i = row + x
                // Eight pixels at a time where nothing can be an outline: all foam (no gaps), or no foam here, above,
                // below or to either side.
                if x + 9 < W {
                    let here = word(i)
                    if (here &- ones) & ~here & highs == 0 { x += 8; continue }
                    if here == 0 && word(i - W) == 0 && word(i + W) == 0 && f[i - 1] == 0 && f[i + 8] == 0 { x += 8; continue }
                }
                defer { x += 1 }
                if f[i] != 0 { continue }
                let up = f[i - W], dn = f[i + W], lf = f[i - 1], rt = f[i + 1]
                if up | dn | lf | rt == 0 { continue }
                p[i] = under != nil && up != 0 && dn == 0 && lf == 0 && rt == 0 ? under! : c
                let sc = max(max(s[i - W], s[i + W]), max(s[i - 1], s[i + 1]))
                all.append((i, sc))
                if dn != 0 { tops.append((i, sc)) }
            }
        }
    }

    /// How the spray off foam edges looks (the riding view's numbers are in data/presentation.json `waveArt.spray`).
    struct SprayStyle {
        var white: UInt32, second: UInt32, outline: UInt32
        var reachPerPx = 0.42, minReach = 5.0, maxReach = 18.0, climb = 1.8, maxClimb = 24.0
        var plume = 0.62, halo = 0.34, outlineKeep = 0.45, clusterEvery = 10, secondTone = 0.25
        /// No halo droplets below an edge (the side view: from the side they hung under the foam like icicles).
        var dripless = false
    }

    /// Spray off foam edges in single pixels: a plume climbing from the top edges and a thinner halo round every edge,
    /// both densest at the foam. Reach is `reachPerPx` of the foam's pixels per metre (clamped), so near foam throws it
    /// further; the plume climbs `climb` times the reach. One droplet in `clusterEvery` is a 3-pixel cluster, and the
    /// second colour fills in between. `seed` reseeds it (the riding view passes its tick cadence).
    func sprayFromFoam(tops: [Edge], all: [Edge], _ st: SprayStyle, seed: Int) {
        let W = w, H = h, p = pixels, f = foamMask
        let white = st.white, second = st.second, outline = st.outline, keepOnOutline = st.outlineKeep
        let cluster = st.clusterEvery > 0 ? 1 / Double(st.clusterEvery) : 0, more = 1 + st.secondTone
        @inline(__always) func drop(_ x: Int, _ y: Int, _ r: Double, _ pr: Double) {
            guard x >= 1, x < W - 1, y >= 1, y < H - 1 else { return }
            let i = y * W + x
            guard f[i] == 0 else { return }
            let q = p[i] == outline ? pr * keepOnOutline : pr
            if r < q {
                p[i] = white
                if r < q * cluster {
                    if f[i + 1] == 0 { p[i + 1] = white }
                    if f[i - W] == 0 { p[i - W] = white }
                }
            } else if r < q * more {
                p[i] = second
            }
        }
        // The plume's density falls as (1 - up / climb)^1.9, looked up rather than worked out per pixel.
        var plume = [Double](repeating: 0, count: 65)
        for k in 0...64 { plume[k] = st.plume * pow(Double(k) / 64, 1.9) }
        for (i, sc) in tops {
            let x = i % W, y = i / W
            let reach = max(st.minReach, min(st.maxReach, Double(sc) * st.reachPerPx))
            let ur = min(st.maxClimb, reach * st.climb)
            let n = Int(ur), step = 64 / ur
            guard n > 0 else { continue }
            for up in 0..<n {
                drop(x, y - up, ArtNoise.hash3(x, y - up, seed), plume[Int((ur - Double(up)) * step)])
            }
        }
        for (i, sc) in all {
            let x = i % W, y = i / W
            let reach = max(st.minReach, min(st.maxReach, Double(sc) * st.reachPerPx)) * 0.55
            for k in 0..<Int(reach * 1.5) {
                let a = ArtNoise.hash3(i, k, seed &+ 7), d = ArtNoise.hash3(k, i, seed &+ 11)
                let dist = 1 + d * d * reach
                // A direction from a 16-step table: cheap, and the scatter needs no more.
                let dir = ArtNoise.directions[Int(a * 16) & 15]
                let dx = Int((dir.0 * dist).rounded()), dy = Int((dir.1 * dist * 0.8).rounded())
                if st.dripless && dy > 0 { continue }
                let k2 = max(0, 1 - dist / reach)
                drop(x + dx, y + dy, ArtNoise.hash3(x + dx, y + dy, seed &+ 3), st.halo * k2 * sqrt(k2))
            }
        }
    }

    /// A line `thick` pixels wide (to the right); `dither` draws every other pixel in a checker.
    func line(_ a: P, _ b: P, _ c: UInt32, thick: Int = 1, dither: Bool = false) {
        let span = max(abs(b.x - a.x), abs(b.y - a.y))
        guard span.isFinite, span < 4000, abs(a.x) < 1e5, abs(a.y) < 1e5 else { return }
        let n = max(1, Int(span.rounded(.up)))
        for t in 0...n {
            let x = Int((a.x + (b.x - a.x) * Double(t) / Double(n)).rounded()), y = Int((a.y + (b.y - a.y) * Double(t) / Double(n)).rounded())
            if dither && (x + y) & 1 != 0 { continue }
            for d in 0..<thick { set(x + d, y, c) }
        }
    }

    /// A disc; with `rim`, the lower outer ring takes the rim colour (a shaded puff).
    func disc(_ cx: Double, _ cy: Double, _ r: Double, _ c: UInt32, rim: UInt32? = nil) {
        guard cx.isFinite, cy.isFinite, r.isFinite, abs(cx) < 1e6, abs(cy) < 1e6 else { return }
        guard r > 0.3 else { set(Int(cx), Int(cy), c); return }
        let y0 = max(0, Int((cy - r).rounded(.down))), y1 = min(h - 1, Int((cy + r).rounded(.up)))
        let x0 = max(0, Int((cx - r).rounded(.down))), x1 = min(w - 1, Int((cx + r).rounded(.up)))
        guard y0 <= y1, x0 <= x1 else { return }                 // wholly off the canvas
        for y in y0...y1 {
            for x in x0...x1 {
                let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy, d = (dx * dx + dy * dy).squareRoot()
                guard d <= r else { continue }
                pixels[y * w + x] = rim != nil && d > r * 0.6 && dy > 0 ? rim! : c
            }
        }
    }

    /// Clears to transparent.
    func clear() { fill(0) }

    /// Uploads the pixels as the node's texture.
    func commit() {
        let data = Data(bytes: pixels, count: w * h * 4)
        let t = SKTexture(data: data, size: CGSize(width: w, height: h), flipped: true)
        t.filteringMode = .nearest
        node.texture = t
    }
}
