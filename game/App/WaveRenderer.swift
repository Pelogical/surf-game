// Over-the-shoulder drawing in pixel art: the wave, water, spray and wake are drawn into low-resolution pixel
// buffers in the style of the sprite tool's scene (tools/art/sprites/rig.mjs: its sky, bands, speed lines, foam and
// lip), and the rider is the sprite tool's drawing. The camera is unchanged: the portrait camera of
// prototype/app/render_ots.js that the owner has been playing with. Reads simulation state only.
import SpriteKit
import SurfCore

/// The sprite tool's scene palette (rig.mjs SCN), plus spray, wake and shadow tones drawn from it.
enum Palette {
    static let sky = [0x2B1055, 0x4A1A6B, 0x7B2B7F, 0xB8407A, 0xE8615F, 0xF79A4B, 0xFCD265].map { PixelCanvas.color($0) }
    static let bands = [0x1B6470, 0xBFF3E0, 0x63D6C0, 0x2BB3A6, 0x1B8C93, 0x17687F, 0x164A6B].map { PixelCanvas.color($0) }
    static let sea = PixelCanvas.color(0x1C6A78)
    static let foam = PixelCanvas.color(0xF4FFF9)
    static let puff = PixelCanvas.color(0xBFE6DC)
    static let puffShade = PixelCanvas.color(0x8CC9C4)
    static let line = PixelCanvas.color(0xA9EAD6)
    static let shadow = PixelCanvas.color(0x0E3A4A)
}

final class WaveRenderer: SKNode {
    private struct Projected { let point: CGPoint; let unit: CGFloat }

    // The camera is worked out in a 216 x 384 frame, then scaled to fill the screen.
    private let frameW = 216.0, frameH = 384.0
    // Positions across the face: 0 = trough, 1 = lip, negative = out in the flats.
    private let edges: [Double] = [-3.2, 0, 0.18, 0.36, 0.54, 0.72, 0.88, 1.0]
    /// Screen points per art pixel, as in the sprite viewer (390 x 844 points drawn at 195 x 422).
    static let pixelPoints: CGFloat = 2

    // Behind the rider: sky, sea, wave, white water, wake, shadow. In front: spray and the wipeout's foam.
    private let back = PixelCanvas(), front = PixelCanvas()
    // The drawing hangs from a pivot, so a wipeout can throw it.
    private let boardPivot = SKNode(), boardHolder = SKNode(), bodyPivot = SKNode(), bodyHolder = SKNode()
    private let rider = SKSpriteNode()
    private var sprites: RiderSprites?
    private var textures: [String: SKTexture] = [:]
    private var bodyHeightM = 1.7
    /// The board's track on the face: where it was, and how long ago.
    private var wake: [(s: Double, h: Double, age: Double)] = []

    private var size = CGSize.zero
    private var camX = 0.0, camY = 3.0

    // Per-draw camera values.
    private var camS = 0.0, faceWidth = 1.0, faceHeight = 1.0
    private var scale = 1.0, offsetX = 0.0, offsetY = 0.0, horizon = 0.0

