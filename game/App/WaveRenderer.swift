// Placeholder over-the-shoulder drawing: flat shapes, no art. The camera is the portrait camera of
// prototype/app/render_ots.js. Reads simulation state only.
import SpriteKit
import SurfCore

private func rgb(_ hex: Int) -> SKColor {
    SKColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
}

/// Overlapping circles in one path cancel each other out, so each gets its own node, kept and reused.
private final class Circles: SKNode {
    private static let radius: CGFloat = 50
    private var pool: [SKShapeNode] = []
    private var used = 0
    private let fills: [Int], edge: Int?

    init(fills: [Int], edge: Int? = nil) {
        self.fills = fills
        self.edge = edge
        super.init()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func clear() {
        pool.prefix(used).forEach { $0.isHidden = true }
        used = 0
    }

    func add(_ centre: CGPoint, _ r: CGFloat) {
        if used == pool.count {
            let n = SKShapeNode(circleOfRadius: Self.radius)
            n.fillColor = rgb(fills[used % fills.count])
            n.strokeColor = edge.map(rgb) ?? .clear
            n.lineWidth = edge == nil ? 0 : 5
            pool.append(n)
            addChild(n)
        }
        let n = pool[used]
        n.position = centre
        n.setScale(r / Self.radius)
        n.isHidden = false
        used += 1
    }
}

final class WaveRenderer: SKNode {
    private struct Projected { let point: CGPoint; let unit: CGFloat }

    // The camera is worked out in a 216 x 384 frame, then scaled to fill the screen.
    private let frameW = 216.0, frameH = 384.0
    // Positions across the face: 0 = trough, 1 = lip, negative = out in the flats.
    private let edges: [Double] = [-3.2, 0, 0.18, 0.36, 0.54, 0.72, 0.88, 1.0]
    private let bandColors = [0x1B6470, 0xBFF3E0, 0x63D6C0, 0x2BB3A6, 0x1B8C93, 0x17687F, 0x164A6B]

    private let sky = SKShapeNode(), sea = SKShapeNode()
    private var bands: [SKShapeNode] = []
    private let stripes = SKShapeNode(), foamFace = SKShapeNode(), foamPuffs = SKShapeNode(), lip = SKShapeNode()
    private let water = Circles(fills: [0xFFFFFF, 0xE4F7F1])
    private let wash = Circles(fills: [0xFFFFFF, 0xCDEDE6, 0xA9D8D2], edge: 0x3F8F96)
    // The board and the body hang from their own pivots, so a wipeout can throw them separately.
    private let boardPivot = SKNode(), boardHolder = SKNode(), bodyPivot = SKNode(), bodyHolder = SKNode()
    private let shadow = SKShapeNode(), board = SKShapeNode(), legs = SKShapeNode(), torso = SKShapeNode(), arms = SKShapeNode(), head = SKShapeNode()

    private var size = CGSize.zero
    private var camX = 0.0, camY = 3.0

    // Per-draw camera values.
    private var camS = 0.0, faceWidth = 1.0, faceHeight = 1.0
    private var scale = 1.0, offsetX = 0.0, offsetY = 0.0, horizon = 0.0

