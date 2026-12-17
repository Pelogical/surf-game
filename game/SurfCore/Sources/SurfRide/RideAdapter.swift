// Drives the approved look from the rules. FreeSim (integer, 60 Hz) decides where the board is; this maps its state
// onto the v5 world each drawn frame and says what the body is doing. It reads the rules and never writes them.
//
// Mapping (1 world unit = 2 ft = 0.6096 m; X down the line, the break point Xb, the face parameter s 0 = lip, 1 = trough):
//   X        = st.s / UNIT / 0.6096                  the board's place down the line
//   Xb       = foam X + LP                            the white water is where the lip lands (phase 1 = Xb - LP)
//   s        = 1 - hF / 65536                         FreeSim's height on the face, 0 trough .. 65536 lip
//   phi, psi = normAng(ang) * 360 / 1024              heading, + toward the wall; no slide in the rules
//   v        = st.v (mm/s) / 609.6
//   omega    = smoothed d(phi)/dt
import Foundation
import SurfCore

public struct RideAdapter {
    public static let M_PER_WU = 0.6096
    var lastPhi: Double? = nil
    /// Last apply's rules tube, for the pull-in squeeze and the exit spit (spray burst, camera flash).
    var wasInBarrel = false
    var omegaS = 0.0
    var waveMm = -1
    /// The drawn pump phase (0..1, wrapping) and weight, eased toward the rules' each frame.
    var pumpPh = 0.0, pumpW = 0.0
    /// Surf Style clocks: the bottom turn running (s, and its weight easing out), time in the tube, the trim loop.
    var btT = -1.0, btOut = 0.0, tubeT = 0.0, cruiseT = 0.0
    public private(set) var body = BodyCommand()
    /// The assisted top turn's camera move and slowdown (ManeuverCam): updated here each frame, read by the app.
    public var maneuver = ManeuverCam()
    public init() {}

    /// How far ahead of the rules' tube the lip starts to throw (m).
    static let pitchLeadM = 2.5
    /// The last metres of the rules' tube over which the thrown curtain lifts and opens (World.mouthAt).
    static let mouthOpenM = 4.5
    /// The thrown lip ends this quickly past the rules' tube end (world units), so the mouth keeps the full curl's
    /// outline (a ring) instead of a stack of ever smaller lips that read as a flat-topped window.
    static let mouthRampWU = 0.9
    /// Barrel anticipation: how long ahead of the break a barrel section starts to show (s); data/barrel_flow.json.
    public var formingLeadS = 4.0
    /// The wave record's barrel sections laid out along X (World.formingAt): 1 over each section and the stretch its lip
    /// covers past it, easing in over a lead-in before it (the face steepens before the hollow) and out after.
    public static func formingAt(_ zones: [FreeSim.BarrelZone]) -> ((Double) -> Double)? {
        if zones.isEmpty { return nil }
        let z = zones.map { (x0: Double($0.startMm) / 609.6, x1: Double($0.endMm + $0.barrelMm) / 609.6) }
        return { X in
            var best = 0.0
            for r in z {
                let lead = min(12, max(4, 0.35 * (r.x1 - r.x0)))
                let v = X < r.x0 ? sstep(1 - (r.x0 - X) / lead) : X > r.x1 ? sstep(1 - (X - r.x1) / 3) : 1
                best = max(best, v)
            }
            return best
        }
    }
    public mutating func reset() { lastPhi = nil; omegaS = 0; body = BodyCommand(); pumpPh = 0; pumpW = 0; maneuver.reset(); pitchReset = true; wasInBarrel = false; btT = -1; btOut = 0; tubeT = 0; cruiseT = 0 }
    /// The next apply drops the thrown lip at once (a new ride must not inherit the last ride's barrel).
    var pitchReset = false
    /// Free movement (Jack 2026-12-11): the barrel grows out of the white water and folds in behind the rider. The
    /// caller passes the span from the white water only, and the lip throws over it wherever the rider is (never a
    /// lip pitching on its own ahead of them).
    public var barrelFromFoam = false