    override init() {
        super.init()
        addChild(back.node)
        bodyHolder.addChild(rider)
        bodyPivot.addChild(bodyHolder)
        boardPivot.addChild(boardHolder)
        addChild(boardPivot)
        addChild(bodyPivot)
        addChild(front.node)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func reset() { camX = 0; camY = 3; wake = [] }

    /// The rider's sheet. Cells are cut and coloured once and kept.
    func setRider(_ s: RiderSprites, bodyHeightM: Double) {
        sprites = s
        textures = [:]
        self.bodyHeightM = bodyHeightM
        rider.anchorPoint = s.anchor
    }

    private func texture(side: String, column: String) -> SKTexture? {
        let key = side + ":" + column
        if let t = textures[key] { return t }
        guard let im = sprites?.image(side: side, column: column) else { return nil }
        let t = SKTexture(cgImage: im)
        t.filteringMode = .nearest
        textures[key] = t
        return t
    }

    func resize(_ newSize: CGSize) {
        size = newSize
        scale = max(Double(size.width) / frameW, Double(size.height) / frameH)
        offsetX = (Double(size.width) - frameW * scale) / 2
        offsetY = (Double(size.height) - frameH * scale) / 2
        horizon = frameH * 0.26
        back.resize(newSize, pixel: Self.pixelPoints)
        front.resize(newSize, pixel: Self.pixelPoints)
    }

    /// Frame coordinates (y down) to scene coordinates (y up).
    private func screen(_ x: Double, _ y: Double) -> CGPoint {
        CGPoint(x: offsetX + x * scale, y: Double(size.height) - (offsetY + y * scale))
    }

    /// World position of a point on the wave: across (+ = toward the flats) and up.
    private func wavePoint(_ s: Double, _ hq: Double, _ content: GameContent, _ foam: Double) -> (x: Double, y: Double) {
        let up = hq > 0 ? pow(min(hq, 1.1), 1.8) * faceHeight * content.lipFraction(at: s, foam: foam) : 0
        return ((0.5 - hq) * faceWidth, up)
    }

    private func project(_ s: Double, _ x: Double, _ y: Double) -> Projected {
        let yaw = 0.2, focal = frameW * 1.5, centerX = frameW * 0.56
        let dx = x - camX, dz0 = s - camS
        let xr = dx * cos(yaw) + dz0 * sin(yaw)
        let dz = max(0.7, -dx * sin(yaw) + dz0 * cos(yaw))
        return Projected(point: screen(centerX + xr * focal / dz, horizon + (camY - y) * focal / dz), unit: CGFloat(focal / dz * scale))
    }

    private func onWave(_ s: Double, _ hq: Double, _ content: GameContent, _ foam: Double, lift: Double = 0) -> Projected {
        let w = wavePoint(s, hq, content, foam)
        return project(s, w.x, w.y + lift)
    }

    /// The rider drawing to show: sheet row, column, and a lean (radians) for plain riding.
    struct RiderDraw { var side = "BS", column = "trim", lean = 0.0 }

    func draw(session: GameSession, dt: Double, time: Double, spray: Spray? = nil, wipeout: Wipeout? = nil, rider look: RiderDraw = RiderDraw()) {
        let sim = session.sim, content = session.content, st = sim.st, view = session.pose
        let faceLen = Double(sim.faceLen) / Double(UNIT)
        faceWidth = faceLen * 0.85
        faceHeight = faceLen * 0.5
        let big = min(1, max(0, Double(sim.wave.heightMm - 1400) / 3200))

        let surferAt = wavePoint(view.s, view.h, content, view.foam)
        let follow = min(1, dt * 5)
        camX += (surferAt.x * 0.5 + faceWidth * 0.62 - camX) * follow
        camY += (surferAt.y * 0.55 + 5.6 + 3 * big + 3.2 - camY) * follow
        camS = view.s - (15 + 6 * big + 5)
        let on = { (s: Double, hq: Double) in self.back.at(self.onWave(s, hq, content, view.foam).point) }

        // Sky in seven bands down to the horizon, sea below it.
        let hy = Int(back.at(screen(0, horizon)).y.rounded())
        for k in 0..<7 { back.rows(hy * k / 7, hy * (k + 1) / 7, Palette.sky[k]) }
        back.rows(hy, back.h, Palette.sea)

        // The face: slices along the line, far to near, each cut into depth bands from the flats to the lip.
        var slices: [Double] = []
        var dz = 1.2
        while dz < 150 { slices.append(camS + dz); dz *= 1.1 }
        let rows = slices.map { s in edges.map { on(s, $0) } }
        for i in stride(from: rows.count - 2, through: 0, by: -1) {
            for b in 0..<7 { back.polygon([rows[i][b], rows[i][b + 1], rows[i + 1][b + 1], rows[i + 1][b]], Palette.bands[b]) }
        }
        // Dithered lines across the face every 3 m, so speed reads.
        var mark = (camS / 3).rounded(.up) * 3 + 3
        while mark < camS + 60 {
            for b in 1..<7 { back.line(on(mark, edges[b]), on(mark, edges[b + 1]), Palette.line, dither: true) }
            mark += 3
        }

        drawWake(st, view, content, dt, on)

        // White water: everything behind the foam front, flecked, with a rolling edge of puffs.
        if view.foam > camS + 1.2 {
            let white = slices.filter { $0 < view.foam } + [view.foam]
            for i in 0..<(white.count - 1) {
                for j in 0..<8 {
                    let a = Double(j) / 8, b = Double(j + 1) / 8
                    back.polygon([on(white[i], a), on(white[i], b), on(white[i + 1], b), on(white[i + 1], a)], Palette.foam)
                }
            }
            for i in 0...6 {
                let q = onWave(view.foam, Double(i) / 6, content, view.foam, lift: 0.3 * sin(time * 12 + Double(i) * 1.7))
                let c = back.at(q.point)
                back.disc(c.x, c.y, min(Double(q.unit / back.pixel) * 0.6, 26), Palette.foam, rim: Palette.puff)
            }
        }
        // Flecks in the foam, fixed to the water so they travel with it.
        if view.foam > camS + 1.2 {
            var fs = (camS + 1.2).rounded(.up)
            while fs < view.foam {
                for j in 0..<5 {
                    let n = (Int(fs) &* 73856093) ^ (j &* 19349663)
                    let q = on(fs + Double(n & 7) / 8, Double((n >> 3) & 15) / 16)
                    back.set(Int(q.x), Int(q.y), Palette.puff); back.set(Int(q.x) + 1, Int(q.y), Palette.puff)
                }
                fs += 1
            }
        }
        // The lip: a bright line two pixels wide along the top.
        for i in 0..<(rows.count - 1) { back.line(rows[i][7], rows[i + 1][7], Palette.foam, thick: 2) }

        front.clear()
        drawSurfer(st, view, content, look)
        drawSpray(spray, content, view.foam)
        drawWipeout(wipeout, view, content, time)
        back.commit()
        front.commit()
    }

    /// The board leaves a two-line track on the face that fades from foam to the speed-line colour.
    private func drawWake(_ st: FreeState, _ view: Pose, _ content: GameContent, _ dt: Double, _ on: (Double, Double) -> (x: Double, y: Double)) {
        for i in wake.indices { wake[i].age += dt }
        wake.removeAll { $0.age > 1.4 }
        if st.mode != .done && st.mode != .air && view.z <= 0.01 && dt > 0 { wake.append((view.s, view.h, 0)) }
        guard wake.count > 1 else { return }
        for i in 1..<wake.count {
            let a = wake[i - 1], b = wake[i]
            let c = b.age < 0.35 ? Palette.foam : Palette.line
            for side in [-0.03, 0.03] {
                let spread = side * (1 + b.age * 2)
                back.line(on(a.s, a.h + spread), on(b.s, b.h + spread), c, dither: b.age > 0.8)
            }
        }
    }

    /// Lip spray as pixel droplets in front of the rider.
    private func drawSpray(_ spray: Spray?, _ content: GameContent, _ foam: Double) {
        guard let spray = spray else { return }
        for (i, d) in spray.drops.enumerated() {
            let lip = wavePoint(d.s, 1.0, content, foam)
            let p = project(d.s, lip.x + d.x, lip.y + d.y)
            let r = Double(p.unit / front.pixel) * d.size * (1 - 0.7 * d.age / spray.life)
            let c = front.at(p.point)
            front.disc(c.x, c.y, r, i % 3 == 0 ? Palette.puff : Palette.foam)
        }
    }

    /// Wipeouts: the drawings play the fall; here the drawing is thrown or drifts, and the foam rolls over.
    /// Over the top: thrown up and out the back, board and surfer parting, then gone behind the wave.
    /// White water: a wall of foam rolls over the surfer, who tumbles under as the board pops up.
    private func drawWipeout(_ wipeout: Wipeout?, _ view: Pose, _ content: GameContent, _ time: Double) {
        let g = onWave(view.s, view.h, content, view.foam)
        let u = g.unit, o = g.point
        func pose(_ pivot: SKNode, _ holder: SKNode, dx: CGFloat, dy: CGFloat, turn: CGFloat, alpha: CGFloat) {
            let centre = CGPoint(x: o.x, y: o.y + 0.5 * u)
            pivot.position = CGPoint(x: centre.x + dx * u, y: centre.y + dy * u)
            holder.position = CGPoint(x: -centre.x, y: -centre.y)
            pivot.zRotation = turn
            pivot.alpha = alpha
        }
        guard let w = wipeout else {
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            pose(bodyPivot, bodyHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            return
        }
        let p = CGFloat(w.progress)
        switch w.kind {
        case .overTop:
            // Up for the first 45%, then down behind the lip and out of sight by 80%.
            let rise = sin(min(1, p / 0.45) * .pi / 2), fall = max(0, (p - 0.45) / 0.35)
            let gone = max(0, 1 - max(0, p - 0.65) / 0.15)
            // The drawings tumble; the drawing as a whole is thrown up and back, then drops behind the lip.
            pose(bodyPivot, bodyHolder, dx: -1.2 * p, dy: 2.4 * rise - 4.5 * fall * fall, turn: 0, alpha: gone)
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
        case .whiteWater:
            let under = min(1, p / 0.4)
            // The drawings go under and the board pops out; the drawing only drifts with the foam, and fades at the end.
            pose(bodyPivot, bodyHolder, dx: 0.4 * under, dy: -0.2 * under, turn: 0, alpha: max(0, 1 - max(0, p - 0.85) / 0.15))
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            // The foam swells over the spot (in front of the rider), then thins so the end of it is readable.
            let swell = min(1, p / 0.35), thin = p < 0.75 ? 1 : 1 - (p - 0.75) / 0.25 * 0.6
            for i in 0..<14 {
                let a = CGFloat(i) * 2.4, ring = CGFloat(i % 3) * 0.75
                let churn = CGFloat(sin(time * 14 + Double(i) * 1.9)) * 0.12
                let r = u * (0.35 + 0.85 * swell + churn) * thin
                let x = o.x + u * (cos(a) * ring * swell * 1.5), y = o.y + u * (sin(a) * ring * swell * 0.8 + 0.5 * swell)
                let q = front.at(CGPoint(x: x, y: y))
                front.disc(q.x, q.y, Double(r / front.pixel), i % 3 == 0 ? Palette.foam : Palette.puff, rim: Palette.puffShade)
            }
        }
    }

    private func drawSurfer(_ st: FreeState, _ view: Pose, _ content: GameContent, _ look: RiderDraw) {
        let g = onWave(view.s, view.h, content, view.foam, lift: view.z * 1.4)
        // In the air, a dithered shadow on the face below.
        if view.z > 0.05 {
            let p = onWave(view.s, view.h, content, view.foam), c = back.at(p.point), u = Double(p.unit / back.pixel)
            let rx = 0.9 * u, ry = max(0.5, 0.14 * u)
            let y0 = max(0, Int(c.y - ry)), y1 = min(back.h - 1, Int(c.y + ry))
            let x0 = max(0, Int(c.x - rx)), x1 = min(back.w - 1, Int(c.x + rx))
            if c.x.isFinite && c.y.isFinite && y0 <= y1 && x0 <= x1 { for y in y0...y1 {
                for x in x0...x1 where (x + y) & 1 == 0 {
                    let dx = (Double(x) - c.x) / rx, dy = (Double(y) - c.y) / ry
                    if dx * dx + dy * dy <= 1 { back.set(x, y, Palette.shadow) }
                }
            } }
        }

        // The drawing's pivot (the board's centre) sits on the wave; it is scaled so the body is bodyHeightM tall.
        guard let t = texture(side: look.side, column: look.column), let s = sprites else { rider.isHidden = true; return }
        rider.isHidden = false
        if rider.texture !== t { rider.texture = t; rider.size = t.size() }
        rider.position = g.point
        rider.setScale(g.unit * CGFloat(bodyHeightM) / CGFloat(s.pixelsPerBodyHeight))
        rider.zRotation = CGFloat(look.lean)
    }
}
