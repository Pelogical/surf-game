// The barrel view (sprint A, owner decisions 2026-12-05): a third-person camera behind the surfer looking down the
// line, drawn into a PixelCanvas at 2 points per art pixel like the riding view. Not a closed tube: the lip folds
// further over the deeper you are, its edge is clean white spray, the shore side is open (flats, horizon, sky) and the
// foot of the wave dithers into the flats. The rider is the sprite tool's barrel-camera drawing, put on the canvas pixel
// for pixel and never rotated. Also here: the tell (an overlay on the riding view before a hollow section) and the
// moment's timeline (swing in, covered, exit or fall, swing back). Reads simulation state only; every number is in
// data/presentation.json "barrel".
import SpriteKit
import SurfCore

/// What the barrel view draws in one frame. Built from the rules' state by GameScene; nothing here writes it back.
struct BarrelFrame {
    var hQ10 = 330.0                 // the rider's height on the face (blended between ticks)
    var sweetHQ10 = 330.0
    var bandHalfHQ10 = 190.0
    var depth = 0.5                  // 0 at the mouth ... 1 as deep as the barrel goes
    var foamGapM = 10.0              // rider back to the foam ball
    var swing = 1.0                  // 0 the riding camera ... 1 behind the surfer
    var exit = 0.0                   // 0 covered ... 1 burst out of the mouth
    var lane = false                 // the dotted sweet-spot lane
    var updraft = 0.0                // how fast the water is running up the wall now (HQ10 per second, read from the rules)
    var side = "BS"
    var column = "tubecam_hold"
    var time = 0.0
    var dt = 0.0
}

/// Colours of the barrel view, parsed once.
private struct BarrelColors {
    let wall, ceiling, exit, sky, flats: [UInt32]
    let rib, ribDark, glint, foot, lane, tell, white: UInt32

    init(_ c: Presentation.Barrel.Colors) {
        func hex(_ s: String) -> UInt32 { PixelCanvas.color(Int(s.dropFirst(), radix: 16) ?? 0) }
        wall = c.wall.map(hex); ceiling = c.ceiling.map(hex); exit = c.exit.map(hex); sky = c.sky.map(hex); flats = c.flats.map(hex)
        rib = hex(c.rib); ribDark = hex(c.ribDark); glint = hex(c.flatsGlint); foot = hex(c.foot); lane = hex(c.lane)
        tell = hex(c.tell); white = hex(c.white)
    }
}

final class BarrelRenderer: SKNode {
    let look: Presentation.Barrel
    private let colors: BarrelColors
    private let canvas = PixelCanvas()
    private var sprites: RiderSprites?
    private var spray: [(x: Double, y: Double, vx: Double, vy: Double, age: Double)] = []
    private var sprayDebt = 0.0
    private var seed: UInt32 = 0x9E3779B9
    /// How far the streaks of water rushing up the wall have climbed (degrees round the tube). Presentation only.
    private var rushPhase = 0.0
    /// Where the rider's pivot was drawn last frame (canvas pixels), for tests.
    private(set) var riderAt: (x: Int, y: Int) = (0, 0)
    /// Off: everything is placed but nothing is painted (tests).
    var paints = true

