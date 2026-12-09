// The front end's living backdrop, drawn in code at 3 points per pixel: a sunset sky, a headland, the sea with sets of
// right-handers rolling in and peeling across the screen toward the beach, white water, and the wash on the sand.
// The title screen uses it full height; the beach menu uses it with more sand. Original art, no assets.
//
// Viewed from the beach, a right-hander peels to the viewer's left: each wave starts breaking at its peak on the right
// and the white water runs left along the line while the clean shoulder ahead of it stands up.
import SpriteKit
import SurfFrontEnd

final class OceanArt {
    struct Layout {
        /// Fractions of the height from the top.
        var horizon: CGFloat = 0.34
        var shore: CGFloat = 0.80
        /// How many waves in a set and how often a wave arrives (seconds).
        var setSize = 3
        var period = 3.6
        var peakX: CGFloat = 0.80
    }

    let node = SKSpriteNode()
    private(set) var w = 1, h = 1
    private var px = [UInt32](repeating: 0, count: 1)
    var layout: Layout
    var time: TimeOfDay = .golden { didSet { buildRamps() } }
    private var t = 0.0
    private var frame = 0

    // Colour ramps for the current time of day.
    private var sky: [UInt32] = [], sea: [UInt32] = []
    private var sun: UInt32 = 0, sunGlow: UInt32 = 0, land: UInt32 = 0, landTop: UInt32 = 0
    private var face: UInt32 = 0, faceDark: UInt32 = 0, lip: UInt32 = 0
    private var foam: UInt32 = 0, foamShade: UInt32 = 0
    private var sandC: UInt32 = 0, sandWet: UInt32 = 0, sandDark: UInt32 = 0

    init(layout: Layout = Layout()) {
        self.layout = layout
        node.anchorPoint = .zero
        buildRamps()
    }

    func resize(_ size: CGSize) {
        let nw = max(8, Int(size.width / UI.px)), nh = max(8, Int(size.height / UI.px))
        guard nw != w || nh != h else { return }
        w = nw; h = nh
        px = [UInt32](repeating: 0, count: w * h)
        node.size = CGSize(width: CGFloat(w) * UI.px, height: CGFloat(h) * UI.px)
        draw()
    }

    private static let bayer: [Int] = [0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5]
    @inline(__always) private func dither(_ x: Int, _ y: Int) -> Double { Double(Self.bayer[(y & 3) * 4 + (x & 3)]) / 16 }

    private func c(_ hex: Int) -> UInt32 { SKColor(hex: hex).rgba }

    private func buildRamps() {
        switch time {
        case .dawn:
            sky = [0x2B2F5E, 0x4C4579, 0x8A5D8A, 0xD98C8C, 0xF5B99A].map(c)
            sea = [0x3B4A7A, 0x2D5F86, 0x24708C, 0x2B8A96].map(c)
            sun = c(0xFFE3B0); sunGlow = c(0xF7C79F)
        case .midday:
            sky = [0x3E8FD6, 0x5BA8E3, 0x80C2EC, 0xA9D9F2, 0xCFEAF5].map(c)
            sea = [0x1F5E92, 0x1D76A0, 0x1F8FAA, 0x2BA8B2].map(c)
            sun = c(0xFFFBE8); sunGlow = c(0xE8F6FB)
        case .golden:
            sky = [0x24305E, 0x4B3E73, 0x9A5470, 0xE57E5C, 0xF9B865].map(c)
            sea = [0x3A4F7C, 0x2C6385, 0x23788F, 0x2A9399].map(c)
            sun = c(0xFFE08A); sunGlow = c(0xFFB86B)
        }
        land = c(0x1B2140); landTop = c(0x2C3157)
        face = c(0x1F8B8E); faceDark = c(0x156A73); lip = c(0x7FD8C6)
        foam = c(0xF4FBF7); foamShade = c(0xB9DCE0)
        sandC = c(0xF2D59B); sandWet = c(0xC9A26C); sandDark = c(0xE1BC7E)
    }