    /// - Parameters:
    ///   - inBarrel: the rules have the surfer covered (st.inTube).
    ///   - barrelAhead: a barrel section is coming (FreeSim.hollowAhead), so the camera may start early.
    ///   - fell: the ride ended in a fall; `fallT` seconds since.
    ///   - barrelSpanMm: where the rules throw a barrel, as (start, end) mm ahead of the white water, or nil. The lip
    ///     is hollow there (World.hollowAt), so the room under it is the wave's, never a scaled rider.
    public mutating func apply(_ st: FreeState, waveHeightMm: Int, inBarrel: Bool, barrelAhead: Bool, fell: Bool, fallT: Double,
                               barrelSpanMm: (Int, Int)? = nil, tube: FreeSim.TubeView? = nil, flow: BarrelFlow? = nil, to sc: RideScene, dt: Double) {
        let W = sc.world
        if waveHeightMm != waveMm { waveMm = waveHeightMm; W.setSize(Double(waveHeightMm) / 304.8) }
        let wu = Double(UNIT) * RideAdapter.M_PER_WU
        let X = Double(st.s) / wu, foamX = Double(st.foam) / wu
        W.Xb = foamX + W.LP
        W.formingLeadWU = Double(max(1000, st.peelMmps)) / 609.6 * formingLeadS
        var pitchAhead = false
        if let (a, b) = barrelSpanMm {
            let x0 = foamX + Double(a) / 609.6, x1 = foamX + Double(b) / 609.6, ramp = 2.5
            // The lip starts to throw just before the rules call the tube, so it is over the rider on the first tube frame.
            pitchAhead = barrelFromFoam || (x0 - X < RideAdapter.pitchLeadM / RideAdapter.M_PER_WU && X < x1)
            W.hollowAt = { X in sstep(min((X - x0) / ramp + 1, (x1 - X) / RideAdapter.mouthRampWU + 1)) }   // eased: no crease where the barrel starts
            let mw = min(RideAdapter.mouthOpenM / RideAdapter.M_PER_WU, 0.4 * max(0, x1 - x0))
            W.mouthAt = { X in mw > 0 ? sstep(1 - (x1 - X) / mw) : 0 }   // the curtain lifts and opens toward the exit
            sc.rs.coverFrontX = x1 + RideAdapter.mouthRampWU
        } else { W.hollowAt = nil; W.mouthAt = nil; sc.rs.coverFrontX = nil }
        // The lip throws over the rules' tube while the surfer is in it or about to be (fast in, slower out as the barrel
        // closes behind). The build 5 barrel shot (.inside, the A/B switch) keeps the old lip.
        let pitch = RideScene.barrelShot != .inside && (inBarrel || pitchAhead)
        if pitchReset { W.tubePitch = 0; pitchReset = false }
        if dt > 0 { W.tubePitch += ((pitch ? 1 : 0) - W.tubePitch) * min(1, dt / (pitch ? 0.2 : 0.6)) }
        let phi = Double(normAng(st.ang)) * 360 / 1024
        var rs = sc.rs
        if let lp = lastPhi, dt > 0 {
            let raw = (phi - lp) / dt
            omegaS += (raw - omegaS) * min(1, dt * 14)
        } else if dt > 0 { omegaS = 0 }
        if dt > 0 { lastPhi = phi }
        let air = st.z > 0
        rs.X = X; rs.s = min(1, max(0, 1 - Double(st.hF) / 65536))
        rs.v = Double(st.v) / 609.6
        rs.omega = omegaS; rs.psiRate = omegaS
        rs.phi = phi + (air ? Double(st.rot) : 0); rs.psi = phi
        if dt > 0 {
            // Pumping is pressed through the legs, not rocked: the rail changes stay small while the pump cycle is on.
            let rollMax = 50 - 32 * pumpW
            rs.roll += (max(-rollMax, min(rollMax, omegaS * rs.v * 0.012 * (1 - 0.5 * pumpW))) - rs.roll) * min(1, 10 * dt)
            rs.rail = max(-1, min(1, rs.roll / 45))
        }
        if air {
            if !rs.air { rs.airU = rs.U; rs.airN = rs.N }
            rs.air = true
            let lip = sc.faceFrame(X, 0)
            let up = Double(st.z) / wu
            rs.p = lip.p + V3(0, up, 0) + lip.N * 0.3
            let d = Double.pi / 180
            rs.vel = V3(cos(rs.psi * d) * rs.v, Double(st.vz) / 609.6, 0)
            rs.roll *= max(0, 1 - 4 * dt); rs.rail = 0
        } else {
            if rs.air { rs.land = 1; rs.impact = 0.6; rs.air = false; rs.airU = nil; rs.airN = nil }
        }
        let low = rs.s > 0.62, turning = abs(omegaS) > 60
        rs.lowTurn = low && turning
        rs.barrelIntent = barrelAhead || inBarrel
        // Barrel anticipation: the phase, and how close the barrel is to taking the rider (the camera's approach blend).
        if let f = flow {
            if f.phase != rs.barrelFlow { rs.barrelFlow = f.phase; rs.barrelFlowT = 0 } else { rs.barrelFlowT += dt }
            switch f.phase {
            case .approach, .entry, .deep: rs.barrelApproach = 1
            case .forming: rs.barrelApproach = f.throwEtaTicks.map { sstep(1 - Double($0) / 60 / 3.0) } ?? 1
            default: rs.barrelApproach = 0
            }
            rs.barrelThrowS = f.throwEtaTicks.map { Double($0) / 60 } ?? (f.coverPeakMm > 0 || f.phase != .forming ? 0 : 9)
        } else { rs.barrelFlow = .normal; rs.barrelApproach = 0 }
        rs.rulesTube = inBarrel
        // The rules' read of the tube for the barrel camera (FreeSim.tubeView): how deep, how near the mouth, whether the
        // lip is closing on the rider and how close the roof's grace is to running out. Eased so the shot never jumps.
        if let t = tube, t.covered, dt > 0 {
            let k = min(1, dt / 0.25)
            rs.tubeDepth += (Double(t.depthQ10) / 1024 - rs.tubeDepth) * k
            rs.tubeExit += (Double(t.exitQ10) / 1024 - rs.tubeExit) * k
            rs.tubeClosing += (max(-1, min(1, Double(t.closingMmps) / 3000)) - rs.tubeClosing) * k
            rs.tubeDanger += (Double(t.dangerQ10) / 1024 - rs.tubeDanger) * k
        } else if dt > 0 {
            let k = min(1, dt / 0.4)
            rs.tubeDepth -= rs.tubeDepth * k; rs.tubeExit -= rs.tubeExit * k; rs.tubeClosing -= rs.tubeClosing * k; rs.tubeDanger -= rs.tubeDanger * k
        }
        if inBarrel && !wasInBarrel { rs.entryPunch = 1 }
        rs.tubeT = inBarrel ? rs.tubeT + dt : 0
        if !inBarrel && wasInBarrel && !fell { rs.spit = 1; rs.exitFlash = 1 }   // made it out: the spit and the burst
        wasInBarrel = inBarrel
        rs.wipe = fell ? max(0.001, fallT) : 0
        rs.momentum = Double(st.mom) / 65536
        if dt > 0 { maneuver.update(st, dt: dt) }
        rs.maneuverW = maneuver.weight
        sc.rs = rs
        if !air { sc.placeOnFace() }

        // What the body does: compression from where on the face and how hard the turn is, weight and gaze.
        var c = BodyCommand()
        let load = min(1, abs(omegaS) * rs.v / 900)
        if rs.air { c.comp = 0.3; c.airTuck = 0.6; c.armsUp = 0.05 }
        else if inBarrel || sc.ts.covered {
            c.tube = true; c.lookExit = true
            c.comp = sc.ts.now.cls == .open ? (sc.style.tube == .tall ? 0.35 : 0.55) : sc.ts.now.compNeed
        } else if sc.boardMechanics {
            // In g, with a dead band: at free movement's speeds (8-11 m/s) the old |omega| x v / 900 read every small
            // correction as a full-load turn and kept the rider in a deep crouch while trimming. Real trim is tall and
            // relaxed; the legs fold as the turn's pull grows past about 0.3 g, and a hard bottom turn still sinks deep.
            let g = abs(omegaS) * Double.pi / 180 * rs.v / RideScene.G_WU
            let k = sstep(min(1, max(0, (g - 0.3) / 1.1)))
            c.comp = 0.3 + 0.36 * k + (low ? 0.04 : 0)
            c.w = low && omegaS > 0 ? 0 : omegaS < -30 ? 0.3 : 0.1
            c.look = max(-30, min(45, omegaS * 0.25))
            c.snapArms = !low && omegaS < -200
        } else {
            c.comp = 0.32 + 0.5 * load + (low ? 0.08 : 0)
            c.w = low && omegaS > 0 ? 0 : omegaS < -30 ? 0.35 : 0.1
            c.look = max(-30, min(45, omegaS * 0.25))
            c.snapArms = !low && omegaS < -200
        }
        // The pump cycle: the rules' phase runs at the player's cadence; here it only eases between ticks, never jumps.
        if dt > 0 {
            let target = Double(st.pPhase) / 65536
            var d = target - pumpPh
            d -= d.rounded()                                         // the short way round the cycle
            pumpPh += d * min(1, dt * 24); pumpPh -= pumpPh.rounded(.down)
            pumpW += (Double(st.pW) / 1024 - pumpW) * min(1, dt * 20)
        }
        if pumpW > 0.001 && !rs.air && !(inBarrel || sc.ts.covered) {
            c.pump = pumpW; c.pumpPhase = pumpPh
            c.look *= 1 - 0.8 * pumpW                                  // eyes on the section ahead, not on each swing
            c.w += 0.15 * pumpW                                         // weight forward while pumping
            c.snapArms = c.snapArms && pumpW < 0.5
        }
        if !rs.air && !(inBarrel || sc.ts.covered) { maneuverBody(st, &c) }
        if let lo = sc.surfStyle, !lo.moves.isEmpty {
            c.style = styleMoment(st, sc, lo, inBarrel: inBarrel || sc.ts.covered, low: rs.lowTurn, fell: fell, fallT: fallT, dt: dt)
        }
        body = c
    }

