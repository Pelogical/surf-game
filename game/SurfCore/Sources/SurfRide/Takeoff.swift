// The takeoff in the approved look (wave-catching spec, briefs/wave-catching-spec.md section 6): sitting out the back
// with camera A over the shoulder looking at the horizon, the board turning to shore, paddling with camera B in front
// of the surfer looking back at the wave, then the pop-up while camera C arcs up and toward shore into the riding
// camera, so the hand-off has no cut. The swell is the same wave the ride uses; it reaches the surfer at the catch.
//
// The rules (SurfCore LiveCatch) decide the catch; this draws it. Poses are built on the code rig: seated straddling the
// board, prone paddling with alternating strokes, and a pop-up that blends prone into the riding stance.
import Foundation
import SurfCore

public enum TakeoffPhase: Equatable { case seated, turning, paddling, popping }

public struct TakeoffInput {
    public var phase = TakeoffPhase.seated
    /// Seconds in the phase.
    public var phaseT = 0.0
    /// Seconds until the face reaches the surfer (negative once it has).
    public var arriveIn = 4.0
    /// Seconds since the last paddle stroke (nil = none yet).
    public var sinceStroke: Double? = nil
    /// Strokes so far (alternate arms).
    public var strokes = 0
    /// The board's paddle speed as a fraction of what catches (LiveCatch.v), for the wake and the camera.
    public var speed = 0.0
    /// Where on the face the ride starts (0 lip .. 1 trough) and its heading, so the pop-up lands in the riding pose.
    public var rideS = 0.55, ridePhi = -35.0
    /// Compression for the standing part of the pop-up (the cutscene's drop and bottom turn); nil = the resting crouch.
    public var comp: Double? = nil
    public init() {}
}

extension RideScene {
    static let SWELL_WUPS = 4.0            // how fast the swell closes on the seated surfer (world units / s)

    /// mm relative to the surfer (x down the line, y up, z toward shore) -> world units.
    func mmV(_ a: [Int]?) -> V3 { guard let a = a, a.count == 3 else { return V3(0, 0, 0) }; return V3(Double(a[0]), Double(a[1]), Double(a[2])) / 609.6 }

    func fovF(_ deg: Int?) -> Double { deg.map { 65 / tan(Double($0) * Rig.D / 2) } ?? 150 }

    /// One takeoff frame. `cams` are the three camera keys from data/wave_catching.json.
    public func takeoffFrame(dt: Double, _ t: TakeoffInput, cams: WaveCatchConfig.Cameras) {
        let W = world
        if dt > 0 { W.tms += dt * 1000; W.flowT += dt * 1.5 * (W.H0 / 3).squareRoot(); W.propT += dt * 0.6 }
        W.newFrame()
        let S = W.section(rs.X)
        // Where the surfer is: out on the flats in front of the face until it arrives, then on the face.
        let popK = t.phase == .popping ? sstep(min(1, t.phaseT / 0.42)) : 0
        let bob = 0.04 * sin(W.tms * 0.0024)
        if t.arriveIn > 0 {
            let z = S.fw + t.arriveIn * RideScene.SWELL_WUPS
            rs.p = V3(rs.X, bob, z); rs.U = V3(0, 0, -1); rs.N = V3(0, 1, 0)
        } else {
            let s = 1 - min(1, -t.arriveIn * 1.4) * (1 - t.rideS) * max(0.35, popK)
            let F = faceFrame(rs.X, min(1, max(0, s)))
            rs.p = F.p; rs.U = F.U; rs.N = F.N; rs.s = s
        }
        // Heading: out to sea while seated, swing round to shore, paddle in at an angle, then the riding heading.
        let turnK = t.phase == .seated ? 0 : t.phase == .turning ? sstep(min(1, t.phaseT / 0.5)) : 1
        let paddlePhi = t.ridePhi * 0.5 - 40
        rs.phi = 90 + (paddlePhi - 90) * turnK + (t.ridePhi - paddlePhi) * popK
        rs.psi = rs.phi; rs.v = 0.4 + t.speed * 3; rs.omega = 0; rs.psiRate = 0; rs.roll = 0; rs.rail = 0; rs.pitch = 0
        rs.air = false; rs.wipe = 0
        let B = boardFrame()
        let pose = takeoffPose(B, t, popK: popK, dt: dt)
        lastPose = pose
        takeoffCamera(t, popK: popK, cams: cams, dt: dt)
        // Seated and turning, the legs hang in the water: hide what is below the surface at the board.
        if t.phase == .seated || t.phase == .turning, let w = world.cam.proj(rs.p.x, rs.p.y + 0.05, rs.p.z) { waterClipY = w.y } else { waterClipY = nil }
        if dt > 0 { emitLip(dt); stepParts(dt) }
        render(B, pose)
    }

