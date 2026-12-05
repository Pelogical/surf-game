// Placeholder over-the-shoulder drawing: flat shapes, no art. The camera is the portrait camera of
// prototype/app/render_ots.js. Reads simulation state only.
import SpriteKit
import SurfCore

private func rgb(_ hex: Int) -> SKColor {
    SKColor(red: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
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
    private let spray = SKShapeNode()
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
        add(spray, fill: 0xF4FFF9); spray.alpha = 0.8
        add(board, fill: 0xFFD23F, stroke: 0xC9951F)
        add(legs, stroke: 0x1A1F3A)
        add(torso, stroke: 0x1A1F3A)
        add(arms, stroke: 0xF0B890)
        add(head, fill: 0xF0B890, stroke: 0x3A2416)
        for n in [legs, torso, arms] { n.lineCap = .round }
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

    func draw(session: GameSession, dt: Double, time: Double) {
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

        drawSurfer(st, view, content, time)
    }

    private func drawSurfer(_ st: FreeState, _ view: Pose, _ content: GameContent, _ time: Double) {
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
        // Floater placeholder: the board turned across the lip, a low stance, and droplets thrown off under it.
        let floating = st.floatT > 0
        let regather = st.mode == .move && st.trExt == 0 && st.trT > st.trSwing
        let sprayPath = CGMutablePath()
        if floating {
            for i in 0..<7 {
                let phase = (time * 3 + Double(i) / 7).truncatingRemainder(dividingBy: 1)
                let r = u * CGFloat(0.14 * (1 - phase))
                let x = o.x + u * CGFloat(Double(i - 3) * 0.28), y = o.y - u * CGFloat(0.2 + phase * 0.9)
                sprayPath.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        }
        spray.path = sprayPath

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