    init(presentation: Presentation) {
        look = presentation.barrel
        colors = BarrelColors(presentation.barrel.colors)
        super.init()
        addChild(canvas.node)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func setRider(_ s: RiderSprites) { sprites = s }

    func resize(_ size: CGSize) { canvas.resize(size, pixel: 2) }

    func reset() { spray = []; sprayDebt = 0; rushPhase = 0 }

    var canvasSize: (w: Int, h: Int) { (canvas.w, canvas.h) }
    /// A canvas pixel as last drawn (tests).
    func pixel(_ x: Int, _ y: Int) -> UInt32 { canvas.get(x, y) }

    // MARK: - Geometry (canvas pixels, y down; angles in degrees from straight down, + toward the wall)

    struct Geometry {
        var axisX = 0.0, axisY = 0.0, ring = 70.0
        var riderX = 0.0, riderY = 0.0
        var foldNear = 150.0, foldMouth = 95.0, exitR = 20.0
    }

    /// Where the tube's axis and the rider are this frame. The camera follows the rider's angle round the wave by
    /// `cameraFollow`, so the rider moves a little on screen and the tube turns the rest: thumb toward the wall,
    /// rider higher up the wall, on screen and in the rules alike.
    func geometry(_ f: BarrelFrame) -> Geometry {
        let v = look.view
        let w = Double(canvas.w), h = Double(canvas.h), rad = Double.pi / 180
        let rider = look.profileDeg(hQ10: f.hQ10), sweet = look.profileDeg(hQ10: f.sweetHQ10)
        let cam = sweet + (rider - sweet) * v.cameraFollow
        // The swing: the tube comes round from the side the riding camera looked at, and closes in.
        let s = f.swing * f.swing * (3 - 2 * f.swing)
        var g = Geometry()
        g.ring = v.ringRadiusPx * (1 + 0.6 * (1 - s))
        let ax = v.surferX * w + g.ring * sin(cam * rad), ay = v.surferY * h - g.ring * cos(cam * rad)
        g.axisX = ax + (1 - s) * w * 0.55
        g.axisY = ay - (1 - s) * h * 0.08
        g.riderX = g.axisX - g.ring * sin(rider * rad)
        g.riderY = g.axisY + g.ring * cos(rider * rad)
        let d = min(1, max(0, f.depth))
        g.foldNear = v.foldMinDeg + (v.foldMaxDeg - v.foldMinDeg) * d
        g.foldMouth = v.foldMinDeg
        // The opening ahead shrinks as the rider goes deeper and bursts open on the way out.
        let e = f.exit * f.exit
        g.exitR = v.exitRadiusPx + (v.exitMinPx - v.exitRadiusPx) * d
        g.exitR += (h * 1.2 - g.exitR) * e
        return g
    }

    // MARK: - Drawing

    func draw(_ f: BarrelFrame) {
        let g = geometry(f)
        riderAt = (Int(g.riderX.rounded(.down)), Int(g.riderY.rounded(.down)))
        advanceSpray(f, g)
        if let speed = look.view.rushDegPerS, let ref = look.view.rushRefHQ10PerS, ref > 0 {
            rushPhase += f.dt * speed * max(0, f.updraft) / ref
        }
        guard paints else { return }
        drawTube(f, g)
        drawSpray()
        if f.lane && f.exit == 0 { drawLane(f, g) }
        drawFoamBall(f)
        drawRider(f, g)
        canvas.commit()
    }

    private static let bayer: [Double] = [0.125, 0.625, 0.875, 0.375]

    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    @inline(__always) private func pick(_ ramp: [UInt32], _ k: Double, _ x: Int, _ y: Int) -> UInt32 {
        // A 2 x 2 ordered dither between neighbouring tones keeps the ramps in the pixel style.
        let n = Double(ramp.count - 1), v = min(n, max(0, k * n))
        let i = Int(v), frac = v - Double(i)
        let bayer = Self.bayer[(y & 1) * 2 + (x & 1)]
        return ramp[min(ramp.count - 1, i + (frac > bayer ? 1 : 0))]
    }

    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    private func drawTube(_ f: BarrelFrame, _ g: Geometry) {
        let v = look.view, c = colors
        let W = canvas.w, H = canvas.h
        let ribPhase = f.time * v.ribSpeedMmps / 1000 * 0.35
        let zMouth = max(1.05, g.ring / max(1, g.exitR))
        let footLo = -v.footDeg, toDeg = 180 / Double.pi
        let glintT = Int(f.time * 6)
        let rushDeg = v.rushDegPerS != nil ? max(4, v.rushStreakDeg ?? 26) : 0, rushAt = rushPhase
        for y in 0..<H {
            let dy = Double(y) + 0.5 - g.axisY
            for x in 0..<W {
                let dx = Double(x) + 0.5 - g.axisX
                let r = max(0.5, (dx * dx + dy * dy).squareRoot())
                var th = atan2(-dx, dy) * toDeg            // 0 straight down, + toward the wall (screen left)
                if th < -90 { th += 360 }                    // -90 ... 270: the lip can reach past straight up
                let col: UInt32
                if r < g.exitR {
                    // The opening ahead: the bright world outside the mouth.
                    col = dy < 0 ? pick(c.exit, 1 - 0.5 * r / g.exitR, x, y) : pick(c.flats, 0.7 + 0.3 * (1 - r / g.exitR), x, y)
                } else {
                    let z = g.ring / r                       // 1 on the rider's ring, more ahead, less behind
                    let ahead = min(1, max(0, (z - 1) / (zMouth - 1)))
                    let fold = z <= 1 ? g.foldNear + (1 - z) * 20 : g.foldNear + (g.foldMouth - g.foldNear) * ahead
                    let arc = r * Double.pi / 180            // pixels per degree at this radius
                    let footBlend = v.footBlendPx / arc
                    if th > fold || th < footLo - footBlend || (th < footLo && ((x + y) & 1) == 0) {
                        // Open: the shore side, flats below the horizon, sky above.
                        if dy < 0 {
                            col = pick(c.sky, min(1, (-dy) / (Double(H) * 0.5)), x, y)
                        } else {
                            let k = min(1, dy / (Double(H) * 0.45))
                            let glint = ((x * 7 + y * 13 + glintT) % 61) == 0 && k > 0.2
                            col = glint ? c.glint : pick(c.flats, 1 - k, x, y)
                        }
                    } else if (fold - th) * arc < v.edgePx {
                        col = c.white                        // the lip's edge: clean white
                    } else {
                        let k = (th - footLo) / max(1, fold - footLo)       // 0 at the foot ... 1 at the lip
                        let light = min(1, max(0, 1 - r / (g.ring * 2.4)))  // brighter toward the opening
                        let u = log2(z) * v.ribsPerRing / 4 + ribPhase
                        let rib = u - u.rounded(.down) < 0.07
                        if th < footLo + 8 && dy > 0 {
                            col = c.foot                     // the foot, where the face meets the flats
                        } else if th > 135 && k < 0.92 {
                            col = rib ? c.ribDark : pick(c.ceiling, 0.25 + 0.75 * light, x, y)
                        } else if rib && k > 0.15 {
                            col = k > 0.45 ? c.rib : c.ribDark
                        } else if rushDeg > 0 && k > 0.08 && k < 0.9, Self.rushStreak(u: u, th: th, at: rushAt, every: rushDeg) {
                            col = k > 0.35 ? c.rib : c.ribDark      // water rushing up the wall toward the lip
                        } else {
                            col = pick(c.wall, 0.12 + 0.5 * k + 0.4 * light, x, y)
                        }
                    }
                }
                canvas.set(x, y, col)
            }
        }
    }

    /// A streak of water climbing the wall: thin columns down the barrel (every other one, picked by a hash), each
    /// broken into dashes that move toward the lip as `at` grows.
    @inline(__always) static func rushStreak(u: Double, th: Double, at: Double, every: Double) -> Bool {
        let w = u * 3, lane = Int(w.rounded(.down))
        guard w - w.rounded(.down) < 0.4 else { return false }
        let h = UInt32(truncatingIfNeeded: lane &* 73_856_093) ^ 0x5BD1_E995
        guard (h >> 3) & 1 == 0 else { return false }
        let q = (th - at) / every + Double(h % 7) / 7
        return q - q.rounded(.down) < 0.22
    }

    private func rand() -> Double {
        seed ^= seed << 13; seed ^= seed >> 17; seed ^= seed << 5
        return Double(seed % 10000) / 10000
    }

    /// White spray off the lip's edge, blowing past toward the camera; a burst of it on the way out of the mouth.
    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    private func advanceSpray(_ f: BarrelFrame, _ g: Geometry) {
        let v = look.view, life = v.sprayLifeMs / 1000
        sprayDebt += f.dt * v.sprayPerSecond * (f.exit > 0 ? 4 : 1) * f.swing
        let rad = Double.pi / 180
        while sprayDebt >= 1 {
            sprayDebt -= 1
            // From the lip edge somewhere between the opening and the rider's ring.
            let r = g.exitR + (g.ring * 1.3 - g.exitR) * rand()
            let z = g.ring / r, zMouth = max(1.05, g.ring / max(1, g.exitR))
            let ahead = min(1, max(0, (z - 1) / (zMouth - 1)))
            let th = (z <= 1 ? g.foldNear : g.foldNear + (g.foldMouth - g.foldNear) * ahead) * rad
            let x = g.axisX - r * sin(th), y = g.axisY + r * cos(th)
            // Outward from the axis (toward the camera), falling.
            let ox = (x - g.axisX) / r, oy = (y - g.axisY) / r, speed = 40 + 60 * rand()
            spray.append((x, y, ox * speed, oy * speed + 10, 0))
        }
        for i in spray.indices {
            spray[i].age += f.dt
            spray[i].x += spray[i].vx * f.dt
            spray[i].y += spray[i].vy * f.dt
            spray[i].vy += 60 * f.dt
            spray[i].vx *= 1 + f.dt * 0.8; spray[i].vy *= 1 + f.dt * 0.5     // speeding up as it nears the camera
        }
        spray.removeAll { $0.age > life || $0.x < -4 || $0.y < -4 || $0.x > Double(canvas.w) + 4 || $0.y > Double(canvas.h) + 4 }
    }

    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    private func drawSpray() {
        for p in spray {
            let x = Int(p.x), y = Int(p.y)
            canvas.set(x, y, colors.white)
            if p.age > 0.3 { canvas.set(x + 1, y, colors.white) }
        }
    }

    /// Dots along the sweet line ahead, drifting toward the rider.
    private func drawLane(_ f: BarrelFrame, _ g: Geometry) {
        let th = look.profileDeg(hQ10: f.sweetHQ10) * Double.pi / 180
        let phase = (f.time * 1.6).truncatingRemainder(dividingBy: 1)
        for k in 0..<look.view.laneDots {
            let r = g.ring * pow(0.74, Double(k + 1) - phase)
            guard r > g.exitR + 2 else { continue }
            let x = Int(g.axisX - r * sin(th)), y = Int(g.axisY + r * cos(th))
            for (dx, dy) in [(0, 0), (1, 0), (0, 1), (1, 1)] { canvas.set(x + dx, y + dy, colors.lane) }
        }
    }

    /// The foam ball chasing from behind: white coming in from the bottom corners as it closes in.
    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    private func drawFoamBall(_ f: BarrelFrame) {
        let v = look.view
        let near = min(1, max(0, (3.0 - f.foamGapM) / 3.0))
        guard near > 0 else { return }
        let reach = v.foamBallMaxPx * near, W = canvas.w, H = canvas.h
        let t = UInt32(f.time * 12)
        for y in max(0, H - Int(reach) - 4)..<H {
            for x in 0..<W {
                let dl = (Double(x * x) + Double((H - y) * (H - y))).squareRoot()
                let dr = (Double((W - x) * (W - x)) + Double((H - y) * (H - y))).squareRoot()
                let d = min(dl, dr)
                var hsh = UInt32(truncatingIfNeeded: x &* 73856093) ^ UInt32(truncatingIfNeeded: y &* 19349663) ^ (t &* 83492791)
                hsh ^= hsh >> 13
                if d < reach * (0.75 + 0.25 * Double(hsh % 100) / 100) { canvas.set(x, y, colors.white) }
            }
        }
    }

    /// The rider's drawing, pivot on the rider's point, one sprite pixel per canvas pixel, never rotated.
    // Optimised even in Debug builds: run from Xcode onto the phone, the barrel view must still keep up.
    @_optimize(speed)
    private func drawRider(_ f: BarrelFrame, _ g: Geometry) {
        guard let s = sprites, let px = s.pixels(side: f.side, column: f.column) else { return }
        let ox = riderAt.x - s.manifest.pivot[0], oy = riderAt.y - s.manifest.pivot[1]
        for y in 0..<s.cellH {
            let row = y * s.cellW
            for x in 0..<s.cellW {
                let c = px[row + x]
                if c != 0 { canvas.set(ox + x, oy + y, c) }
            }
        }
    }
}

/// The tell: drawn over the riding view (WaveRenderer is not touched) in the seconds before a hollow section throws.
/// Lines up the face, the section ahead stands taller, its lip whitens. No text. Screen fractions along
/// `tell.lipLine`; `intensity` 0...1 builds over `tell.leadMs`.
final class BarrelTell: SKNode {
    private let tell: Presentation.Barrel.Tell
    private let colors: BarrelColors
    private let canvas = PixelCanvas()