    override init() {
        super.init()
        func add(_ n: SKShapeNode, fill: Int? = nil, stroke: Int? = nil) {
            n.fillColor = fill.map(rgb) ?? .clear
            n.strokeColor = stroke.map(rgb) ?? .clear
            n.lineWidth = stroke == nil ? 0 : 1
            n.isAntialiased = false
            addChild(n)
        }
        add(sky, fill: 0x7B2B7F)
        add(sea, fill: 0x1C6A78)
        for c in bandColors { let n = SKShapeNode(); add(n, fill: c); bands.append(n) }
        add(stripes, stroke: 0xA9EAD6); stripes.alpha = 0.35
        add(foamFace, fill: 0xF4FFF9)
        add(foamPuffs, fill: 0xBFE6DC)
        add(lip, stroke: 0xF4FFF9)
        add(shadow, fill: 0x0A1E32); shadow.alpha = 0.45
        water.alpha = 0.9
        addChild(water)
        add(board, fill: 0xFFD23F, stroke: 0xC9951F)
        add(legs, stroke: 0x1A1F3A)
        add(torso, stroke: 0x1A1F3A)
        add(arms, stroke: 0xF0B890)
        add(head, fill: 0xF0B890, stroke: 0x3A2416)
        for n in [legs, torso, arms] { n.lineCap = .round }
        addChild(wash)
        for (pivot, holder, parts) in [(boardPivot, boardHolder, [board]), (bodyPivot, bodyHolder, [legs, torso, arms, head])] {
            for n in parts { n.removeFromParent(); holder.addChild(n) }
            pivot.addChild(holder)
            insertChild(pivot, at: children.firstIndex(of: wash)!)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func reset() { camX = 0; camY = 3 }

    func resize(_ newSize: CGSize) {
        size = newSize
        scale = max(Double(size.width) / frameW, Double(size.height) / frameH)
        offsetX = (Double(size.width) - frameW * scale) / 2
        offsetY = (Double(size.height) - frameH * scale) / 2
        horizon = frameH * 0.26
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

    private func polygon(_ points: [CGPoint], into path: CGMutablePath) {
        path.addLines(between: points)
        path.closeSubpath()
    }

    func draw(session: GameSession, dt: Double, time: Double, spray: Spray? = nil, wipeout: Wipeout? = nil) {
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

        let horizonY = screen(0, horizon).y
        sky.path = CGPath(rect: CGRect(x: 0, y: horizonY, width: size.width, height: size.height - horizonY), transform: nil)
        sea.path = CGPath(rect: CGRect(x: 0, y: 0, width: size.width, height: horizonY), transform: nil)

        // Slices of the wave along the line, near to far.
        var slices: [Double] = []
        var dz = 1.2
        while dz < 150 { slices.append(camS + dz); dz *= 1.13 }
        let rows = slices.map { s in edges.map { onWave(s, $0, content, view.foam).point } }
        for (k, node) in bands.enumerated() {
            let path = CGMutablePath()
            polygon(rows.reversed().map { $0[k] } + rows.map { $0[k + 1] }, into: path)
            node.path = path
        }

        // Lines across the face every 3 m, so speed reads.
        let stripePath = CGMutablePath()
        var mark = (camS / 3).rounded(.up) * 3
        while mark < camS + 60 {
            stripePath.addLines(between: edges.dropFirst().map { onWave(mark, $0, content, view.foam).point })
            mark += 3
        }
        stripes.path = stripePath

        // White water: everything behind the foam front.
        let foamPath = CGMutablePath(), puffPath = CGMutablePath()
        if view.foam > camS + 1.2 {
            let white = slices.filter { $0 < view.foam } + [view.foam]
            let low = white.map { onWave($0, 0, content, view.foam).point }
            let high = white.map { onWave($0, 1, content, view.foam).point }
            polygon(low.reversed() + high, into: foamPath)
            for i in 0...6 {
                let q = Double(i) / 6
                let p = onWave(view.foam, q, content, view.foam, lift: 0.3 * sin(time * 12 + Double(i) * 1.7))
                let r = p.unit * 0.6
                puffPath.addEllipse(in: CGRect(x: p.point.x - r, y: p.point.y - r, width: r * 2, height: r * 2))
            }
        }
        foamFace.path = foamPath
        foamPuffs.path = puffPath

        let lipPath = CGMutablePath()
        lipPath.addLines(between: rows.map { $0[edges.count - 1] })
        lip.path = lipPath
        lip.lineWidth = CGFloat(1.6 * scale)

        drawSurfer(st, view, content)
        drawSpray(spray, content, view.foam)
        drawWipeout(wipeout, view, content, time)
    }

    private func drawSpray(_ spray: Spray?, _ content: GameContent, _ foam: Double) {
        water.clear()
        if let spray = spray {
            for d in spray.drops {
                let lip = wavePoint(d.s, 1.0, content, foam)
                let p = project(d.s, lip.x + d.x, lip.y + d.y)
                let r = p.unit * CGFloat(d.size * (1 - 0.7 * d.age / spray.life))
                water.add(p.point, r)
            }
        }
    }

    /// Placeholder wipeouts, posed from how far through they are.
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
        wash.clear()
        guard let w = wipeout else {
            pose(boardPivot, boardHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            pose(bodyPivot, bodyHolder, dx: 0, dy: 0, turn: 0, alpha: 1)
            return
        }
        shadow.path = nil
        let p = CGFloat(w.progress)
        switch w.kind {
        case .overTop:
            // Up for the first 45%, then down behind the lip and out of sight by 80%.
            let rise = sin(min(1, p / 0.45) * .pi / 2), fall = max(0, (p - 0.45) / 0.35)
            let gone = max(0, 1 - max(0, p - 0.65) / 0.15)
            pose(bodyPivot, bodyHolder, dx: -2.2 * p, dy: 3.2 * rise - 4.5 * fall * fall, turn: 7 * p, alpha: gone)
            pose(boardPivot, boardHolder, dx: 1.4 * p, dy: 4.4 * rise - 5.5 * fall * fall, turn: -11 * p, alpha: gone)
        case .whiteWater:
            let under = min(1, p / 0.4)
            pose(bodyPivot, bodyHolder, dx: 0.8 * under, dy: -0.6 * under, turn: -5 * under, alpha: max(0, 1 - max(0, p - 0.25) / 0.2))
            let pop = max(0, min(1, (p - 0.2) / 0.55))
            pose(boardPivot, boardHolder, dx: -1.2 * pop, dy: 3.4 * sin(pop * .pi), turn: 10 * pop, alpha: max(0, 1 - max(0, p - 0.7) / 0.15))
            // The foam swells over the spot, then thins so the end of it is readable.
            let swell = min(1, p / 0.35)
            for i in 0..<14 {
                let a = CGFloat(i) * 2.4, ring = CGFloat(i % 3) * 0.75
                let churn = CGFloat(sin(time * 14 + Double(i) * 1.9)) * 0.12
                let r = u * (0.35 + 0.85 * swell + churn)
                let x = o.x + u * (cos(a) * ring * swell * 1.5), y = o.y + u * (sin(a) * ring * swell * 0.8 + 0.5 * swell)
                wash.add(CGPoint(x: x, y: y), r)
            }
            wash.alpha = p < 0.75 ? 1 : 1 - (p - 0.75) / 0.25 * 0.6
        }
    }

    private func drawSurfer(_ st: FreeState, _ view: Pose, _ content: GameContent) {
        let g = onWave(view.s, view.h, content, view.foam, lift: view.z * 1.4)
        let u = g.unit, o = g.point
        let air = st.mode == .air

        let shadowPath = CGMutablePath()
        if view.z > 0.05 {
            let p = onWave(view.s, view.h, content, view.foam)
            shadowPath.addEllipse(in: CGRect(x: p.point.x - 0.9 * p.unit, y: p.point.y - 0.12 * p.unit, width: 1.8 * p.unit, height: 0.24 * p.unit))
        }
        shadow.path = shadowPath

        // Heading 0 points into the screen; positive turns left, up the face. rot is in tenths of a degree.
        // Floater placeholder: the board turned across the lip and a low stance (the spray is drawn separately).
        let floating = st.floatT > 0
        let regather = st.mode == .move && st.trT > st.trSwing

        let a = CGFloat(floating ? 150 : normAng(st.ang)) / 1024 * 2 * .pi + (air ? CGFloat(view.rot) / 10 * .pi / 180 : 0)
        let bx = -sin(a), by = cos(a) * 0.5
        let length = 1.05 * u
        let nx = -by * 0.55, ny = bx * 0.28
        let half = 0.3 * u
        func at(_ along: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(x: o.x + bx * length * along + nx * half * across, y: o.y + by * length * along + ny * half * across)
        }
        let boardPath = CGMutablePath()
        polygon([at(1, 0), at(0.5, 2), at(-1, 1.6), at(-1, -1.6), at(0.5, -2)], into: boardPath)
        board.path = boardPath

        let lean = max(-1, min(1, sin(a) * 0.9))
        let crouch: CGFloat = st.dragging != 0 ? 0.5 : st.inTube != 0 || floating || regather ? 0.55 : st.mode == .move ? 0.68 : 0.88
        let hip = CGPoint(x: o.x - lean * 0.25 * u, y: o.y + 0.62 * u * crouch)
        let shoulder = CGPoint(x: hip.x - lean * 0.45 * u, y: hip.y + 0.62 * u * crouch)

        let legPath = CGMutablePath()
        legPath.addLines(between: [at(-0.42, 0), hip, at(0.32, 0)])
        legs.path = legPath
        legs.lineWidth = 0.24 * u

        let torsoPath = CGMutablePath()
        torsoPath.addLines(between: [hip, shoulder])
        torso.path = torsoPath
        torso.lineWidth = 0.44 * u

        let drop: CGFloat = st.dragging != 0 ? 0.5 * u : -0.05 * u
        let armPath = CGMutablePath()
        armPath.addLines(between: [
            CGPoint(x: shoulder.x - 0.55 * u, y: shoulder.y - 0.18 * u - (lean > 0 ? drop : 0) - lean * 0.2 * u),
            shoulder,
            CGPoint(x: shoulder.x + 0.55 * u, y: shoulder.y - 0.18 * u - (lean < 0 ? drop : 0) + lean * 0.2 * u),
        ])
        arms.path = armPath
        arms.lineWidth = 0.14 * u

        let r = 0.2 * u
        head.path = CGPath(ellipseIn: CGRect(x: shoulder.x - r, y: shoulder.y + 0.12 * u, width: r * 2, height: r * 2), transform: nil)
    }
}
