// The lineup in pixel art, in the riding view's palette (WaveRenderer.Palette).
//  Seated: over the surfer's shoulder toward the horizon; swells come in from the horizon and lift the surfer.
//  Turning: the view pans round from the sea to the shore.
//  Paddling: facing the shore, the camera pulls back as the wave rises up behind the surfer.
//  Paddle-out after a miss: a second camera, straight down from above, white water sliding past for 3 s.
// Reads Lineup state only. The rider is the sprite tool's lineup drawings (provisional).
import SpriteKit

/// Which lineup drawing to show. No SpriteKit, so it is tested on its own.
struct LineupPose {
    let moves: [String: SpriteManifest.Move]
    let timingMs: [String: Int]
    private var strokeClock = 0.0
    private var loopClock = 0.0

    init(moves: [String: SpriteManifest.Move], timingMs: [String: Int]) {
        self.moves = moves
        self.timingMs = timingMs
    }

    private func sec(_ k: String) -> Double { Double(timingMs[k] ?? 500) / 1000 }

    /// (move, frame index, column) for this frame.
    mutating func update(_ l: Lineup, dt: Double) -> (move: String, index: Int, column: String) {
        loopClock += dt
        func pick(_ move: String, _ i: Int) -> (String, Int, String) {
            let m = moves[move]!, k = ((i % m.frames.count) + m.frames.count) % m.frames.count
            return (move, k, m.frames[k])
        }
        switch l.phase {
        case .seated:
            return pick("lineup_sit", Int(loopClock / (sec("hold") / 2)))
        case .turning:
            return pick("lineup_turn", l.inPhase < sec("turn") * 0.6 ? 0 : 1)
        case .paddling, .popping:
            // Strokes speed up with the paddling: idle arms rest on the first key.
            let effort = l.needed > 0 ? min(1.5, l.power / Double(l.needed)) : 0
            if effort > 0.05 { strokeClock += dt * (0.5 + effort) }
            return pick("lineup_paddle", Int(strokeClock / (sec("stroke") / 2)))
        case .paddleOut:
            strokeClock += dt
            return pick("lineup_paddle_out", Int(strokeClock / (sec("stroke") / 2)))
        }
    }
}

final class LineupRenderer: SKNode {
    private let back = PixelCanvas()
    private let rider = SKSpriteNode()
    private var sprites: RiderSprites?
    private var textures: [String: SKTexture] = [:]
    private var size = CGSize.zero

    private static let sand = PixelCanvas.color(0xF2C58A), sandDark = PixelCanvas.color(0xC98860)

