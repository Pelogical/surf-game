// Looping previews of Surf Style moves for the collection screen (and the tests that judge them). The pose comes from
// the same RideScene.buildPose the game rides with; only the board's motion is staged: a short scripted version of
// what the rules do in that slot (the turn's swing and rail, the pump cycle, an air's lift), identical for every move
// in a slot, so the difference between two cards is the animation and nothing else.
import Foundation

public struct StylePreview {
    public static let size = 160
    public var look = RigLook.rider
    public var stance = Stance.regular
    /// Frontside (rider faces the camera, as on a right-hander for a regular foot) or backside.
    public var frontside = true
    /// Rider scale in pixels per rig unit.
    public var scale = 92.0
    let sc = RideScene()

    public init() {
        sc.world.setSize(5); sc.world.Xb = 0
    }

    /// The staged board motion and body command at phase u of a slot (0..1).
    func stage(_ slot: StyleSlot, _ u: Double) -> (omega: Double, rail: Double, pitch: Double, lift: Double, c: BodyCommand) {
        var c = BodyCommand()
        let s = sin(Double.pi * min(1, max(0, u)))
        switch slot {
        case .pump:
            c.pump = 1; c.pumpPhase = u
            return (0, 0.25 * sin(2 * Double.pi * u), 0, 0, c)
        case .bottomTurn:
            c.comp = 0.45 + 0.25 * s
            return (160 * s, 0.85 * s, 0, 0, c)
        case .topTurnFS, .topTurnBS:
            c.comp = 0.35 + 0.2 * s; c.snapArms = u > 0.35 && u < 0.7
            return (-260 * s, -0.9 * s, -10 * s, 0, c)
        case .carve:
            c.comp = 0.45 + 0.2 * s
            return (-170 * s, -0.8 * s, 0, 0, c)
        case .air:
            c.comp = 0.3; c.airTuck = 0.6
            return (0, 0, 25 * cos(Double.pi * u), 0.55 * s, c)
        case .barrelFS, .barrelBS:
            c.tube = true; c.lookExit = true; c.comp = 0.62
            return (0, 0.3, 0, 0, c)
        case .takeoff:
            c.comp = 0.5 * (1 - u) + 0.35
            return (0, 0, 0, 0, c)
        default:
            return (0, 0, 0, 0, c)
        }
    }

    /// The pose of `move` (nil = the plain riding pose of its slot) at time t seconds into the loop.
    public func pose(_ slot: StyleSlot, _ move: StyleMove?, t: Double, dt: Double = 1.0 / 20) -> (RigPose, roll: Double, pitch: Double, lift: Double) {
        let sec = move?.seconds ?? 1.2
        let u = (t / sec).truncatingRemainder(dividingBy: 1)
        var lo = SurfStyleLoadout()
        if let m = move { lo.moves[slot] = m }
        sc.surfStyle = lo
        sc.stance = stance
        sc.waveDir = (stance == .regular) == frontside ? .right : .left
        let g = stage(slot, u)
        var rs = sc.rs
        rs.X = 3; rs.s = 0.45; rs.psi = 4; rs.phi = 4; rs.v = sc.world.PEEL
        rs.omega = g.omega; rs.psiRate = g.omega; rs.rail = g.rail; rs.roll = g.rail * 45
        rs.air = slot == .air && g.lift > 0.02
        sc.rs = rs
        sc.placeOnFace()
        if sc.rs.air { sc.rs.airU = sc.rs.U; sc.rs.airN = sc.rs.N }
        var c = g.c
        c.style = StyleMoment(slot: slot, u: u)
        sc.frame(dt: dt, body: c, draw: false)
        return (sc.lastPose, g.rail * 30, g.pitch, g.lift)
    }

    /// Starts a loop over: the pose smoothing begins from rest.
    public func restart() { sc.resetRider() }

    /// One RGBA frame (size x size) of the move at time t: the rider and board on a plain card with a water line.
    public func frame(_ slot: StyleSlot, _ move: StyleMove?, t: Double, background: RGB = RGB(26, 31, 58)) -> [UInt8] {
        let (p, roll, pitch, lift) = pose(slot, move, t: t)
        let N = StylePreview.size
        var px = [UInt8](repeating: 255, count: N * N * 4)
        let water = RGB(43, 110, 160), foam = RGB(191, 243, 224)
        let horizon = Int(Double(N) * 0.72)
        for y in 0..<N { for x in 0..<N {
            let c = y < horizon ? background : (y == horizon ? foam : water)
            let i = (y * N + x) * 4
            px[i] = UInt8(c.x); px[i + 1] = UInt8(c.y); px[i + 2] = UInt8(c.z)
        } }
        // The board's frame for the card: nose to the right, toes toward the camera (frontside) and a 3/4 view from a
        // little above; the turn's roll is about the board's length, pitch lifts the nose.
        let D = Rig.D, ro = roll * D, pt = pitch * D
        let H0 = V3(cos(pt), sin(pt), 0)
        let Y0 = V3(0, 0, frontside ? -1 : 1), Z0 = V3(-sin(pt), cos(pt), 0)
        let Y = norm(Y0 * cos(ro) + Z0 * sin(ro)), Z = norm(Z0 * cos(ro) - Y0 * sin(ro))
        let az = 0.32, el = 0.28
        let r = V3(cos(az), 0, -sin(az)), f0 = V3(-sin(az), 0, -cos(az))
        let u0 = V3(0, 1, 0)
        let f = norm(f0 * cos(el) - u0 * sin(el)), u = norm(cross(r, f))
        let goofy = !frontside
        let view = { (q: V3) -> V3 in
            let w = H0 * q.y + Y * q.x + Z * q.z
            return V3(dot(w, r), -dot(w, u), dot(w, f))
        }
        let cam = f * -1
        let toCam = V3(dot(cam, Y), dot(cam, H0), dot(cam, Z))
        let cv = Rig.sprite(p, look: look, S: scale, opt: Rig.Options(goofy: goofy, view: view, toCam: toCam))
        let cx = Double(N) * 0.5, cy = Double(horizon) - 4 - lift * scale * 0.55
        let OUT = RGB(10, 14, 30)
        for y in 0..<cv.h { for x in 0..<cv.w {
            let part = cv.part[y * cv.w + x]
            if part == .none || part == .shadow { continue }
            let X = Int(jround(cx - Double(cv.ox) + Double(x))), Yp = Int(jround(cy - Double(cv.oy) + Double(y)))
            if X < 0 || Yp < 0 || X >= N || Yp >= N { continue }
            let col = part == .ink ? OUT : Rig.color(part, Int(cv.tone[y * cv.w + x]), cv.look)
            let i = (Yp * N + X) * 4
            px[i] = UInt8(max(0, min(255, col.x))); px[i + 1] = UInt8(max(0, min(255, col.y))); px[i + 2] = UInt8(max(0, min(255, col.z)))
        } }
        return px
    }
}