    /// Advances and redraws. The art moves at 30 frames a second, like the rest of the pixel art.
    func advance(_ dt: Double) {
        t += dt
        frame += 1
        if frame % 2 == 0 { draw() }
    }

    private func ramp(_ r: [UInt32], _ v: Double, _ x: Int, _ y: Int) -> UInt32 {
        let f = max(0, min(Double(r.count - 1) - 0.001, v * Double(r.count - 1)))
        let i = Int(f)
        return f - Double(i) > dither(x, y) ? r[i + 1] : r[i]
    }

    private func draw() {
        let W = w, H = h
        let hy = Int(CGFloat(H) * layout.horizon), sy = Int(CGFloat(H) * layout.shore)
        let sunX = Int(Double(W) * 0.32), sunY = hy - max(4, H / 28), sunR = max(5, W / 13)
        do {
            // y runs down the screen here; the texture is flipped when uploaded.
            // (Not a closure: one big multi-statement closure was too slow for the type checker.)
            func set(_ x: Int, _ y: Int, _ v: UInt32) { if x >= 0 && y >= 0 && x < W && y < H { px[y * W + x] = v } }

            // Sky, with the sun sitting low.
            for y in 0..<hy {
                let v = Double(y) / Double(max(1, hy))
                for x in 0..<W {
                    let dx = x - sunX, dy = y - sunY, d2 = dx * dx + dy * dy
                    if d2 <= sunR * sunR { set(x, y, sun) }
                    else if d2 <= (sunR + 3) * (sunR + 3) && dither(x, y) < 0.5 { set(x, y, sunGlow) }
                    else { set(x, y, ramp(sky, v, x, y)) }
                }
            }
            // Two thin clouds drifting.
            for k in 0..<2 {
                let cy = hy / 3 + k * hy / 4, len = W / 3 + k * 9
                let speed: Double = 3 + Double(k) * 2
                let cx = Int((t * speed).truncatingRemainder(dividingBy: Double(W + len))) - len
                for x in cx..<(cx + len) { set(x, cy, sunGlow); if (x - cx) % 3 != 0 { set(x + 2, cy + 1, sky[min(sky.count - 1, 3)]) } }
            }
            // The headland on the left, cut out against the sky.
            for x in 0..<(W * 2 / 5) {
                let along: Double = Double(x) / Double(W * 2 / 5)
                let rise: Double = Double(hy) * 0.16 * (1 - pow(along, 1.6))
                let top = hy - Int(rise) - 1
                for y in max(0, top)..<hy { set(x, y, y == max(0, top) ? landTop : land) }
            }

            // The sea: darker at the horizon, glints under the sun.
            for y in hy..<sy {
                let v = Double(y - hy) / Double(max(1, sy - hy))
                for x in 0..<W {
                    var col = ramp(sea, v, x, y)
                    let glint = abs(x - sunX) < max(2, Int(Double(sunR) * (1 - v) * 1.4))
                    if glint && ((x * 7 + y * 13 + Int(t * 6)) % 9 == 0) { col = sunGlow }
                    set(x, y, col)
                }
            }

            // Waves, back to front. Each arrives from the horizon, stands up, breaks at the peak on the right and peels
            // left; after breaking it is a line of white water running to the sand.
            let n = layout.setSize + 2
            for k in stride(from: n - 1, through: 0, by: -1) {
                let phase = (t / layout.period + Double(k) / Double(n)).truncatingRemainder(dividingBy: 1)
                drawWave(phase: phase, index: k, hy: hy, sy: sy, set: set)
            }

            // Sand, with the wash running up and back.
            let wash = sy + Int((sin(t * 1.3) * 0.5 + 0.5) * Double(max(2, (H - sy) / 5)))
            for y in sy..<H {
                for x in 0..<W {
                    let edge = wash + Int(sin(Double(x) * 0.21 + t * 1.3) * 1.5)
                    if y < edge - 1 { set(x, y, dither(x, y) < 0.35 ? foamShade : sandWet) }
                    else if y <= edge { set(x, y, foam) }
                    else { set(x, y, (x * 5 + y * 3) % 23 == 0 ? sandDark : sandC) }
                }
            }
        }
        let data = px.withUnsafeBufferPointer { b -> Data in
            // Flip rows: SKTexture(data:) starts at the bottom.
            var flipped = Data(capacity: b.count * 4)
            for y in stride(from: H - 1, through: 0, by: -1) {
                flipped.append(UnsafeBufferPointer(rebasing: b[(y * W)..<(y * W + W)]))
            }
            return flipped
        }
        let tex = SKTexture(data: data, size: CGSize(width: W, height: H))
        tex.filteringMode = .nearest
        node.texture = tex
    }