    override init() {
        super.init()
        addChild(back.node)
        addChild(rider)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func setRider(_ s: RiderSprites) {
        sprites = s
        textures = [:]
        rider.anchorPoint = s.anchor
    }

    func resize(_ s: CGSize) {
        size = s
        back.resize(s, pixel: WaveRenderer.pixelPoints)
    }

    private func texture(_ side: String, _ column: String) -> SKTexture? {
        let key = side + ":" + column
        if let t = textures[key] { return t }
        guard let im = sprites?.image(side: side, column: column) else { return nil }
        let t = SKTexture(cgImage: im)
        t.filteringMode = .nearest
        textures[key] = t
        return t
    }

    /// Height of wave `k` in metres.
    private func metres(_ l: Lineup, _ k: Int) -> Double { Double(l.height(k)) / 1000 }

    func draw(_ l: Lineup, side: String, column: String, time: Double) {
        let W = back.w, H = back.h
        var riderAt = (x: Double(W) / 2, y: Double(H) * 0.8), riderScale: CGFloat = 1
        switch l.phase {
        case .seated:
            riderAt.y -= sea(l, x0: 0, x1: W, shift: 0, time: time)
        case .turning:
            // The view pans: the sea slides away and the shore comes round.
            let p = min(1, l.inPhase / (Double(l.config.turnMs) / 1000)), ease = p * p * (3 - 2 * p)
            let split = Int(Double(W) * (1 - ease))
            let lift = sea(l, x0: 0, x1: split, shift: -Int(Double(W) * ease), time: time)
            _ = shore(l, x0: split, x1: W, shift: Int(Double(W) * (1 - ease)), zoom: 0, time: time)
            riderAt.y -= lift * (1 - ease)
        case .paddling, .popping:
            let zoom = min(1, l.inPhase / 1.2)
            riderAt.y -= shore(l, x0: 0, x1: W, shift: 0, zoom: l.phase == .popping ? 1 : zoom, time: time)
            riderScale = CGFloat(1 - 0.25 * zoom)
            riderAt.y -= Double(H) * 0.04 * zoom
        case .paddleOut:
            topDown(l, time: time)
            riderAt = (Double(W) / 2, Double(H) * 0.58)
        }
        back.commit()

        guard let t = texture(side, column) else { rider.isHidden = true; return }
        rider.isHidden = false
        if rider.texture !== t { rider.texture = t; rider.size = t.size() }
        // One sprite pixel is one canvas pixel.
        rider.setScale(WaveRenderer.pixelPoints * riderScale)
        rider.position = CGPoint(x: riderAt.x * Double(back.pixel), y: (Double(H) - riderAt.y) * Double(back.pixel))
    }

    private func sky(_ hy: Int, _ x0: Int, _ x1: Int) {
        for y in 0..<max(0, hy) {
            let c = Palette.sky[min(6, y * 7 / max(1, hy))]
            for x in x0..<x1 { back.set(x, y, c) }
        }
    }

    /// Looking out to sea. Returns how far the nearest swell lifts the surfer, in pixels.
    @discardableResult
    private func sea(_ l: Lineup, x0: Int, x1: Int, shift: Int, time: Double) -> Double {
        guard x0 < x1 else { return 0 }
        let W = back.w, H = back.h, hy = Int(Double(H) * 0.36), surferY = Double(H) * 0.8
        sky(hy, x0, x1)
        for y in hy..<H { for x in x0..<x1 { back.set(x, y, Palette.sea) } }
        // Glints that drift toward the surfer, fixed to the water.
        for i in 0..<60 {
            let n = (i &* 2654435761) & 0xFFFF
            let d = (Double(n & 255) / 255 + time * 0.03).truncatingRemainder(dividingBy: 1)
            let y = Double(hy) + (Double(H) - Double(hy)) * d * d
            let x = (Double((n >> 8) & 255) / 255 * Double(W) * 1.4 - Double(W) * 0.2) + Double(shift)
            let len = 1 + Int(d * 6)
            for k in 0..<len where Int(x) + k >= x0 && Int(x) + k < x1 { back.set(Int(x) + k, Int(y), Palette.line) }
        }
        // Swells from far to near: a dark face under a bright crest, growing as they come.
        var lift = 0.0
        for (k, p) in l.visible.sorted(by: { $0.p < $1.p }) {
            let depth = 1 + max(-0.08, 1 - p) * 8
            let y = Double(hy) + (surferY - Double(hy)) / depth
            let hpx = metres(l, k) * 34 / depth
            guard hpx >= 0.5 else { continue }
            let top = y - hpx
            for x in x0..<x1 {
                let wob = sin(Double(x - shift) * 0.09 + Double(k) * 1.7) * hpx * 0.12
                let t0 = Int((top + wob).rounded()), t1 = Int(y.rounded())
                let lo = max(hy, t0), hi = min(H, t1)
                guard lo < hi else { continue }
                for yy in lo..<hi {
                    let f = Double(yy - t0) / Double(t1 - t0)
                    back.set(x, yy, f < 0.18 ? Palette.bands[3] : f < 0.5 ? Palette.bands[5] : Palette.bands[6])
                }
                if (x + k) & 1 == 0 || hpx > 4 { back.set(x, t0, Palette.foam) }
            }
            // The swell lifts the surfer as it passes under.
            let near = 1 - min(1, abs(p - 1) / 0.12)
            lift = max(lift, near * hpx * 0.8)
        }
        return lift
    }

    /// Facing the shore while paddling; the camera pulls back as `zoom` goes to 1 and the target wave rises behind.
    /// Returns the surfer's lift on the wave, in pixels.
    private func shore(_ l: Lineup, x0: Int, x1: Int, shift: Int, zoom: Double, time: Double) -> Double {
        guard x0 < x1 else { return 0 }
        let H = back.h, hy = Int(Double(H) * (0.34 - 0.06 * zoom))
        sky(hy, x0, x1)
        let beach = max(2, Int(4 + 4 * (1 - zoom)))
        for y in hy..<H {
            let c = y < hy + beach ? (y == hy + beach - 1 ? Self.sandDark : Self.sand) : Palette.sea
            for x in x0..<x1 { back.set(x, y, c) }
        }
        // The shore break: a dotted white line just off the sand.
        for x in x0..<x1 where (x + Int(time * 6)) % 3 != 0 { back.set(x, hy + beach + 1, Palette.foam) }
        // Speed lines on the water drift toward the shore with the paddling.
        for i in 0..<40 {
            let n = (i &* 2246822519) & 0xFFFF
            let d = (Double(n & 255) / 255 - time * 0.04 * (0.5 + l.power * 0.3)).truncatingRemainder(dividingBy: 1)
            let dd = d < 0 ? d + 1 : d
            let y = Double(hy + beach + 3) + (Double(H) - Double(hy + beach + 3)) * dd * dd
            let x = Double((n >> 8) & 255) / 255 * Double(back.w) + Double(shift)
            for k in 0..<(1 + Int(dd * 5)) where Int(x) + k >= x0 && Int(x) + k < x1 { back.set(Int(x) + k, Int(y), Palette.line) }
        }
        // The wave being paddled for, seen from behind as it rises under the surfer.
        guard let k = l.target, let p = l.progress(k) else { return 0 }
        let rise = max(0, min(1, (p - 0.55) / 0.45)), r = rise * rise * (3 - 2 * rise)
        let hpx = metres(l, k) * 40 * (1 - 0.25 * zoom) * r
        guard hpx >= 1 else { return 0 }
        let crest = Double(H) - hpx * 2.2
        for x in x0..<x1 {
            let wob = sin(Double(x - shift) * 0.07 + time * 2) * 1.5
            let t0 = max(0, Int((crest + wob).rounded()))
            guard t0 < H else { continue }
            for yy in t0..<H {
                let f = Double(yy - t0) / max(1, Double(H - t0))
                back.set(x, yy, f < 0.06 ? Palette.bands[3] : f < 0.35 ? Palette.bands[4] : Palette.bands[5])
            }
            back.set(x, t0, Palette.foam)
            if (x + Int(time * 10)) % 4 == 0 { back.set(x, t0 - 1, Palette.puff) }
        }
        return hpx * 1.1
    }

    /// Straight down from above: the surfer paddles back out through white water sliding past.
    private func topDown(_ l: Lineup, time: Double) {
        let W = back.w, H = back.h
        back.fill(Palette.sea)
        let speed = 28.0, scroll = l.inPhase * speed
        // Texture on the water.
        for i in 0..<90 {
            let n = (i &* 2654435761) & 0xFFFFF
            let y = (Double(n & 1023) / 1023 * Double(H) + scroll).truncatingRemainder(dividingBy: Double(H))
            let x = Double((n >> 10) & 1023) / 1023 * Double(W)
            back.line((x, y), (x + 3, y), Palette.line, dither: true)
        }
        // Lines of white water every 70 pixels, sliding down the screen.
        let gap = 70.0
        var y0 = (scroll.truncatingRemainder(dividingBy: gap)) - gap
        var row = Int((scroll / gap).rounded(.down))
        while y0 < Double(H) + gap {
            for x in 0..<W {
                let edge = sin(Double(x) * 0.12 + Double(row) * 2.1) * 4 + sin(Double(x) * 0.31 + Double(row)) * 2
                let a = Int((y0 + edge).rounded()), b = a + 10 + Int(sin(Double(x) * 0.05 + Double(row)) * 3)
                let lo = max(0, a), hi = min(H, b)
                if lo < hi { for y in lo..<hi { back.set(x, y, y > b - 3 ? Palette.puff : Palette.foam) } }
                if (x + row) % 5 == 0 { back.set(x, b, Palette.puff) }
            }
            y0 += gap
            row -= 1
        }
        // The board's wake: two dithered lines spreading behind.
        let cx = Double(W) / 2, cy = Double(H) * 0.58 + 26
        back.line((cx - 3, cy), (cx - 14, cy + 50), Palette.foam, dither: true)
        back.line((cx + 3, cy), (cx + 14, cy + 50), Palette.foam, dither: true)
    }
}
