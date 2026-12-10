// The takeoff cutscene that starts every wave (owner 2026-12-09, after playing TestFlight build 3: the interactive
// lineup was unreadable). Not interactive: the surfer paddles in toward a camera on the beach, the wave lifts the board,
// the pop-up and the drop, then the camera blends into the riding camera and the rules take over. Timing and the shot
// come from data/wave_catching.json (`cutscene`, `camera.beach`, `camera.C`).
//
// The wave is the ride's own record: the caller sets the world's size (and a hollow lip) from it. The peak sits on the
// surfer for the drop; through the pop-up and the blend the surfer runs out ahead of it down the line, so the hand-off
// lands on the face the rules start the ride on (startSurferMm ahead of the white water) without the wave changing shape.
import Foundation
import SurfCore

public struct TakeoffCutscene {
    public let cfg: WaveCatchConfig.Cutscene
    public let cams: WaveCatchConfig.Cameras
    /// World units between the white water and the surfer when the ride starts (the rules' startSurferMm - startFoamMm).
    public var rideGap: Double
    /// Where on the face (0 lip .. 1 trough) and with which heading the rules start the ride.
    public var rideS = 0.55, ridePhi = -35.0

    public init(cfg: WaveCatchConfig.Cutscene, cams: WaveCatchConfig.Cameras, rideGapMm: Int) {
        self.cfg = cfg; self.cams = cams; rideGap = Double(rideGapMm) / 609.6
    }

    var paddle: Double { Double(cfg.paddleMs) / 1000 }
    var lift: Double { Double(cfg.liftMs) / 1000 }
    var pop: Double { Double(cfg.popMs) / 1000 }
    var blend: Double { Double(cfg.blendMs) / 1000 }
    var stroke: Double { Double(cfg.strokeMs) / 1000 }
    /// When the pop-up starts (and the camera starts blending into the riding camera).
    public var popAt: Double { paddle + lift }
    /// Seconds from the first frame to the hand-off.
    public var total: Double { popAt + max(pop, blend) }
    /// Where a consecutive ride in a session starts (seconds in): the shortened version.
    public var repeatStart: Double { min(popAt - 0.3, Double(cfg.repeatStartMs ?? 0) / 1000) }
    /// A tap may skip to the hand-off from here on.
    public var skipAfter: Double { Double(cfg.skipAfterMs) / 1000 }
    /// Where the peak is relative to the surfer while paddling and on the drop, in lengths of the pitching lip.
    var peakPhase: Double { Double(cfg.peakPhasePermille ?? -600) / 1000 }

    /// The takeoff pose's input at `t` seconds (phases, strokes, paddle speed).
    public func input(at t: Double) -> TakeoffInput {
        var i = TakeoffInput()
        i.rideS = rideS; i.ridePhi = ridePhi
        i.arriveIn = paddle - t
        if t < popAt {
            i.phase = .paddling; i.phaseT = t
            let n = Int(t / stroke)
            i.strokes = n + 1
            i.sinceStroke = t - Double(n) * stroke
            i.speed = min(1, t / paddle)
        } else {
            i.phase = .popping; i.phaseT = t - popAt; i.speed = 1
        }
        return i
    }
}