    init(presentation: Presentation) {
        tell = presentation.barrel.tell
        colors = BarrelColors(presentation.barrel.colors)
        super.init()
        addChild(canvas.node)
        isHidden = true
    }

    required init?(coder aDecoder: NSCoder) { fatalError("not used") }

    func resize(_ size: CGSize) { canvas.resize(size, pixel: 2) }

    /// The tell's strength from the time (seconds) until the section throws.
    static func intensity(secondsToThrow t: Double, leadMs: Int) -> Double {
        let lead = Double(leadMs) / 1000
        return min(1, max(0, 1 - t / lead))
    }

    func draw(intensity k: Double, time: Double) {
        isHidden = k <= 0
        guard k > 0 else { return }
        canvas.clear()
        let W = Double(canvas.w), H = Double(canvas.h)
        let a = tell.lipLine[0], b = tell.lipLine[1]
        let x0 = a[0] * W, y0 = a[1] * H, x1 = b[0] * W, y1 = b[1] * H
        let whiten = k >= Double(tell.whitenAtQ10) / 1024
        let wall = colors.wall[5]
        // The section standing up: a hump above the lip line, tallest two thirds of the way along.
        for xi in Int(x0)..<Int(x1) {
            let u = (Double(xi) - x0) / (x1 - x0)
            let base = y0 + (y1 - y0) * u
            let bump = sin(min(1, u / 0.66) * Double.pi / 2) * (u > 0.66 ? max(0, 1 - (u - 0.66) / 0.34 * 0.5) : 1)
            let rise = Double(tell.standPx) * k * bump
            let top = Int((base - rise).rounded())
            for y in top..<Int(base.rounded()) { canvas.set(xi, y, wall) }
            canvas.set(xi, top - 1, whiten ? colors.white : colors.tell)
            if whiten && Int(time * 20 + Double(xi)) % 5 == 0 { canvas.set(xi, top - 2, colors.white) }
        }
        // Lines running up the face toward it, drawn in as the tell builds.
        let n = tell.lines, shift = (time * 0.6).truncatingRemainder(dividingBy: 1)
        for i in 0..<n {
            let u = (Double(i) + shift) / Double(n)
            let tx = x0 + (x1 - x0) * u, ty = y0 + (y1 - y0) * u + 3
            let len = 26 * k
            canvas.line((tx - len * 0.55, ty + len), (tx, ty), colors.tell, dither: !whiten)
        }
        canvas.commit()
    }
}

/// The moment around a barrel, in real time: the camera swinging in, covered, the exit (spray past, a short pause,
/// the big hit, the pot banking, the camera swinging back) or the fall (the pot lost, the fall drawing, then the
/// white-water wipeout). No SpriteKit, so it is tested on its own.
struct BarrelMoment {
    enum Phase: Equatable { case off, covered, exitSpray, exitPause, banking, falling }
    enum Beat: Equatable { case exitHit }