    /// One wave at `phase` 0 (horizon) ... 1 (on the sand).
    private func drawWave(phase: Double, index: Int, hy: Int, sy: Int, set: (Int, Int, UInt32) -> Void) {
        let W = w
        // Perspective: the line moves slowly far away and quickly close in.
        let d = phase * phase
        let y = hy + Int(Double(sy - hy) * d)
        let height = max(1, Int(1 + d * Double(sy - hy) * 0.16))
        let breakAt = 0.45
        let peak = Int(CGFloat(W) * layout.peakX)
        // How far the white water has run left from the peak, 0...1 of the width.
        let peel = phase < breakAt ? 0 : min(1.2, (phase - breakAt) / (1 - breakAt) * 1.6)
        let brokenLeft = peak - Int(Double(W) * peel)
        // The surfer rides just ahead of the white water on the second wave of each set.
        let ridden = index % (layout.setSize + 2) == 1 && phase > breakAt + 0.05 && phase < 0.93

        for x in 0..<W {
            // The swell's height falls away on the shoulders, more on the left (a long right-hand wall).
            let off = Double(x - peak) / Double(W)
            let shape = max(0.25, 1 - (off > 0 ? off * 2.4 : -off * 0.7))
            let hx = max(1, Int(Double(height) * shape))
            let broken = phase >= breakAt && x >= brokenLeft && x <= peak + Int(Double(W) * peel * 0.35)
            if broken {
                // White water: a rolling foam band, shaded underneath, with a ragged top.
                let rag = (x * 3 + Int(phase * 90)) % 5 == 0 ? 1 : 0
                for yy in (y - hx - rag)...(y + max(1, hx / 2)) {
                    let under = yy > y
                    set(x, yy, under ? (dither(x, yy) < 0.5 ? foamShade : foam) : foam)
                }
                // Foam trail spreading toward the beach behind the break.
                let trail = Int(Double(hx) * 1.5)
                for yy in (y + hx / 2 + 1)..<(y + hx / 2 + 1 + trail) where dither(x, yy) < 0.35 { set(x, yy, foamShade) }
            } else {
                // Clean face: lip highlight on top, the face darkening into the trough.
                for yy in (y - hx)...y {
                    let v = Double(yy - (y - hx)) / Double(max(1, hx))
                    let col: UInt32 = yy == y - hx ? lip : (v > 0.6 && dither(x, yy) < v ? faceDark : face)
                    set(x, yy, col)
                }
                // The lip feathering just ahead of the white water.
                if phase >= breakAt && x < brokenLeft && x > brokenLeft - 4 && dither(x, y) < 0.6 { set(x, y - hx - 1, foam) }
            }
        }

        if ridden {
            // A tiny surfer, two pixels ahead of the white water, high on the face.
            let sx = brokenLeft - 5
            let off = Double(sx - peak) / Double(W)
            let hx = max(3, Int(Double(height) * max(0.25, 1 - (off > 0 ? off * 2.4 : -off * 0.7))))
            let top = y - hx / 2 - 3
            let skin = c(0xC98A5E), suit = c(0x10131F), board = c(0xFFF1D0)
            set(sx, top, skin)
            set(sx, top + 1, suit); set(sx + 1, top + 1, suit); set(sx - 1, top + 1, skin)
            set(sx, top + 2, suit)
            for bx in -2...2 { set(sx + bx, top + 3, board) }
            // Spray off the rail.
            if Int(phase * 200) % 2 == 0 { set(sx + 3, top + 1, foam); set(sx + 4, top, foam) }
        }
    }
}
