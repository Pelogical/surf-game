// A small pixel buffer drawn on the CPU and shown as one nearest-filtered texture: the wave and the water are drawn
// into it at 2 screen points per pixel, in the style of the sprite tool's scene (tools/art/sprites/rig.mjs).
import SpriteKit

final class PixelCanvas {
    private(set) var w = 1, h = 1
    private(set) var px: [UInt32] = [0]
    let node = SKSpriteNode()
    /// Screen points per pixel.
    private(set) var pixel: CGFloat = 2

    init() { node.anchorPoint = .zero }

    /// RGBA in memory order, from 0xRRGGBB.
    static func color(_ hex: Int, alpha: UInt32 = 255) -> UInt32 {
        UInt32((hex >> 16) & 255) | UInt32((hex >> 8) & 255) << 8 | UInt32(hex & 255) << 16 | alpha << 24
    }

    func resize(_ size: CGSize, pixel: CGFloat) {
        self.pixel = pixel
        w = max(1, Int((size.width / pixel).rounded(.up)))
        h = max(1, Int((size.height / pixel).rounded(.up)))
        px = [UInt32](repeating: 0, count: w * h)
        node.size = CGSize(width: CGFloat(w) * pixel, height: CGFloat(h) * pixel)
    }

    /// Scene point (y up) to pixel coordinates (y down).
    func at(_ p: CGPoint) -> (x: Double, y: Double) { (Double(p.x / pixel), Double(h) - Double(p.y / pixel)) }

    // Spans are written through the buffer's pointer: the same pixels, without a bounds check per pixel (which made a
    // Debug build several times slower once the pulled-in camera filled most of the screen with the face).
    func fill(_ c: UInt32) { px.withUnsafeMutableBufferPointer { $0.update(repeating: c) } }

    func rows(_ y0: Int, _ y1: Int, _ c: UInt32) {
        let a = max(0, y0), b = min(h, y1)
        guard a < b else { return }
        span(a * w, b * w, c)
    }

    /// Pixels i0..<i1 (row-major) set to `c`.
    @inline(__always) private func span(_ i0: Int, _ i1: Int, _ c: UInt32) {
        px.withUnsafeMutableBufferPointer { b in
            guard let base = b.baseAddress else { return }
            (base + i0).update(repeating: c, count: i1 - i0)
        }
    }

    @inline(__always) func set(_ x: Int, _ y: Int, _ c: UInt32) {
        if x >= 0 && y >= 0 && x < w && y < h { px[y * w + x] = c }
    }
    @inline(__always) func get(_ x: Int, _ y: Int) -> UInt32 { x >= 0 && y >= 0 && x < w && y < h ? px[y * w + x] : 0 }

    /// Even-odd fill of a polygon in pixel coordinates, by pixel centres.
    func polygon(_ pts: [(x: Double, y: Double)], _ c: UInt32) {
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
                if x0 <= x1 { span(y * w + x0, y * w + x1 + 1, c) }
                k += 2
            }
        }
    }

    /// A line `thick` pixels wide (to the right); `dither` draws every other pixel in a checker.
    func line(_ a: (x: Double, y: Double), _ b: (x: Double, y: Double), _ c: UInt32, thick: Int = 1, dither: Bool = false) {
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
        guard cx.isFinite, cy.isFinite, r.isFinite else { return }
        let y0 = max(0, Int((cy - r).rounded(.down))), y1 = min(h - 1, Int((cy + r).rounded(.up)))
        let x0 = max(0, Int((cx - r).rounded(.down))), x1 = min(w - 1, Int((cx + r).rounded(.up)))
        guard y0 <= y1, x0 <= x1 else { return }                 // wholly off the canvas
        for y in y0...y1 {
            for x in x0...x1 {
                let dx = Double(x) + 0.5 - cx, dy = Double(y) + 0.5 - cy, d = (dx * dx + dy * dy).squareRoot()
                guard d <= r else { continue }
                px[y * w + x] = rim != nil && d > r * 0.6 && dy > 0 ? rim! : c
            }
        }
    }

    /// Clears to transparent.
    func clear() { fill(0) }

    /// Uploads the pixels as the node's texture.
    func commit() {
        let data = px.withUnsafeBufferPointer { Data(buffer: $0) }
        let t = SKTexture(data: data, size: CGSize(width: w, height: h), flipped: true)
        t.filteringMode = .nearest
        node.texture = t
    }
}