    let look: Presentation.Barrel
    private(set) var phase = Phase.off
    private(set) var t = 0.0
    /// 0 the riding camera ... 1 behind the surfer.
    private(set) var view = 0.0
    private var viewFrom = 0.0, viewTo = 0.0, viewT = 0.0, viewDur = 0.0
    /// The pot as the rules have it, and as shown (counting up).
    private(set) var pot = 0
    private(set) var potShown = 0.0
    /// Banked on the exit, not yet counted into the score on screen.
    private(set) var unbanked = 0.0
    private(set) var banked: Int?
    private(set) var lost: Int?
    private(set) var fallReason = ""
    private(set) var exit = 0.0

    init(look: Presentation.Barrel) { self.look = look }

    private mutating func swing(to target: Double, ms: Int) {
        viewFrom = view; viewTo = target; viewT = 0; viewDur = Double(ms) / 1000
    }

    mutating func reset() { self = BarrelMoment(look: look) }

    mutating func entered() {
        phase = .covered; t = 0; pot = 0; potShown = 0; banked = nil; lost = nil; exit = 0; unbanked = 0
        swing(to: 1, ms: look.swing.inMs)
    }

    mutating func potTick(_ milli: Int) { pot = milli }

    mutating func exited(points: Int) {
        guard phase == .covered else { return }
        pot = points; banked = points; unbanked = Double(points)
        phase = .exitSpray; t = 0
    }