extension RideScene {
    /// One cutscene frame at `t` seconds. Set the world's size, hollowAt and the rider's X before the first frame.
    public func cutsceneFrame(dt: Double, at t0: Double, _ c: TakeoffCutscene) {
        let t = min(max(0, t0), c.total)
        let W = world
        if dt > 0 { W.tms += dt * 1000; W.flowT += dt * 1.5 * (W.H0 / 3).squareRoot(); W.propT += dt * 0.6 }
        // The peak on the surfer until the pop-up; then the surfer runs out ahead of it to the ride's start.
        let run = sstep((t - c.popAt) / (c.total - c.popAt))
        let dPeak = c.peakPhase * W.LP, dRide = W.LP - c.rideGap
        W.Xb = rs.X + lerp(dPeak, min(dPeak, dRide), run)
        W.newFrame()
        let S = W.section(rs.X)
        let i = c.input(at: t)
        let popK = i.phase == .popping ? sstep(min(1, i.phaseT / c.pop)) : 0
        let bob = 0.04 * sin(W.tms * 0.0024)
        if t < c.paddle {
            // out on the flats in front of the face, paddling in toward the beach while it comes
            rs.p = V3(rs.X, bob, S.fw + i.arriveIn * RideScene.SWELL_WUPS); rs.U = V3(0, 0, -1); rs.N = V3(0, 1, 0); rs.s = 1
        } else {
            // the face lifts the board toward the lip, then the drop to the bottom and out to where the ride starts
            let liftK = sstep((t - c.paddle) / c.lift)
            let liftS = Double(c.cfg.liftSPermille) / 1000, dropS = Double(c.cfg.dropSPermille) / 1000
            var s = 1 + (liftS - 1) * liftK
            if i.phase == .popping {
                s = liftS + (dropS - liftS) * popK
                let settle = sstep((t - c.popAt - c.pop) / max(0.001, c.total - c.popAt - c.pop))
                s += (c.rideS - dropS) * settle
            }
            let F = faceFrame(rs.X, min(1, max(0, s)))
            rs.p = F.p; rs.U = F.U; rs.N = F.N; rs.s = s
        }
        // Paddling in mostly toward the beach, then the drop's heading, then the bottom turn round to the ride's.
        let paddlePhi = -82.0, dropPhi = -68.0
        rs.phi = i.phase == .popping ? (dropPhi + (c.ridePhi - dropPhi) * run) : paddlePhi
        rs.psi = rs.phi
        rs.v = i.phase == .popping ? 1.2 + 2.4 * popK : 0.4 + i.speed * 2.2
        rs.omega = 0; rs.psiRate = 0; rs.pitch = 0
        // The redirect: the board goes onto its rail through the bottom turn (leaning the way the heading turns, as
        // RideAdapter leans it with the turn rate), and comes back flat for the hand-off, where the rules start at 0.
        rs.roll = 0; rs.rail = 0
        if i.phase == .popping {
            let u = min(1, max(0, (t - c.popAt) / max(0.001, c.total - c.popAt)))
            let turn: Double = c.ridePhi >= dropPhi ? 1 : -1
            rs.roll = RideScene.DROP_ROLL * turn * 4 * u * (1 - u)
            rs.rail = max(-1, min(1, rs.roll / 45))
        }
        rs.air = false; rs.wipe = 0
        let B = boardFrame()
        var input = i
        if i.phase == .popping {
            // Compress as the board meets the bottom (absorb the drop and load the rail), then extend into the ride.
            let land = sstep(min(1, i.phaseT / c.pop)), out = sstep((i.phaseT - c.pop) / max(0.001, c.total - c.popAt - c.pop))
            input.comp = 0.35 + 0.4 * land * (1 - out)
        }
        let pose = takeoffPose(B, input, popK: popK, dt: dt)
        lastPose = pose
        beachCamera(t, c, dt: dt)
        waterClipY = nil
        if dt > 0 { emitLip(dt); stepParts(dt) }
        render(B, pose)
    }

    /// The beach camera, blending into the riding camera from the pop-up on (along camera C's arc).
    func beachCamera(_ t: Double, _ c: TakeoffCutscene, dt: Double) {
        let key = c.cams.beach ?? c.cams.B      // data/wave_catching.json camera.beach; B only if it is missing
        let k = world.SZ, S = world.section(rs.X)
        let base = V3(rs.X, 0, S.fw)
        var pos = base + mmV(key.posMm) * k, look = rs.p + mmV(key.lookMm) * k, F = fovF(key.fovDeg), cy = 0.36   // horizon a third down: more wave, less sky
        if t >= c.popAt {
            camera(dt > 0 ? dt : 0.016)
            let cK = sstep((t - c.popAt) / c.blend)
            let arc = V3(0, Double(c.cams.C.arcUpMm ?? 0), Double(c.cams.C.arcShoreMm ?? 0)) / 609.6 * (4 * cK * (1 - cK)) * k
            pos = mix3(pos, camS.p, cK) + arc; look = mix3(look, camS.t, cK); F = F + (camS.F - F) * cK
            cy = lerp(cy, RideScene.RIDE_CY, cK)
        } else {
            camS = CamS(); camS.p = pos; camS.t = look; camS.F = F; camS.initialised = true
        }
        lookAt(pos, look)
        // F is in the 130-px reference like camS.F; the riding camera scales it the same way (RideScene.camera).
        world.cam.F = F * World.pixelScale; world.cam.cy = Double(World.H) * cy; world.cam.cx = Double(World.W) / 2
        world.cam.basis()
    }

    /// The riding camera's horizon height (RideScene.camera, out of the barrel), so the blend ends on it.
    static let RIDE_CY = 0.40
    /// Peak lean (degrees) on the rail through the takeoff's bottom turn (the rules lean up to 50 in a hard turn).
    static let DROP_ROLL = 30.0
}