    /// Which Surf Style slot the ride is in and where, from the rules' own state: their maneuver and its phase (trT of
    /// trDur), the air's own flight time (airT of airTicks), the pump cycle's phase, a low hard turn for the bottom turn,
    /// the tube, a fall. Nothing here feeds back into the rules.
    mutating func styleMoment(_ st: FreeState, _ sc: RideScene, _ lo: SurfStyleLoadout, inBarrel: Bool, low: Bool, fell: Bool,
                              fallT: Double, dt: Double) -> StyleMoment? {
        let fs = sc.isFS
        if fell { return StyleMoment(slot: .wipeout, u: min(1, fallT / 0.6)) }
        if st.mode == .air || st.z > 0 {
            return StyleMoment(slot: .air, u: min(1, Double(st.airT) / Double(max(1, st.airTicks))))
        }
        if inBarrel {
            tubeT += dt
            let s: StyleSlot = fs ? .barrelFS : .barrelBS, sec = lo.moves[s]?.seconds ?? 2
            return StyleMoment(slot: s, u: (tubeT / sec).truncatingRemainder(dividingBy: 1))
        }
        tubeT = 0
        if st.mode == .move && st.trDur > 0 && st.trName != "floater" {
            let u = min(1, Double(st.trT) / Double(st.trDur))
            switch st.trKind {
            case 2: return StyleMoment(slot: fs ? .topTurnFS : .topTurnBS, u: u)
            case 3, 4: return StyleMoment(slot: .carve, u: u)
            default: break
            }
        }
        // The bottom turn: from when the board turns hard low on the face, over the move's authored time; it eases out
        // if the turn ends early.
        let btSec = lo.moves[.bottomTurn]?.seconds ?? 0.8
        if low && btT < 0 { btT = 0 }
        if btT >= 0 {
            btT += dt
            if !low { btOut += dt }
            let u = btT / btSec
            if u < 1 && btOut < 0.25 { return StyleMoment(slot: .bottomTurn, u: u) }
            if !low { btT = -1; btOut = 0 }
        }
        if pumpW > 0.3 { return StyleMoment(slot: .pump, u: pumpPh, weight: min(1, (pumpW - 0.3) / 0.4)) }
        cruiseT += dt
        let sec = lo.moves[.cruise]?.seconds ?? 2.4
        return StyleMoment(slot: .cruise, u: (cruiseT / sec).truncatingRemainder(dividingBy: 1))
    }