    func takeoffPose(_ B: BoardBasis, _ t: TakeoffInput, popK: Double, dt: Double) -> RigPose {
        var seated = RigPose()
        seated.P = V3(-0.02, 0, 0.16); seated.sp = norm(V3(0.05, 0, 1)); seated.hf = V3(0.15, 0.18, 0.17); seated.hb = V3(0.1, -0.18, 0.17)
        seated.fa = V3(0.12, 0.26, -0.36); seated.ba = V3(0.12, -0.26, -0.36); seated.kf = V3(1, 0.3, 0); seated.kb = V3(1, -0.3, 0)
        seated.lk = norm(V3(1, 0, 0.15)); seated.hy = 0; seated.sw = 0
        var prone = RigPose()
        prone.P = V3(-0.12, 0, 0.07); prone.sp = norm(V3(1, 0, 0.12)); prone.fa = V3(-0.6, 0.05, 0.05); prone.ba = V3(-0.6, -0.05, 0.05)
        prone.kf = V3(0, 0, 1); prone.kb = V3(0, 0, 1); prone.lk = norm(V3(1, 0, 0.4)); prone.hy = 0; prone.sw = 0
        // alternating strokes: the arm that pulled sweeps back under, the other reaches forward
        let k = t.sinceStroke.map { min(1, $0 / 0.35) } ?? 1
        let reach = V3(0.32, 0.2, -0.02), pull = V3(-0.05, 0.22, -0.16), rest = V3(0.1, 0.22, 0.02)
        let a = t.sinceStroke == nil ? rest : mix3(reach, pull, sstep(k))
        let b = t.sinceStroke == nil ? rest : mix3(pull, reach, sstep(k))
        let left = t.strokes % 2 == 0
        prone.hf = prone.P + (left ? a : b); prone.hb = prone.P + (left ? b : a) * V3(1, -1, 1)
        var pose: RigPose
        switch t.phase {
        case .seated: pose = seated
        case .turning: pose = mixPose(seated, prone, sstep(min(1, t.phaseT / 0.5)))
        case .paddling: pose = prone
        case .popping:
            // push up, feet under, stand: prone -> a mid crouch -> the riding stance built from the board
            var cmd = BodyCommand(); cmd.comp = t.comp
            if t.comp != nil { settleCompression(cmd, dt: dt > 0 ? dt : 0.016) }
            let stand = buildPose(B, cmd, dt > 0 ? dt : 0.016)
            var push = prone; push.P = V3(-0.05, 0, 0.2); push.sp = norm(V3(0.6, 0, 0.8)); push.hf = V3(0.1, 0.18, 0.03); push.hb = V3(-0.05, -0.18, 0.03)
            pose = popK < 0.45 ? mixPose(prone, push, popK / 0.45) : mixPose(push, stand, (popK - 0.45) / 0.55)
        }
        if t.phase != .popping { BP = nil; rs.reset = true }
        rs.headH = (pose.P.z + norm(pose.sp).z * 0.3 + 0.175) * RideScene.RIG_K
        return pose
    }

    func takeoffCamera(_ t: TakeoffInput, popK: Double, cams: WaveCatchConfig.Cameras, dt: Double) {
        let p = rs.p
        func key(_ c: WaveCatchConfig.CameraKey) -> (V3, V3, Double) { (p + mmV(c.posMm), p + mmV(c.lookMm), fovF(c.fovDeg)) }
        let A = key(cams.A), Bk = key(cams.B)
        let bK = t.phase == .seated ? 0 : sstep(min(1, (t.phase == .turning ? t.phaseT : 9) / (Double(cams.B.blendMs ?? 600) / 1000)))
        // A -> B along an arc (up and toward shore at the middle)
        let arcB = V3(0, Double(cams.B.arcUpMm ?? 0), Double(cams.B.arcShoreMm ?? 0)) / 609.6 * (4 * bK * (1 - bK))
        var pos = mix3(A.0, Bk.0, bK) + arcB, look = mix3(A.1, Bk.1, bK), F = A.2 + (Bk.2 - A.2) * bK
        if t.phase == .popping {
            // C: arc into the riding camera
            camera(dt > 0 ? dt : 0.016)
            let cK = sstep(min(1, t.phaseT / (Double(cams.C.blendMs ?? 850) / 1000)))
            let arcC = V3(0, Double(cams.C.arcUpMm ?? 0), Double(cams.C.arcShoreMm ?? 0)) / 609.6 * (4 * cK * (1 - cK))
            pos = mix3(pos, camS.p, cK) + arcC; look = mix3(look, camS.t, cK); F = F + (camS.F - F) * cK
        } else {
            camS = CamS(); camS.p = pos; camS.t = look; camS.F = F; camS.initialised = true
        }
        _ = popK
        lookAt(pos, look)
        world.cam.F = F * World.pixelScale; world.cam.cy = Double(World.H) * 0.45; world.cam.cx = Double(World.W) / 2
        world.cam.basis()
    }
}

func mixPose(_ a: RigPose, _ b: RigPose, _ t0: Double) -> RigPose {
    let t = min(1, max(0, t0))
    func m(_ x: V3?, _ y: V3?, _ d: V3) -> V3 { mix3(x ?? d, y ?? d, t) }
    var p = RigPose()
    p.th = a.th + (b.th - a.th) * t; p.pi = a.pi + (b.pi - a.pi) * t; p.ro = a.ro + (b.ro - a.ro) * t
    p.P = mix3(a.P, b.P, t); p.hy = a.hy + (b.hy - a.hy) * t; p.sw = a.sw + (b.sw - a.sw) * t; p.st = a.st + (b.st - a.st) * t
    p.sp = norm(mix3(a.sp, b.sp, t)); p.hf = mix3(a.hf, b.hf, t); p.hb = mix3(a.hb, b.hb, t); p.lk = norm(mix3(a.lk, b.lk, t))
    p.fa = m(a.fa, b.fa, V3(0.23, 0, 0.035)); p.ba = m(a.ba, b.ba, V3(-0.27, 0, 0.035))
    p.kf = m(a.kf, b.kf, V3(0.35, 1, 0.25)); p.kb = m(a.kb, b.kb, V3(-0.35, 1, 0.25))
    p.lift = a.lift + (b.lift - a.lift) * t
    return p
}