    mutating func fell(reason: String, lost milli: Int) {
        phase = .falling; t = 0; lost = milli; fallReason = reason; pot = 0
    }

    /// The ride ended some other way while covered: back to the riding camera.
    mutating func endQuietly() {
        guard phase == .covered else { return }
        phase = .off; swing(to: 0, ms: look.swing.outMs)
    }

    /// The barrel's fall drawing has played; the white-water wipeout can take over.
    var fallOver: Bool { phase == .falling && t >= Double(look.pot.fallMs) / 1000 }
    /// Something of the barrel is on screen.
    var showing: Bool { view > 0.001 }
    /// The pot on screen: counting while covered, the banked amount while it counts into the score, the lost amount.
    var potText: (value: Double, state: String)? {
        switch phase {
        case .covered: return potShown > 0 ? (potShown, "counting") : nil
        case .exitSpray, .exitPause: return (Double(banked ?? 0), "banking")
        case .banking: return unbanked > 0.5 ? (unbanked, "banking") : nil
        case .falling: return t < Double(look.pot.lostHoldMs) / 1000 ? (Double(lost ?? 0), "lost") : nil
        case .off: return nil
        }
    }

    mutating func advance(_ dt: Double) -> [Beat] {
        t += dt
        var beats: [Beat] = []
        if viewDur > 0 {
            viewT = min(viewDur, viewT + dt)
            let k = viewT / viewDur
            view = viewFrom + (viewTo - viewFrom) * k * k * (3 - 2 * k)
        } else { view = viewTo }
        // The pot counts up to the rules' figure with a short lag.
        // It closes the gap over about countUpMs, never slower than 1 point a second, and lands on the figure exactly.
        let lag = max(0.001, Double(look.pot.countUpMs) / 1000), gap = Double(pot) - potShown
        let step = max(abs(gap) * min(1, dt / lag), 1000 * dt)
        potShown = abs(gap) <= step ? Double(pot) : potShown + (gap > 0 ? step : -step)
        switch phase {
        case .exitSpray:
            exit = min(1, t / (Double(look.exit.sprayMs) / 1000))
            if exit >= 1 { phase = .exitPause; t = 0 }
        case .exitPause:
            if t >= Double(look.exit.pauseMs) / 1000 {
                phase = .banking; t = 0
                beats.append(.exitHit)
                swing(to: 0, ms: look.swing.outMs)
            }
        case .banking:
            let hold = Double(look.pot.bankHoldMs) / 1000
            unbanked = Double(banked ?? 0) * max(0, 1 - t / hold)
            if t >= hold { phase = .off; unbanked = 0; banked = nil; exit = 0 }
        case .falling:
            if fallOver && viewTo != 0 { swing(to: 0, ms: look.swing.outMs) }
        case .covered, .off: break
        }
        return beats
    }
}