    /// A committed turn reads as compress -> engage the rail -> whip -> regather -> extend and drive away, timed off the
    /// rules' own swing and regather (st.trT / trSwing / trDur), so the body agrees with the board and the regather is
    /// after the whip, never in the middle of it. Bigger tiers load deeper. An air waiting for the lip loads the legs.
    func maneuverBody(_ st: FreeState, _ c: inout BodyCommand) {
        if st.airWait > 0 { c.comp = max(c.comp ?? 0.35, 0.62); c.w = 0.0; return }
        // The brake: sit low, weight on the tail, trailing hand in the face.
        if st.brakeW > 0 && st.mode == .ride {
            let b = Double(st.brakeW) / 1024
            c.comp = max(c.comp ?? 0.35, 0.35 + 0.35 * b); c.w = min(c.w, -0.25 * b)
            if b > 0.35 { c.drag = true }
        }
        // Setting up an assisted top turn: still climbing, sinking into the legs and eyes on the lip.
        if st.setupT > 0 && st.mode == .ride {
            let k = min(1, Double(st.setupT) / 14)
            c.comp = max(c.comp ?? 0.35, 0.42 + 0.3 * k); c.w = -0.08 * k; c.look = max(c.look, 20 * k); c.snapArms = false
            return
        }
        guard st.mode == .move, st.trSwing > 0, st.trName != "floater" else { return }
        let k = Double(max(0, min(3, st.trTier)) + 1) / 4
        let base = c.comp ?? 0.35
        if st.trT <= st.trSwing {
            let u = Double(st.trT) / Double(st.trSwing)
            // load into the rail fast, hold it through the whip, start to come up as the board finishes redirecting
            let hold = sstep(min(1, u / 0.25)) * (1 - 0.35 * sstep(max(0, (u - 0.8) / 0.2)))
            c.comp = min(0.95, base + 0.2 * k * hold)
            c.w = u < 0.7 ? -0.12 * k : 0.1                         // back foot drives the whip, then over the front
        } else {
            let span = max(1, st.trDur - st.trSwing), r = Double(st.trT - st.trSwing) / Double(span)
            // regather: still low for a beat, then extend through the legs and press forward down the new line
            let low = 0.13 * k * (1 - sstep(min(1, r / 0.55)))
            let extend = 0.07 * k * sin(Double.pi * min(1, max(0, (r - 0.35) / 0.65)))
            c.comp = max(0.18, base + low - extend)
            c.w = 0.12 + 0.25 * k * sstep(min(1, r / 0.5))
            c.snapArms = false
        }
    }
}
