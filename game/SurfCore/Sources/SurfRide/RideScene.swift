// The riding view of the approved look: the board's frame on the wave face, the rider's pose built from the board's
// motion and the riding style, spray, wake and contact shading, the barrel space check and the chase / barrel camera,
// all drawn into World's pixel buffer. A port of tools/art/pixel-look/v5/surfer.js and tube.js. The prototype's own
// physics and scripted autopilot are not ported: in the game the rules (SurfCore FreeSim) move the board, and the
// app's adapter writes the board's place, heading and speed into `rs` each frame (see RideAdapter).
import Foundation
import SurfCore

public enum Stance: String { case regular, goofy }
public enum WaveDirection: String { case right = "R", left = "L" }

/// What the body is doing this frame, beyond what the board's motion says (the prototype's controller command).
public struct BodyCommand: Equatable {
    /// Weight toward the front foot (+) or back foot (-).
    public var w = 0.1
    /// Target compression 0..1 before the style's resting crouch; nil = 0.35.
    public var comp: Double? = nil
    /// Extra gaze angle (degrees) ahead of the board's heading.
    public var look = 0.0
    public var lookExit = false
    public var snapArms = false
    public var tube = false
    public var drag = false
    public var airTuck = 0.0, armsUp = 0.0
    /// The pump cycle (rules: FreeState pW, pPhase): weight 0..1 and phase 0..1, 0 = top of the pump, 0.5 = bottom.
    public var pump = 0.0, pumpPhase = 0.0
    /// The performance maneuver the rules are running (ManeuverAnim.swift), nil outside one.
    public var maneuver: ManeuverCue? = nil
    public init() {}
}

public struct RiderState {
    public var X = 6.0, s = 0.38, phi = 4.0, psi = 4.0, v = 6.0, omega = 0.0, psiRate = 0.0
    public var roll = 0.0, pitch = 0.0, comp = 0.35, rail = 0.0
    public var air = false, airT = 0.0
    public var p = V3(0, 0, 0), vel = V3(0, 0, 0)
    public var airU: V3? = nil, airN: V3? = nil
    public var land = 0.0, landQ: Double? = nil, impact = 0.0, wipe = 0.0
    public var H = V3(1, 0, 0), Y = V3(0, 0, -1), Z = V3(0, 1, 0), U = V3(0, 1, 0), N = V3(0, 0, 1)
    /// Camera cues from the move: a drop or bottom turn lowers the camera; barrel intent lets the barrel camera start
    /// on the forecast before the surfer is covered.
    public var lowTurn = false, barrelIntent = false, rulesTube = false, pullingIn = false
    /// From FreeSim.tubeView (eased, 0 outside): depth share, nearness to the mouth, lip closing (-1...1), roof danger.
    public var tubeDepth = 0.0, tubeExit = 0.0, tubeClosing = 0.0, tubeDanger = 0.0
    /// Barrel camera blend 0..1 (written by the camera), head-top height (written by the pose).
    public internal(set) var tube = 0.0, headH = 1.5
    public var exitFlash = 0.0, spit = 0.0
    /// 1 at the pull-in, decaying: the barrel shot squeezes in a touch (entry compression).
    public var entryPunch = 0.0
    /// Seconds the rules have had the surfer covered this barrel (0 outside): the hybrid shot's clock.
    public var tubeT = 0.0
    public internal(set) var camInHollow = false
    /// The momentum reserve 0..1 (rules: st.mom). The camera eases back as it builds, never per pump.
    public var momentum = 0.0
    /// The assisted top turn's camera blend 0..1 (ManeuverCam.weight, already scaled by the turn's power).
    public var maneuverW = 0.0
    /// Barrel anticipation (Jack 2026-12-12): the phase of the barrel the rider is in (SurfCore BarrelFlow), seconds in
    /// it, and how close the barrel is to taking the rider, 0..1 (1 = approach under way). The camera starts its move
    /// toward the barrel shot on it, before the rider is covered.
    public var barrelFlow = BarrelFlowPhase.normal, barrelFlowT = 0.0, barrelApproach = 0.0
    /// Seconds until the forecast lip throws (0 once it has); the approach camera closes in as it nears.
    public var barrelThrowS = 9.0
    /// The front of the drawn thrown lip (world X), while a barrel throws: the chase camera stays ahead of it until it
    /// goes into the tube, so the lip never folds over the camera from behind.
    public var coverFrontX: Double? = nil
    var reset = true
    public init() {}
}

/// What the camera did this frame, for the debug overlay and the clearance tests (world units).
public struct CameraDebug {
    /// Where the shot wanted the camera (before smoothing and the clearance pass) and where it is.
    public var target = V3(0, 0, 0), actual = V3(0, 0, 0)
    /// Clearance of the camera from the water (worst of the camera point and its near-plane samples; < 0 = inside).
    public var clearance = 99.0
    /// The clearance pass moved the camera this frame (the shot or the smoothed path would have touched water).
    public var corrected = false
    /// The camera was still inside water after the clearance pass (must never happen).
    public var violation = false
    /// The approach blend the camera used (0..1).
    public var approach = 0.0
}

/// The space under the lip at the surfer, judged against the surfer's own body heights (tube.js).
public struct TubeState {
    public enum Cls: Int, Comparable {
        case none = 0, coverUp, tight, barrel, open, noRoom = -1
        public static func < (a: Cls, b: Cls) -> Bool { a.rawValue < b.rawValue }
        public var name: String {
            switch self { case .none: return "open face"; case .coverUp: return "cover-up"; case .tight: return "tight barrel"
            case .barrel: return "barrel"; case .open: return "open barrel"; case .noRoom: return "no room" }
        }
    }
    public struct Space { public var covered = false, clearance = 99.0, depth = -9.0, q = 0.0, tz = 0.0, cls = Cls.none, compNeed = 0.4 }
    public var now = Space(), fore: Space? = nil, far: Space? = nil
    public var exitOpen = true
    public var tubeT = 0.0, outT = 0.0
    /// The body is taller than the space under the lip, past the very tip: the lip lands on the surfer.
    public var lipContact = false
    public var covered: Bool { now.covered }
    public var cls: Cls { now.cls }
    public init() {}
}

struct Particle { var x, y, z, vx, vy, vz, life, a: Double; var big: Bool }

public final class RideScene {
    public let world = World()
    public var stance = Stance.regular
    public var waveDir = WaveDirection.right
    public var style = RidingStyle.named("fundamentals")
    /// What the surfer wears (equipped wearables and the free appearance). The tint cache is per look.
    public var look = RigLook.rider { didSet { if look != oldValue { tintCache = [:] } } }
    public var rs = RiderState()
    public var ts = TubeState()
    /// How much faster than normal the break is peeling (a closeout section), for the barrel forecast.
    public var peelMul = 1.0
    /// Frontside / backside barrel stances (BarrelStance.swift); without data the v5 tube pose is used.
    var barrel = BarrelStance()
    public var barrelPhase: BarrelPhase { barrel.phase }
    /// The pose drawn last frame (rig stance space), for tests and the debug overlay.
    public internal(set) var lastPose = RigPose()
    /// The board's frame drawn last frame (H nose, Y across, Z deck normal), for tests and the overlay.
    public internal(set) var lastBoard = BoardBasis(H: V3(1, 0, 0), Y: V3(0, 1, 0), Z: V3(0, 0, 1))
    public var barrelRatio: Double { barrel.ratio }
    public var barrelTight: Double { barrel.wTight }
    public var barrelWeight: Double { barrel.cur.weight }
    public func loadBarrelPoses(_ data: Data) throws { barrel.poses = try BarrelPoses.load(data) }
    /// Performance maneuver clips (art/production/anim/maneuvers.json); without them turns use the procedural body only.
    var maneuvers = ManeuverPlayer()
    public func loadManeuvers(_ data: Data) throws { maneuvers.lib = try ManeuverLibrary.load(data) }
    /// The last drawn rider and board at a larger scale, seen from the same camera (animation close-ups and sheets).
    /// `lastBoard` is the board mechanics frame (or the physics frame) after the maneuver clip's offset.
    public func riderCloseup(S: Double) -> Rig.Canvas? {
        let B = lastBoard
        let cam = world.cam
        let view = { (q: V3) -> V3 in let w = B.H * q.y + B.Y * q.x + B.Z * q.z; return V3(dot(w, cam.r), -dot(w, cam.u), dot(w, cam.f)) }
        let c = cam.f * -1, toCam = V3(dot(c, B.Y), dot(c, B.H), dot(c, B.Z))
        return Rig.sprite(lastPose, look: look, S: S, opt: Rig.Options(goofy: rigGoofy, view: view, toCam: toCam))
    }
    public var maneuversLoaded: Bool { maneuvers.lib != nil }
    /// The clip playing and its applied weight (films, tests, debug overlay).
    public var maneuverClip: (id: String, weight: Double)? { maneuvers.clip.map { ($0.id, maneuvers.w) } }
    public static let RIG_K = 2.8              // world units per rig unit: the surfer is ~1.55 m tall in a surf stance
    var wparts: [Particle] = [], trail: [(x: Double, y: Double, z: Double, t: Double, v: Double)] = []
    var emitAcc = 0.0
    /// Extra spray from the rail as each pump drives the board down and through the rail change (0..1).
    var pumpSpray = 0.0
    var rng: UInt64 = 12345
    // the pose's smoothed targets
    var BP: (P: V3, sp: V3, hf: V3, hb: V3, lk: V3, kb: V3, kf: V3)? = nil
    // camera state
    struct CamS {
        var p = V3(0, 5, 3), t = V3(8, 1, 0), F = 150.0, tb = 0.0, tbv = 0.0
        var cand: V3? = nil, candBack: Double? = nil, candDy = 0.0, candDz = 0.0, searchT = 0.0
        var want = false, exitClamp = 0.0, exitX: Double? = nil
        var initialised = false
        /// Hybrid shot: how far round the orbit it has come this barrel (never goes back, so no swing through the rider).
        var hybW = 0.0, hybRamp = false, dt = 1.0 / 60
        /// Hybrid shot: B's last open-air offset from the chest, kept when the chamber ahead closes so the orbit eases on.
        var hybOff: V3? = nil, hybTgt: V3? = nil, hybF = 96.0, hybMin = 3.0
        /// Set by a shot that changes angle outright this frame (the hybrid's A -> B at the pull-in): no smoothing lag.
        var cutNow = false
        var leadHold = 0.0
        /// The rider's move along X this frame, and where they were (a held barrel shot travels with them).
        var riderDX = 0.0, riderX: Double? = nil
        /// This frame's prototype camera point before the blend through the mouth door (nil outside the prototypes).
        var protoPos: V3? = nil, protoTgt: V3? = nil
        /// Board speed averaged over about a second, and the smoothed pull-back it and momentum ask for (world units / sz).
        var vSlow = 6.0, pull = 0.0, pocket = 0.0
        /// A camera punch from a feel beat (Feel.swift): a short push in and a little shake that ease out.
        var punchZ = 0.0, punchShake = 0.0, punchT = 0.0, punchDur = 0.0
        /// Shots inside the tube: how far the camera has gone in from the mouth (0 while the chamber has no room for it).
        var inW = 0.0
        /// The barrel approach blend, smoothed (0..1).
        var ap = 0.0
    }
    var camS = CamS()
    public internal(set) var camDebug = CameraDebug()
    /// Frames the clearance pass corrected and frames still inside water, since the ride began.
    public internal(set) var camCorrected = 0, camViolations = 0
    /// The top-turn camera move (data/maneuver_camera.json); its weight comes in through rs.maneuverW.
    public var maneuverTuning = ManeuverCamTuning()
    /// Free movement: the barrel camera answers the rules' hollow sections only (not a drawn lip over a crumbling one).
    public var barrelCamOnRulesOnly = false
    /// The chase camera's distance, height and side offset (1 = build 7). Free movement brings it in on the 8-12 ft waves
    /// so the surfer stays readable on a phone (QA 2026-12-11: 10 px tall at 1).
    public var chaseScale = 1.0
    /// The A/B switch for the pocket-in-frame pull-back (maneuverTuning.pocket*).
    public var pocketFraming = true
    var tintCache: [Int: RGB] = [:]
    /// Board-to-wave mechanics (BoardMechanics.swift): the board laid on the face it rides, a continuous rail
    /// engagement, the body leaning along the force it stands against, spray from the engaged rail. false = build 8's
    /// board (face normal + turn-rate roll) for A/B.
    public var boardMechanics = true
    /// The board class's rail feel (set by the app from the equipped board's class).
    public var boardFeel = BoardFeel.shortboard
    /// Development overlay of slope, board axes, rail engagement, feet, centre of mass and spray origins.
    public var mechDebug = false
    public internal(set) var mech = BoardMechState()

    public init() {}

    var isFS: Bool { (stance == .regular) == (waveDir == .right) }
    /// The rig draws its body facing its +Y side; with the wall mapped to +Y that is frontside.
    var rigGoofy: Bool { !isFS }
    func random() -> Double { rng = (rng &* 16807) % 2147483647; return Double(rng) / 2147483647 }
    var style0: RidingStyle { style }

    /// Moves everything that lives in world X (camera, wake, spray) by dx, so a new ride that starts at another X
    /// continues the shot without a sweep.
    public func shiftX(_ dx: Double) {
        camS.p.x += dx; camS.t.x += dx
        if let c = camS.cand { camS.cand = V3(c.x + dx, c.y, c.z) }
        camS.exitX = camS.exitX.map { $0 + dx }
        for i in wparts.indices { wparts[i].x += dx }
        trail = trail.map { (x: $0.x + dx, y: $0.y, z: $0.z, t: $0.t, v: $0.v) }
    }

    /// A new ride that continues from the takeoff: the body and barrel state start over, the camera carries on.
    /// The ride continues the takeoff's shot: same camera, and the body carries on from the takeoff's last pose (its
    /// smoothed limbs and crouch) so the hand-off has no pose snap.
    public func continueRider() {
        let cam = camS, comp = rs.comp
        rs = RiderState(); ts = TubeState(); barrel.reset(); mech = BoardMechState(); maneuvers.resetPlayback()
        camS = cam; rs.comp = comp; rs.reset = BP == nil
    }

    public func resetRider() {
        rs = RiderState(); ts = TubeState(); BP = nil; barrel.reset(); mech = BoardMechState(); maneuvers.resetPlayback(); camS = CamS(); lastCamP = nil; camDebug = CameraDebug(); camCorrected = 0; camViolations = 0; wparts = []; trail = []; peelMul = 1; tintCache = [:]
    }

    // MARK: frames

    public func faceFrame(_ X: Double, _ s: Double) -> (p: V3, U: V3, N: V3, L: Double) {
        let S2 = world.section(X), dz = S2.fw - S2.FT.x, dy = -2 * S2.FT.y * (1 - s), L = hypot(dz, dy)
        return (V3(X, S2.FT.y * (1 - s) * (1 - s), S2.FT.x + dz * s), V3(0, -dy / L, -dz / L), V3(0, dz / L, -dy / L), L)
    }

    /// Writes the board's place on the face into rs (p, U, N, vel) from X, s, psi and v. The adapter calls this after
    /// setting those.
    public func placeOnFace() {
        let F = faceFrame(rs.X, clamp(rs.s, 0, 1))
        rs.p = F.p; rs.U = F.U; rs.N = F.N
        let d = Rig.D
        rs.vel = (V3(1, 0, 0) * cos(rs.psi * d) + F.U * sin(rs.psi * d)) * rs.v
    }

    public struct BoardBasis { public let H: V3, Y: V3, Z: V3 }

    func boardFrame() -> BoardBasis {
        var U = rs.U, N = rs.N
        if rs.air, let au = rs.airU, let an = rs.airN { U = au; N = an }
        let d = Rig.D, ph = rs.phi * d, pt = rs.pitch * d, ro = rs.roll * d
        let H0v = V3(1, 0, 0) * cos(ph) + U * sin(ph)
        let Hp = norm(H0v * cos(pt) + N * sin(pt)), Np = norm(N * cos(pt) - H0v * sin(pt))
        let Yr = cross(Np, Hp)
        let Z = norm(Np * cos(ro) + Yr * sin(ro)), Y = norm(Yr * cos(ro) - Np * sin(ro))
        rs.H = Hp; rs.Y = Y; rs.Z = Z
        return BoardBasis(H: Hp, Y: Y, Z: Z)
    }

    /// The maneuver clip's extra board attitude on top of the physics: roll about the length (rail set), pitch about the
    /// width (nose up / tail down), yaw about the deck normal (tail release). The rider stays on the deck (feet are
    /// placed in the board's frame), so the body follows the board.
    func maneuverBoard(_ B: BoardBasis) -> BoardBasis {
        let o = maneuvers.board
        if o.roll == 0 && o.pitch == 0 && o.yaw == 0 { return B }
        func rot(_ v: V3, _ axis: V3, _ a: Double) -> V3 { v * cos(a) + cross(axis, v) * sin(a) + axis * (dot(axis, v) * (1 - cos(a))) }
        let ts: Double = rigGoofy ? -1 : 1, d = Rig.D
        var H = B.H, Y = B.Y, Z = B.Z
        // yaw (about Z): + swings the nose toward the toes
        let ay = o.yaw * d * ts; H = rot(H, Z, ay); Y = rot(Y, Z, ay)
        // pitch (about Y): + lifts the nose
        let ap = -o.pitch * d * ts; H = rot(H, Y, ap); Z = rot(Z, Y, ap)
        // roll (about H): + drops the toe rail
        let ar = o.roll * d * ts; Y = rot(Y, H, ar); Z = rot(Z, H, ar)
        let nb = BoardBasis(H: norm(H), Y: norm(Y), Z: norm(Z))
        rs.H = nb.H; rs.Y = nb.Y; rs.Z = nb.Z
        return nb
    }

    func toRig(_ B: BoardBasis, _ w: V3) -> V3 { let ts: Double = rigGoofy ? -1 : 1; return V3(dot(w, B.H), dot(w, B.Y) * ts, dot(w, B.Z)) }

    // MARK: pose

    /// The rider's pose, built from the board's motion every frame and shaped by the riding style (surfer.js buildPose).
    func buildPose(_ B: BoardBasis, _ c: BodyCommand, _ dt: Double) -> RigPose {
        let st = style0, fs = isFS, D = Rig.D
        let rate = rs.psiRate, inside = rate >= 0 ? rs.Y : rs.Y * -1
        // While pumping the board swings quickly; the body still leans into each swing, a little less than in a carve.
        let turnAcc = abs(rate) * D * rs.v * (1 - 0.45 * min(1, c.pump))
        let UPW = V3(0, 1, 0)
        let mechOn = boardMechanics && mech.live && !rs.air
        // With the mechanics on, the body stands along the force line (gravity + the slope hold + the turn's pull),
        // which is not the board's normal: the difference is the lean into the wave.
        let upEff = rs.air ? UPW : mechOn ? mech.axis : norm(UPW * 9.8 + inside * min(8.5, turnAcc))
        let up = toRig(B, upEff), rail = abs(rs.rail)
        let load = mechOn ? min(1, mech.loadG * 0.9 + mech.engage * 0.25) : min(1, turnAcc / 9)
        // A loaded rail sinks the rider into the legs (ankles and knees fold, hips drop toward the deck).
        let railComp = mechOn ? 0.16 * mech.engage * boardFeel.load : 0
        let comp = clamp(rs.comp + rs.land * 0.45 + load * 0.22 * st.turnComp + railComp, 0, 1)
        let Wd = st.width, fa = V3(0.23 * Wd, 0, 0.035), ba = V3(-0.27 * Wd, 0, 0.035), mid = V3((fa.x + ba.x) / 2, 0, 0.035)
        let wgt = clamp(c.w + st.hipFore * 0.5, -1, 1)
        let hipD = 0.44 - 0.27 * comp
        let dirHip = norm(up * 0.62 + V3(0, 0, 0.38))
        var P = mid + dirHip * hipD + V3(wgt * 0.075 * Wd, 0.03, 0)
        if mechOn {
            // Hips over the engaged rail: the centre of mass goes inside the board's edge as the rail loads, and drops.
            let lean = toRig(B, mech.axis)
            P = P + V3(0, lean.y * 0.06 * mech.engage, -0.03 * mech.engage)
        }
        let bend = c.tube ? max(0, comp - 0.6) * 1.6 + max(0, comp - 0.85) * 6 : st.torso * 0.35 + max(0, comp - 0.6) * 0.7
        var sp = norm(norm(up * 0.7 + V3(0, 0, 0.3)) + V3(0.12 * bend + wgt * 0.06, 0.5 * bend + 0.05, 0))
        if mechOn {
            // Legs take the lean, the torso counterbalances: the chest stays nearer upright than the hips-to-feet line
            // (and comes over the front knee as the legs fold), so the body is a chain, not one rigid stick.
            let vert = toRig(B, V3(0, 1, 0))
            sp = norm(mix3(sp, norm(vert + V3(0.18 * comp, 0, 0)), 0.18 + 0.22 * mech.engage))
        }
        let tuck = clamp((0.25 + rail * 0.9 + max(0, comp - 0.4)) * st.tuck, 0, 1.2)
        var kb = mix3(V3(-0.35, 1, 0.25), V3(0.6, 0.85, -0.12), min(1, tuck))
        let kf = V3(0.35, 1, 0.25)
        let lead = clamp(-rate * 0.12 * (0.7 + st.armAct * 0.3), -65, 65)
        let sw = (fs ? -20.0 : -34.0) + lead, hy = (fs ? -8.0 : -14.0) + lead * 0.35
        let fut = (rs.phi + rs.omega * st.lead + c.look) * D
        let Uf = rs.air ? (rs.airU ?? rs.U) : rs.U
        var lookW = norm(V3(1, 0, 0) * cos(fut) + Uf * sin(fut) + V3(0, -0.12, 0))
        if c.lookExit { lookW = norm(V3(1, -0.05, 0.03)) }
        var lk = toRig(B, lookW)
        if !fs { lk = norm(lk + V3(0.25, 0, 0)) }
        let ins = toRig(B, inside), act = st.armAct, low = st.armLow, wide = st.armWide
        let reach = norm(V3(lk.x, lk.y * 0.8, max(-0.25, lk.z)))
        var hf = P + reach * (0.34 + 0.06 * act) + V3(0.02, 0.06 * wide, 0.1 - comp * 0.07 - low)
        var hb = P + V3(-0.28 - 0.06 * (wide - 1), 0.14 * wide, 0.03 - comp * 0.09 - low)
        if rail > 0.15 && !rs.air {
            hb = hb + ins * (0.28 * rail * act) + V3(0.04, 0, -0.14 * rail)
            hf = hf + V3(0, 0, 0.08 * rail * act)
        }
        if c.snapArms { hb = hb + reach * (-0.18 * act); hf = hf + V3(0, 0, 0.1 * act) }
        if rs.air {
            let a = st.airArms
            hf = hf + V3(0.05, 0.12 * a, 0.12 * a + c.armsUp); hb = hb + V3(-0.05, 0.12 * a, 0.1 * a + c.armsUp)
            P = P + V3(0, 0, -0.06 * st.airTuck * c.airTuck)
        }
        if c.tube && barrel.poses == nil {
            if !fs {            // pig dog: rear knee to the deck, trailing hand on the outside rail
                kb = mix3(kb, V3(0.35, 0.55, -0.9), 0.85); hb = V3(0.02, 0.17, 0.06); P = P + V3(0, 0, -0.04 * comp)
            } else if st.tube == .drag || c.drag {
                hb = P + V3(-0.12, 0.34, -0.26)
            } else if st.tube == .tall { hb = P + V3(-0.24, 0.16, 0.0) }
            hf = P + V3(0.36, 0.1, 0.06)
        } else if c.drag { hb = P + V3(-0.16, -0.2 * (fs ? -1 : 1) + 0.1, -0.24) }
        var sw2 = sw, hy2 = hy
        let bw = barrel.cur.weight
        if bw > 0 {
            let e = barrel.cur.e
            func v(_ a: [Double]) -> V3 { V3(a[0], a[1], a.count > 2 ? a[2] : 0) }
            P = P + V3(e.hipShift[0], e.hipShift[1], e.hipDrop) * bw
            sp = norm(mix3(sp, norm(v(e.spine)), e.spineWeight * bw))
            if let t = e.kb { kb = mix3(kb, v(t), e.kbWeight * bw) }
            if let t = e.hb { hb = mix3(hb, e.hbFrame == "deck" ? v(t) : P + v(t), e.hbWeight * bw) }
            if let t = e.hf { hf = mix3(hf, P + v(t), e.hfWeight * bw) }
            if let t = e.look { lk = norm(mix3(lk, norm(v(t)), bw)) }
            if let a = e.swDeg { sw2 = sw + (a - sw) * bw }
            if let a = e.hyDeg { hy2 = hy + (a - hy) * bw }
        }
        let k = min(1, dt * 16 / st.flow)
        if BP == nil || rs.reset { BP = (P, sp, hf, hb, lk, kb, kf); rs.reset = false }
        else {
            var b = BP!
            b.P = mix3(b.P, P, k); b.sp = mix3(b.sp, sp, k); b.hf = mix3(b.hf, hf, k); b.hb = mix3(b.hb, hb, k)
            b.lk = mix3(b.lk, lk, min(1, k * 1.6)); b.kb = mix3(b.kb, kb, k); b.kf = mix3(b.kf, kf, k)
            BP = b
        }
        let bp = BP!
        rs.headH = (bp.P.z + norm(bp.sp).z * 0.3 + 0.1 + 0.075) * RideScene.RIG_K
        var pose = RigPose()
        pose.P = bp.P; pose.hy = hy2; pose.sp = norm(bp.sp); pose.sw = sw2; pose.st = clamp(rs.roll / 300, -0.12, 0.12)
        pose.hf = bp.hf; pose.hb = bp.hb; pose.lk = norm(bp.lk); pose.fa = fa; pose.ba = ba; pose.kf = bp.kf; pose.kb = bp.kb
        if c.pump > 0.001 && !rs.air && !c.tube { pumpPose(&pose, c, fs: fs) }
        maneuvers.apply(&pose)
        return pose
    }

    /// The pump cycle laid over the riding pose, after smoothing so it stays crisp and locked to the board's swing.
    /// Shortboard pumping (coaching sources in briefs/pumping-biomechanics.md): the speed comes from the legs. Climbing,
    /// the surfer compresses (knees and hips fold, rear knee drives in toward the front foot) to unweight the board and
    /// let it come up; at the top they are most compressed and the board turns down; dropping, they extend through
    /// the legs and press the front foot, loading the rail and driving the board down and forward; through the bottom
    /// they start folding again into the next rail. Weight sits forward all the while (the back foot creeps up). The
    /// upper body stays quiet: a little counter-rotation, the front hand low and leading down the line, the back arm
    /// relaxed and countering, the head level and looking ahead to the section. Backside hinges more at the hips and
    /// drops lower; frontside keeps the chest open to the wall. The riding style sets how big and how laid back.
    func pumpPose(_ pose: inout RigPose, _ c: BodyCommand, fs: Bool) {
        let st = style0, w = min(1, c.pump), amp = st.pumpBody * w
        let lag = 0.05 * (st.pumpT - 1)                            // laid-back styles move a touch behind the board
        let ph = c.pumpPhase - lag, tau = 2 * Double.pi
        let fold = 0.5 + 0.5 * cos(tau * (ph + 0.03))                // 1 just before the top, 0 just before the bottom
        let drive = max(0, sin(tau * ph))                            // the down-pump: extension and front-foot pressure
        let bs = fs ? 0.0 : 1.0
        let dComp = (fold - 0.45) * (0.34 + 0.06 * bs) * amp         // compression change, about -0.18..+0.22
        // hips down and back as the legs fold, up and over the front foot as they extend
        pose.P = pose.P + V3(0.04 * drive * amp - 0.02 * fold * amp - 0.008 * bs * w, 0, -0.42 * dComp)   // hip travel about ±8 cm
        pose.ba = (pose.ba ?? V3(-0.27, 0, 0.035)) + V3(0.025 * w, 0, 0)
        // rear knee in toward the front foot while loading; front knee forward with the extension
        if let kb = pose.kb { pose.kb = norm(mix3(kb, V3(0.55, 0.85, -0.2), min(1, (0.2 + 0.55 * fold) * amp))) }
        if let kf = pose.kf { pose.kf = norm(kf + V3(0.25 * drive * amp, 0, -0.12 * fold * amp)) }
        // spine: a fold forward with the legs (more backside), tall through the drive
        pose.sp = norm(pose.sp + V3((0.06 + 0.04 * bs) * fold * amp - 0.03 * drive * amp, 0, 0))
        // subtle rotation: shoulders lead the board's swing, hips follow
        let swing = sin(tau * (ph + 0.1))
        pose.sw += (4 + 1.5 * bs) * swing * amp * (fs ? 1 : -1) - (fs ? 2 : 0) * w
        pose.hy += 2 * sin(tau * ph) * amp * (fs ? 1 : -1)
        // arms: front hand low and leading on the fold, back arm countering; both kept compact
        let a = st.armAct
        pose.hf = pose.hf + V3((0.05 + 0.04 * fold) * a * w, -0.04 * w, (-0.07 * fold + 0.03 * drive) * a * w)
        pose.hb = pose.hb + V3(-0.04 * drive * a * w, -0.05 * w, (0.04 * (1 - fold) - 0.03) * a * w)
        // the head stays level and looks ahead to the section, not at each swing of the board
        pose.lk = norm(mix3(pose.lk, norm(V3(1, pose.lk.y * 0.4, -0.12)), 0.5 * w))
    }

    /// Compression follows the command at the style's pace; extension speed is the style's explosiveness.
    public func settleCompression(_ c: BodyCommand, dt: Double) {
        var target = clamp((c.comp ?? 0.35) + style0.comp, 0, 1)
        if barrel.cur.weight > 0 {
            let tall = style0.tube == .tall ? -0.06 * (1 - barrel.wTight) : 0
            target = target + (clamp(barrel.cur.e.comp + tall, 0, 1) - target) * barrel.cur.weight
        }
        let ext = target < rs.comp
        rs.comp += (target - rs.comp) * min(1, dt * 9 / style0.flow * (ext ? style0.extend : 1))
        rs.land = max(0, rs.land - dt * 2.4); rs.impact = max(0, rs.impact - dt * 3.2)
    }

    // MARK: barrel space

    /// Height of the surfer's head above the deck for a compression (world units).
    public func bodyH(_ c: Double) -> Double {
        let Pz = 0.035 + 0.44 - 0.27 * c, bend = max(0, c - 0.6) * 1.6 + max(0, c - 0.85) * 6
        let spz = 1 / (1 + pow(0.12 * bend, 2) + pow(0.5 * bend + 0.05, 2)).squareRoot()
        return (Pz + spz * 0.3 + 0.175) * RideScene.RIG_K
    }

    public func hollowPoly(_ X: Double) -> [V2]? {
        let S2 = world.section(X)
        if S2.q < 0.08 { return nil }
        guard let first = S2.pts.firstIndex(where: { $0.reg == 4 }) else { return nil }
        let tip = first - 1
        if tip < 0 { return nil }
        var poly: [V2] = []
        for i in tip..<S2.pts.count {
            poly.append(V2(S2.pts[i].z, S2.pts[i].y))
            if S2.pts[i].reg != 4 && S2.pts[i].y <= 0.001 && S2.pts[i].z > S2.FT.x { break }   // past the vault, down the face
        }
        poly.append(V2(S2.tz + 0.05, 0))
        return poly
    }

    func inPoly(_ poly: [V2], _ z: Double, _ y: Double) -> Bool {
        var c = false
        var j = poly.count - 1
        for i in 0..<poly.count {
            let a = poly[i], b = poly[j]
            if (a.y > y) != (b.y > y) && z < (b.x - a.x) * (y - a.y) / (b.y - a.y) + a.x { c.toggle() }
            j = i
        }
        return c
    }

    func inHollow(_ p: V3, _ margin: Double = 0.15) -> Bool {
        guard let poly = hollowPoly(p.x) else { return false }
        return inPoly(poly, p.z, p.y) && inPoly(poly, p.z - margin, p.y) && inPoly(poly, p.z, p.y + margin)
    }

    public func tubeSpace(_ X: Double, _ p: V3) -> TubeState.Space {
        let S2 = world.section(X)
        guard S2.q >= 0.08, let poly = hollowPoly(X) else { return TubeState.Space(covered: false, clearance: 99, depth: -9, q: S2.q) }
        let depth = S2.tz - p.z, covered = depth > 0.05
        var ceil = 99.0
        var j = poly.count - 1
        for i in 0..<poly.count {
            defer { j = i }
            let a = poly[i], b = poly[j]
            if (a.x - p.z) * (b.x - p.z) > 0 || a.x == b.x { continue }
            let y = a.y + (b.y - a.y) * (p.z - a.x) / (b.x - a.x)
            if y > p.y + 0.05 && y < ceil { ceil = y }
        }
        return TubeState.Space(covered: covered, clearance: ceil - p.y, depth: depth, q: S2.q, tz: S2.tz)
    }

    public func classify(_ t0: TubeState.Space) -> TubeState.Space {
        var t = t0
        if !t.covered { t.cls = .none; t.compNeed = 0.4; return t }
        let hT = bodyH(0.35), hB = bodyH(0.75), hM = bodyH(1) - (isFS ? 0 : 0.04 * RideScene.RIG_K)
        let tall = style0.tube == .tall ? 0.35 : 0.55
        if t.clearance >= hT * 1.05 { t.cls = .open; t.compNeed = tall }
        else if t.clearance >= hB { t.cls = .barrel; t.compNeed = 0.75 }
        else if t.clearance >= hM * 1.02 { t.cls = .tight; t.compNeed = 1 }
        else if t.clearance >= hM * 0.7 && t.depth < 0.55 { t.cls = .coverUp; t.compNeed = 1 }
        else { t.cls = .noRoom; t.compNeed = 1 }
        return t
    }

    /// The space now and ~0.6 s ahead, whether the exit is open, and lip contact (tube.js updateTube, without the
    /// prototype's autopilot line choice; the rules decide what a contact does).
    public func updateTube(dt: Double) {
        if rs.air || rs.wipe > 0 {
            ts.now.covered = false; ts.lipContact = false
            barrel.advance(fs: isFS, now: ts.now, fore: nil, far: nil, comp: rs.comp, rail: rs.rail, air: rs.air, wipe: rs.wipe > 0,
                           rigK: RideScene.RIG_K, dt: dt)
            return
        }
        ts.now = classify(tubeSpace(rs.X, rs.p))
        ts.exitOpen = world.section(rs.X + 2.5 * world.SZ).q < 0.35
        if ts.now.covered { ts.tubeT += dt; ts.outT = 0 } else { ts.tubeT = max(0, ts.tubeT - dt * 2); ts.outT += dt }
        ts.fore = forecast(0.6)
        ts.far = forecast(1.2)
        barrel.advance(fs: isFS, now: ts.now, fore: ts.fore, far: ts.far, comp: rs.comp, rail: rs.rail, air: false, wipe: false,
                       rigK: RideScene.RIG_K, dt: dt)
        // The lip lands on the surfer when even the tightest stance is taller than the room under it, past the tip.
        ts.lipContact = ts.now.covered && ts.now.depth > 0.55 && (barrel.poses != nil ? barrel.noFit(fs: isFS) : rs.headH > ts.now.clearance + 0.06)
    }

    /// The space where the surfer will be `ahead` seconds from now, on the wave as it will be then.
    func forecast(_ ahead: Double) -> TubeState.Space {
        let save = world.Xb, Xf = rs.X + rs.v * cos(rs.psi * Rig.D) * ahead
        world.Xb += world.PEEL * peelMul * ahead
        world.newFrame()
        let t = classify(tubeSpace(Xf, faceFrame(Xf, clamp(rs.s, 0, 1)).p))
        world.Xb = save
        world.newFrame()
        return t
    }

    // MARK: camera

    /// Top of the water at (X, z): the highest outer surface over z (back, crest, lip top, face, flats), not the lip
    /// underside. A camera below it and outside the open hollow is inside the wave.
    func waterTop(_ X: Double, _ z: Double) -> Double {
        let pts = world.section(X).pts
        var top = 0.0
        for i in 1..<pts.count {
            let a = pts[i - 1], b = pts[i]
            if a.reg == 4 || b.reg == 4 { continue }
            if (a.z - z) * (b.z - z) > 0 || a.z == b.z { continue }
            top = max(top, a.y + (b.y - a.y) * (z - a.z) / (b.z - a.z))
        }
        return top
    }

    func underside(_ X: Double, _ z: Double) -> Double? {
        guard let poly = hollowPoly(X) else { return nil }
        var ceil: Double? = nil
        var j = poly.count - 1
        for i in 0..<poly.count {
            defer { j = i }
            let a = poly[i], b = poly[j]
            if (a.x - z) * (b.x - z) > 0 || a.x == b.x { continue }
            let y = a.y + (b.y - a.y) * (z - a.x) / (b.x - a.x)
            if y > 0.2 && (ceil == nil || y > ceil!) { ceil = y }
        }
        return ceil
    }

    func clearLine(_ a: V3, _ b: V3, _ mg: Double = 0.02) -> Bool {
        for i in 1..<8 {
            let q = mix3(a, b, Double(i) / 8)
            let S2 = world.section(q.x)
            if S2.q < 0.08 || q.z > S2.tz {
                let s = (q.z - S2.FT.x) / (S2.fw - S2.FT.x)
                if s >= 0 && s <= 1 && q.y < S2.FT.y * (1 - s) * (1 - s) { return false }
                continue
            }
            if !inHollow(q, mg) { return false }
        }
        return true
    }

    /// Barrel shots. .behind, .ahead and .shoulder are the three prototypes of Jack's barrel overhaul (2026-12-10, A/B/C),
    /// filmed side by side; A (.behind) was chosen (independent review 2026-12-10) and is the default.
    public enum BarrelShot: String, CaseIterable { case mouth, inside, behind, ahead, shoulder, hybrid }
    /// The barrel shot. .mouth (2026-12-10): from just outside the tube's mouth, a little behind the surfer and below the
    /// lip tip, looking in and down the line, so the lip arcs over the top of the frame, the face rises beside the
    /// surfer and the surfer stays a readable size; it never sits in the water or the lip. .inside is build 5's search
    /// for a spot in the hollow behind the surfer (kept for comparison).
    public static var barrelShot = BarrelShot.hybrid
    static let mouthBack = 3.0, mouthOut = 1.0, mouthF = 86.0

    /// The mouth shot for the surfer at P0: (camera, aim).
    func mouthCam(_ P0: V3) -> (pos: V3, tgt: V3) {
        let X = P0.x - RideScene.mouthBack, S = world.section(X), S0 = world.section(P0.x)
        let tip = max(S.tz, S0.tz)                                           // where the lip hangs out to
        let z = max(P0.z + 1.6, tip + RideScene.mouthOut)
        let floor = waterTop(X, z) + 0.45
        // under the lip tip (so it frames the top), never under the water, about the surfer's chest height
        let y = max(floor, min(min(S.ty, S0.ty) - 0.25, P0.y + rs.headH * 0.75))
        return (V3(X, y, z), V3(P0.x + 2.2, P0.y + rs.headH * 0.6, P0.z - 0.35))
    }

    /// Centre of the open hollow's cross-section at X, as (z, y), or nil where the lip isn't thrown.
    func tubeCentre(_ X: Double) -> V2? {
        if let t = world.tube(X) { return V2(t.cz, t.cy) }                  // the wave's own chamber ellipse
        guard let poly = hollowPoly(X), poly.count > 2 else { return nil }
        var z = 0.0, y = 0.0
        for p in poly { z += p.x; y += p.y }
        return V2(z / Double(poly.count), y / Double(poly.count))
    }

    /// Where the barrel opens down the line ahead of X (the first section that is no longer hollow), up to 24 ahead.
    func tubeExitX(_ X: Double) -> Double {
        if let e = world.tubeExit(fromX: X) { return e }
        var x = X
        while x < X + 24 { if world.section(x).q < 0.08 { return x }; x += 0.5 }
        return x
    }

    /// The point on the line from `from` toward `to` closest to `to` that is still in the open hollow (else `to`).
    func keepInHollow(_ from: V3, _ to: V3, _ margin: Double) -> V3 {
        if inHollow(to, margin) { return to }
        var k = 1.0
        while k > 0 { let q = from + (to - from) * k; if inHollow(q, margin) { return q }; k -= 0.1 }
        // No room on the line (a shallow or closing section): stay where the camera was if that is still open air,
        // else come in close behind the surfer rather than into the lip (review 2026-12-10).
        // Outside the rules' tube (a throw the rider is outrunning, a missed barrel) the held camera travels with the rider
        // instead of parking on the wave (films bar_outrun_right f518-525, barrel_balance_left f298-304: 5-6 wu jumps).
        if camS.initialised && inHollow(camS.p, margin) { return rs.rulesTube ? camS.p : camS.p + V3(max(0, camS.riderDX), 0, 0) }
        return from + (to - from) * 0.35
    }

    /// Prototype shots for the surfer at P0: (camera, aim, focal, closest the camera may come to the head).
    func barrelProto(_ shot: BarrelShot, _ P0: V3) -> (pos: V3, tgt: V3, F: Double, minHead: Double, inside: Bool) {
        let chest = V3(P0.x, P0.y + rs.headH * 0.6, P0.z)
        switch shot {
        case .behind:
            // A: behind and slightly beside the surfer inside the tube, looking through the barrel to the opening.
            // Depth reads as distance: deeper, the camera sits further back in the chamber and the mouth looks small and far;
            // running for the exit it closes up and the field widens. A closing lip pushes the shot in (the squeeze).
            let back = 2.4 + 1.2 * rs.tubeDepth - 0.5 * rs.tubeExit - 0.4 * max(0, rs.tubeClosing)
            let X = P0.x - back, c = tubeCentre(X) ?? V2(P0.z, P0.y + 1.2)
            // beside the surfer toward the curtain, so the falling lip edge stays in frame on one side and the face on the other
            let want = V3(X, lerp(c.y, P0.y + rs.headH * 0.75, 0.5), lerp(c.x, P0.z, 0.45) + 0.55)
            let pos = keepInHollow(chest, want, 0.12)
            let ex = tubeExitX(P0.x), ce = tubeCentre(max(P0.x, ex - 1)) ?? V2(P0.z, P0.y + 1)
            let exit = V3(ex, lerp(ce.y, P0.y + 0.8, 0.5), lerp(ce.x, P0.z, 0.4))
            let aim = V3(lerp(chest.x, exit.x, 0.55), lerp(chest.y, exit.y, 0.55) + 0.15, lerp(chest.z, exit.z, 0.55))
            return (pos, aim, 72 - 8 * rs.tubeExit + 6 * max(0, rs.tubeClosing), 2.4, inHollow(pos, 0.1))
        case .ahead:
            // B: low at the water ahead of the surfer, just outside the lip line, looking back into the tube.
            // Kept inside the thrown curtain (pass 5b closes it to the water): outside it the rider is hidden behind a slab.
            let X = min(P0.x + 4.5, tubeExitX(P0.x) + 1.5), c = tubeCentre(X) ?? V2(P0.z + 1.0, P0.y + 1.0)
            let want = V3(X, max(waterTop(X, c.x) + 0.4, lerp(c.y, P0.y + 0.5, 0.6)), lerp(c.x, P0.z + 0.6, 0.5))
            let pos = keepInHollow(chest, want, 0.12)
            // No open chamber ahead yet (a pull-in at 8 ft, a second barrel throwing): A's view from behind, never the
            // mouth or a point on the way to the water (QA ride 10, 2026-12-11).
            // Before the rules have the surfer covered the chamber ahead is still forming: A until then.
            if !rs.rulesTube || !inHollow(pos, 0.1) || pos.x < P0.x + 1.2 { return barrelProto(.behind, P0) }
            // A short chamber puts B close: widen the lens with the distance so the rider stays 50-80 px (8 ft BS was 114).
            let F = 96 * min(1, max(0.55, len(pos - chest) / 4.5))
            // Never pushed further than its own open-air point: the head-distance floor would shove a short chamber's
            // camera out through the curtain into the water (QA ride 10 frames 152-162).
            let mh = min(3.0, max(1.6, len(pos - V3(P0.x, P0.y + 0.9, P0.z)) - 0.05))
            return (pos, V3(P0.x - 1.2, P0.y + rs.headH * 0.65, P0.z - 0.2), F, mh, true)
        case .shoulder:
            // C: tight over the shoulder, the lip curling overhead and the opening ahead.
            let X = P0.x - 1.7, c = tubeCentre(X) ?? V2(P0.z, P0.y + 1.2)
            let want = V3(X, lerp(c.y, P0.y + rs.headH * 1.05, 0.7), lerp(c.x, P0.z + 0.3, 0.7))
            let pos = keepInHollow(chest, want, 0.12)
            return (pos, V3(P0.x + 5, P0.y + rs.headH * 0.7, P0.z - 0.15), 92, 1.7, inHollow(pos, 0.1))
        case .hybrid:
            // D (QA's pick, 2026-12-11): B's view back into the tube at the pull-in, then an orbit round the open side of
            // the surfer to A's view down the barrel to the exit. Never through the face: the arc goes via the curtain side.
            let a = barrelProto(.behind, P0), bb0 = barrelProto(.ahead, P0)
            if rs.tube < 0.05 { camS.hybW = 0; camS.hybRamp = false; camS.hybOff = nil; camS.hybTgt = nil }
            var bb = bb0
            // A short chamber (7 ft) puts B within 3 m: the orbit then fills the frame with the rider on flat-looking water
            // (QA acceptance 01-06). Those barrels stay on A; the swing is for chambers with room to look back into.
            let roomy = bb0.pos.x >= P0.x && len(bb0.pos - chest) >= 3.0
            if camS.hybOff == nil && !roomy {
                if rs.rulesTube && rs.tubeT > 0.25 { camS.hybW = 1 }   // no swing this barrel: never start one late
                return a
            }
            if roomy {
                if camS.hybOff == nil { camS.cutNow = true }
                camS.hybOff = bb0.pos - chest; camS.hybTgt = bb0.tgt - chest; camS.hybF = bb0.F; camS.hybMin = bb0.minHead
            } else if let off = camS.hybOff, let to = camS.hybTgt {
                // The chamber ahead closed (a second barrel, an 8 ft section): keep B's last offset and ease on round to A
                // over 0.6 s; jumping to A's point swung the lagging camera out through the curtain (QA ride 10).
                bb = (chest + off, chest + to, camS.hybF, camS.hybMin, true)
                if rs.rulesTube { camS.hybRamp = true }
            } else {
                // Before the pull-in the chamber is still forming: A until B has had room once.
                return a
            }
            if camS.hybRamp { camS.hybW = min(1, camS.hybW + camS.dt / 0.6) }
            camS.hybW = max(camS.hybW, ManeuverCam.smooth((rs.tubeT - 0.5) / 1.4), min(1, rs.tubeExit * 1.4))
            let w = camS.hybW
            if w >= 1 { return a }
            let va = a.pos - chest, vb = bb.pos - chest
            var aa = atan2(va.z, va.x); let ab = atan2(vb.z, vb.x)
            if aa < ab { aa += 2 * Double.pi }
            // Mid-orbit the arc tucks in close beside the surfer: at 8 ft the curtain side has no room 2.4 m out (QA ride 10).
            let tuck = 1 - 0.4 * sin(Double.pi * w)
            let ang = lerp(ab, aa, w), r = tuck * lerp((vb.x * vb.x + vb.z * vb.z).squareRoot(), (va.x * va.x + va.z * va.z).squareRoot(), w)
            // Mid-swing the camera stays near chest height: with the lifted vault it rose overhead and looked straight
            // down, so the crouched rider read as lying prone on the board (QA 08 f382, 09 f371, 10 f781).
            let sw = sin(Double.pi * w)
            let want = V3(chest.x + cos(ang) * r, chest.y + lerp(vb.y, va.y, w) * (1 - sw) + 0.15 * sw, chest.z + sin(ang) * r)
            let pos = keepInHollow(chest, want, 0.12)
            let tg = V3(lerp(bb.tgt.x, a.tgt.x, w), lerp(bb.tgt.y, a.tgt.y, w) + 0.1 * sw, lerp(bb.tgt.z, a.tgt.z, w))
            return (pos, tg, lerp(bb.F, a.F, w) * max(0.4, tuck * (1 - 0.35 * sin(Double.pi * w))), max(1.0, tuck * lerp(bb.minHead, a.minHead, w)), inHollow(pos, 0.1))
        default:
            let m = mouthCam(P0)
            return (m.pos, m.tgt, RideScene.mouthF, RideScene.tubeCamMinHead, true)
        }
    }

    /// Barrel camera distances (world units, 1 = 2 ft). Build 5 let the camera close to 1.3-1.5 from the head, so the
    /// surfer filled the screen and the lip was out of frame (Jack, 2026-12-10: "the barrel cam still needs work").
    static let tubeCamMaxBack = 5.0, tubeCamMinBack = 2.4, tubeCamMinHead = 2.6

    /// A spot in the open hollow behind the surfer: far back and high in the upper interior, clear sight lines to the
    /// head, hips and board, close to the last chosen spot.
    func tubeCam(_ P0: V3) -> V3? {
        let head = V3(P0.x, P0.y + rs.headH * 0.85, P0.z), board = V3(P0.x + 0.4, P0.y + 0.1, P0.z)
        var best: V3? = nil, bs = -1e9
        var back = RideScene.tubeCamMaxBack
        while back >= 0.5 - 1e-9 {
            for hf in [0.42, 0.52, 0.62, 0.72] { for dz in [0, -0.25, -0.5, 0.25] {
                let X = P0.x - back, z = P0.z + dz
                guard let ceil = underside(X, z) else { continue }
                let S2 = world.section(X), s = (z - S2.FT.x) / (S2.fw - S2.FT.x), floor = s >= 0 && s <= 1 ? S2.FT.y * (1 - s) * (1 - s) : 0
                if ceil - floor < 0.6 { continue }
                let q = V3(X, floor + (ceil - floor) * hf, z)
                let hip = V3(P0.x, P0.y + rs.headH * 0.45, P0.z)
                if !inHollow(q, 0.14) || !clearLine(q, head, 0.12) || !clearLine(q, hip, 0.12) || !clearLine(q, board, 0.08) { continue }
                // far back (the rider small in the tube), a little below the middle of the hollow (the lip arcs over the
                // top of the frame), on the face side rather than out toward the mouth
                var sc = back * 1.0 - abs(hf - 0.5) * 1.2 - (dz > 0 ? dz * 1.6 : -dz * 0.3)
                if let cb = camS.candBack { sc -= len(V3(back - cb, q.y - P0.y - camS.candDy, q.z - P0.z - camS.candDz)) * 0.8 }
                if sc > bs { bs = sc; best = q }
            } }
            back -= 0.3
        }
        return best
    }

    /// Chase camera behind, low and back, aimed down the line; in the barrel a spring-driven blend into a searched
    /// spot inside the hollow, widening the field of view when it gets tight (tube.js camera3).
    func camera(_ dt: Double) {
        let W = world, sz = W.SZ, P0 = rs.p, along = max(0.25, cos(rs.psi * Rig.D)), H0 = W.H0, PEEL = W.PEEL
        var dist = 10.6 * sz * chaseScale, hgt = 4.5 * sz * chaseScale
        let side = 4.4 * sz * chaseScale, ahead = 4.5 * sz * (0.5 + 0.5 * along)
        var aimY = 0.3 * H0
        // Pull back as speed and momentum build: from slow averages, so a single pump or carve never zooms the shot.
        camS.vSlow += (rs.v - camS.vSlow) * (1 - exp(-dt / 1.1))
        camS.pull += (clamp((camS.vSlow / PEEL - 1.05) * 2.2 + rs.momentum * 1.1, 0, 2.2) - camS.pull) * (1 - exp(-dt / 1.6))
        dist += camS.pull * sz; hgt += camS.pull * 0.18 * sz
        // Keep the breaking section in frame: far ahead of the white water the camera eases back (slowly: never a zoom).
        if pocketFraming, let from = maneuverTuning.pocketFromWU, let k = maneuverTuning.pocketPull, let mx = maneuverTuning.pocketMaxWU {
            let gap = rs.X - (W.Xb - W.LP)
            // Not in the barrel: the barrel shot owns the framing there (last frame's barrel weight).
            camS.pocket += (clamp((gap - from * sz) * k, 0, mx * sz) * (1 - sstep(camS.tb)) - camS.pocket) * (1 - exp(-dt / 0.9))
            dist += camS.pocket; hgt += camS.pocket * 0.12
        } else { camS.pocket = 0 }
        if rs.lowTurn { hgt -= 0.7 * sz; aimY += 0.25 * H0 }
        if rs.air { dist += 2.2 * sz; hgt += 0.8 * sz; aimY += 0.3 * H0 }
        if rs.wipe > 0 { dist += 1.5 * sz; hgt += 1.2 * sz }
        var pos = V3(P0.x - dist, hgt + P0.y * 0.3, P0.z * 0.45 + side)
        var tgt = V3(P0.x + ahead, aimY + P0.y * 0.35, P0.z * 0.55 - 0.6 * sz)
        if rs.wipe > 0 { pos.x = camS.p.x + PEEL * 0.4 * dt; tgt.x = camS.t.x + PEEL * 0.4 * dt }
        // Assisted top turn: come in closer, drop toward the water and swing shoreward, looking up at the surfer.
        let mw = rs.wipe > 0 || rs.air ? 0 : rs.maneuverW * (1 - sstep(camS.tb))   // fades out as the barrel shot comes in
        if mw > 0.001 {
            let M = maneuverTuning
            let mpos = V3(P0.x - dist * (1 - M.back), max(0.3 * sz, (hgt + P0.y * 0.3) * (1 - M.descend)), P0.z * 0.45 + side + M.shore * sz)
            let mtgt = V3(P0.x + ahead * M.ahead, P0.y + rs.headH * M.lookUp, P0.z)
            pos = V3(lerp(pos.x, mpos.x, mw), lerp(pos.y, mpos.y, mw), lerp(pos.z, mpos.z, mw))
            tgt = V3(lerp(tgt.x, mtgt.x, mw), lerp(tgt.y, mtgt.y, mw), lerp(tgt.z, mtgt.z, mw))
        }
        // Barrel approach (Jack 2026-12-12): before the rider is covered the camera comes in close behind them, drops
        // toward their shoulder and lines up with the barrel's axis (down the line), so the forming section stays in view
        // and the camera is ahead of the lip that will throw from the white water behind them. Eased over ~0.6 s: no cut.
        camS.riderDX = camS.riderX.map { P0.x - $0 } ?? 0; camS.riderX = P0.x
        camS.ap += ((rs.wipe > 0 ? 0 : rs.barrelApproach) - camS.ap) * (1 - exp(-dt / 0.6))
        let ap = sstep(camS.ap)
        if ap > 0.001 {
            camS.pocket *= 1 - ap
            let back = lerp(3.2, 5.2, sstep(min(1, rs.barrelThrowS / 1.5)))   // close in before the lip throws, not as it does
            let apos = V3(P0.x - back * sz, P0.y + 1.15 * sz + rs.headH * 0.5, P0.z + 0.9 * sz)
            let atgt = V3(P0.x + 9.0 * sz, max(P0.y + rs.headH * 0.6, 0.45 * H0), P0.z - 0.25 * sz)
            pos = V3(lerp(pos.x, apos.x, ap), lerp(pos.y, apos.y, ap), lerp(pos.z, apos.z, ap))
            tgt = V3(lerp(tgt.x, atgt.x, ap), lerp(tgt.y, atgt.y, ap), lerp(tgt.z, atgt.z, ap))
        }
        // The throw zone: behind its front the camera would be inside the folding lip. Stay ahead of it; once there is
        // no room between it and the rider, the barrel shot takes over (it lives in the open chamber).
        var throwClose = false
        if let cf = rs.coverFrontX, rs.wipe == 0 {
            let minX = cf + 0.8 * sz
            if minX < P0.x - 2.2 { if pos.x < minX { pos.x = minX } } else { throwClose = true }
            // The lip has already thrown over where the camera is: the camera is under it now, so it is the barrel shot.
            if rs.barrelApproach > 0.5 && cf > camS.p.x + 0.3 { throwClose = true }
        }
        let Sc = W.section(camS.p.x), camInside = camS.want && camS.tb > 0.6 && Sc.q >= 0.08 && Sc.tz > camS.p.z - 0.3
        let fore = ts.fore
        // Free movement (Jack 2026-12-11: "barrel camera only with real hollow geometry, never during crumbling sections"):
        // only the rules' barrel swings the camera (QA: lining up for one cut to a tube shot on the open wall before it).
        let drawnCover = (ts.now.covered && ts.now.cls != .noRoom)
            || (!ts.now.covered && fore != nil && fore!.covered && fore!.cls != .noRoom && rs.barrelIntent)
        // Under free movement the drawn lip already over the rider still counts (the thrown curtain hides a chase camera
        // outside it), but not a cover that is only ahead of them (that was the tube shot on the open wall).
        let drawnNow = ts.now.covered && ts.now.cls != .noRoom
        // Free movement: "camera already inside the curl" only holds while the rider is still in there with it. After the exit
        // it latched the shot on a hollow spot of the wave while the rider rode away (film barrel_balance_right f515-525:
        // camera parked 11 wu behind, then a 4 wu jump).
        let insideHolds = !barrelCamOnRulesOnly || rs.rulesTube || drawnNow || (rs.barrelFlow == .entry || rs.barrelFlow == .deep)
        // On the way out (exit, collapse, missed) the throw front is behind the rider and nothing pulls the camera back in.
        let leavingBarrel = barrelCamOnRulesOnly && (rs.barrelFlow == .exit || rs.barrelFlow == .collapse || rs.barrelFlow == .missed)
        if leavingBarrel { throwClose = false }
        var wantB = rs.wipe == 0 && ((camInside && insideHolds) || rs.rulesTube || throwClose || (barrelCamOnRulesOnly ? drawnNow || rs.pullingIn : drawnCover))
        if barrelCamOnRulesOnly {
            // On the way in the cover comes and goes for a moment (lip over the rider, then the barrel proper): the
            // camera stays with the barrel for 1.5 s rather than flicking out and back. After a barrel it leaves at once.
            if rs.rulesTube || rs.wipe != 0 || leavingBarrel { camS.leadHold = 0 } else if wantB { camS.leadHold = 1.5 }
            else if camS.leadHold > 0 { camS.leadHold -= dt; wantB = true }
        }
        // Jack 2026-12-11: the view from behind, down the barrel, is the shot; no look-back swing through the wave.
        let shot: BarrelShot = barrelCamOnRulesOnly && RideScene.barrelShot == .hybrid ? .behind : RideScene.barrelShot
        let want: Double = wantB ? 1 : 0
        // Free movement: the rules' barrel starts with the rider already covered, so an eased swing in from the chase
        // camera crossed the back of the wave for ~1 s and lost the rider (QA lowers_right_101 f395-455). Cut straight in.
        // (After an approach the camera is already close behind the rider and lined up: it eases in instead.)
        if barrelCamOnRulesOnly && wantB && !camS.want && camS.tb < 0.5 && camS.ap < 0.5 { camS.tb = 1; camS.tbv = 0; camS.cutNow = true }
        if !wantB && camS.want { camS.exitClamp = 1; camS.exitX = camS.p.x }
        camS.want = wantB; camS.exitClamp = max(0, camS.exitClamp - dt / 1.8)
        if camS.exitClamp > 0, let ex = camS.exitX {
            let k = sstep(min(1, camS.exitClamp * 1.6)), hX = W.section(ex).h
            camS.exitX = ex + rs.v * dt
            pos.x = lerp(pos.x, max(pos.x, camS.exitX!), k); pos.y = lerp(pos.y, max(pos.y, hX * 1.2), k)
        }
        // After an approach the camera is already close: settle in, no lunge; but if the lip is already over it, go now.
        let lipOverCam = (rs.coverFrontX ?? -1e9) > camS.p.x - 0.5 * sz
        let w = wantB ? (camS.ap > 0.5 && !lipOverCam ? 4.0 : 9.0) : 4.5
        camS.tbv += (-2 * w * camS.tbv - w * w * (camS.tb - want)) * dt; camS.tb = clamp(camS.tb + camS.tbv * dt, 0, 1)
        let b = sstep(camS.tb)
        rs.tube = b
        var F = 150.0, cy = 0.40
        var minHead = RideScene.tubeCamMinHead
        if b > 0.001 && shot == .mouth {
            let m = mouthCam(P0)
            pos = V3(lerp(pos.x, m.pos.x, b), lerp(pos.y, m.pos.y, b), lerp(pos.z, m.pos.z, b))
            tgt = V3(lerp(tgt.x, m.tgt.x, b), lerp(tgt.y, m.tgt.y, b), lerp(tgt.z, m.tgt.z, b))
            F = lerp(150, RideScene.mouthF, b); cy = lerp(0.40, 0.46, b)
            rs.camInHollow = inHollow(camS.p, 0); camS.cand = nil; camS.candBack = nil
        } else if b > 0.001 && shot != .inside {
            // Prototypes A/B/C: shots inside the tube come in through the mouth (a curve via the mouth shot), so the
            // camera never sweeps through the lip or the back of the wave; every prototype now comes through it (pass 5b closes the curtain, so nothing stays outside).
            camS.dt = max(1e-3, dt)
            var m = barrelProto(shot, P0)
            do {
                // Into the chamber only where it has room for the camera; until then (and as it closes) the mouth shot.
                camS.inW += ((m.inside ? 1 : 0) - camS.inW) * (1 - exp(-dt / 0.18))
                // B and D look back from ahead of the surfer: a blend from the mouth shot crosses the curtain (QA ride 10),
                // so once their point is open air they take it outright.
                if m.inside && (shot == .ahead || shot == .hybrid) { camS.inW = 1 }
                if m.inside && barrelCamOnRulesOnly && camS.inW < 0.5 && camS.ap < 0.5 { camS.inW = 1; camS.cutNow = true }   // cut in, never a sweep through the curtain
                let mo = mouthCam(P0), k = camS.inW
                m = (V3(lerp(mo.pos.x, m.pos.x, k), lerp(mo.pos.y, m.pos.y, k), lerp(mo.pos.z, m.pos.z, k)),
                     V3(lerp(mo.tgt.x, m.tgt.x, k), lerp(mo.tgt.y, m.tgt.y, k), lerp(mo.tgt.z, m.tgt.z, k)),
                     lerp(RideScene.mouthF, m.F, k), lerp(RideScene.tubeCamMinHead, m.minHead, k), m.inside)
            }
            camS.protoPos = m.inside ? m.pos : nil; camS.protoTgt = m.tgt
            do {
                let door = mouthCam(P0).pos, u = 1 - b
                pos = pos * (u * u) + door * (2 * u * b) + m.pos * (b * b)
            }
            tgt = V3(lerp(tgt.x, m.tgt.x, b), lerp(tgt.y, m.tgt.y, b), lerp(tgt.z, m.tgt.z, b))
            F = lerp(150, m.F, b); cy = lerp(0.40, 0.46, b); minHead = m.minHead
            rs.camInHollow = inHollow(camS.p, 0); camS.cand = nil; camS.candBack = nil
        } else if b > 0.001 {
            camS.searchT -= dt
            let leaving = !ts.now.covered && camS.candBack != nil
            if leaving { camS.candBack = max(RideScene.tubeCamMinBack, camS.candBack! - 4 * dt); camS.candDz += (0 - camS.candDz) * min(1, 4 * dt) }
            var q: V3? = nil
            if !leaving && camS.searchT <= 0 { camS.searchT = 0.09; q = tubeCam(P0) }
            if let q = q { camS.cand = q; camS.candBack = P0.x - q.x; camS.candDy = q.y - P0.y; camS.candDz = q.z - P0.z }
            var tp: V3? = camS.candBack.map { V3(P0.x - $0, P0.y + camS.candDy, P0.z + camS.candDz) }
            if tp == nil || (ts.now.covered && !inHollow(tp!, 0.08) && !leaving) {
                let ceil = underside(P0.x, P0.z)
                tp = V3(P0.x - RideScene.tubeCamMinBack, P0.y + ((ceil ?? P0.y + 2) - P0.y) * 0.5, P0.z)
                if q == nil { camS.candBack = RideScene.tubeCamMinBack; camS.candDy = tp!.y - P0.y; camS.candDz = 0; camS.searchT = 0 }
            }
            let tt = V3(P0.x + 9, P0.y + 0.7, P0.z - 0.2)
            let S0 = W.section(P0.x + 0.3), ceil0 = underside(P0.x + 0.3, P0.z) ?? (P0.y + 2)
            let door = camS.want ? V3(P0.x + 0.3, P0.y + (ceil0 - P0.y) * 0.55, max(P0.z + 0.4, S0.tz + 0.5))
                : V3(camS.exitX ?? P0.x - 1, W.section(camS.exitX ?? P0.x).h * 1.2, P0.z + 0.8)
            let u = 1 - b
            pos = pos * (u * u) + door * (2 * u * b) + tp! * (b * b)
            tgt = V3(lerp(tgt.x, tt.x, b), lerp(tgt.y, tt.y, b), lerp(tgt.z, tt.z, b))
            let back = camS.candBack ?? 2
            F = lerp(150, clamp(64 + back * 9, 66, 96), b); cy = lerp(0.40, 0.5, b)
            rs.camInHollow = inHollow(camS.p, 0)
        } else { rs.camInHollow = false; camS.cand = nil; camS.candBack = nil }
        do {
            let hd = V3(P0.x, P0.y + 0.9, P0.z), dv = pos - hd, L = len(dv), mn = lerp(2.9, minHead, b)
            if L < mn { pos = hd + (L > 1e-3 ? dv : V3(-1, 0.3, 0)) * (mn / max(L, 1e-3)) }
        }
        if rs.exitFlash > 0 { F *= 1 - 0.12 * sin(min(1, 1 - rs.exitFlash) * Double.pi) }
        if rs.entryPunch > 0 { F *= 1 + 0.07 * sin(min(1, 1 - rs.entryPunch) * Double.pi) }
        if mw > 0.001 { F *= 1 + maneuverTuning.zoom * mw * (1 - b) }
        var punchK = 0.0
        if camS.punchT > 0 && camS.punchDur > 0 {
            punchK = camS.punchT / camS.punchDur; punchK *= punchK
            F *= 1 + camS.punchZ * punchK
            camS.punchT = max(0, camS.punchT - dt)
        }
        if !camS.initialised { camS.p = pos; camS.t = tgt; camS.F = F; camS.initialised = true }
        let fast = 1 - exp(-dt * (9 + b * 10)), slow = 1 - exp(-dt * (3 + b * 12)), side2 = 1 - exp(-dt * (2.2 + b * 12))
        camS.p = V3(camS.p.x + (pos.x - camS.p.x) * fast, camS.p.y + (pos.y - camS.p.y) * slow, camS.p.z + (pos.z - camS.p.z) * side2)
        let et = 1 - exp(-dt * (4 + b * 8))
        camS.t = V3(camS.t.x + (tgt.x - camS.t.x) * max(et, fast * 0.6), camS.t.y + (tgt.y - camS.t.y) * et, camS.t.z + (tgt.z - camS.t.z) * et)
        camS.F += (F - camS.F) * (1 - exp(-dt * 8))
        if camS.cutNow { camS.cutNow = false; if b > 0.5 { camS.p = pos; camS.t = tgt; camS.F = F } }
        // Shots inside the tube: the smoothed camera must not lag into the wall or the lip.
        if b > 0.5 && shot != .mouth && shot != .inside && ts.now.covered && !inHollow(camS.p, 0.05) {
            // The smoothed camera lags on the straight line from the ride camera, which for a shot ahead of the surfer
            // crosses the thrown curtain (QA ride 10, 8 ft BS: B sat in the water for 1.8 s). If the shot's own point is
            // open air, cut to it: a cut into the tube reads; a camera outside the curtain shows a bare wall.
            if inHollow(pos, 0.08) { camS.p = pos; camS.t = tgt; camS.F = F }   // a cut takes the shot's aim and lens too
            else if let pp = camS.protoPos, inHollow(pp, 0.08) {
                // the last few per cent of the blend through the mouth door can still sit in the lip: take the shot itself
                camS.p = pp; camS.t = camS.protoTgt ?? tgt; camS.F = F
            }
            else { camS.p = keepInHollow(V3(P0.x, P0.y + rs.headH * 0.6, P0.z), camS.p, 0.08) }
        }
        do {
            let hd = V3(P0.x, P0.y + 0.9, P0.z), dv = camS.p - hd, L = len(dv), mn = lerp(2.2, min(RideScene.tubeCamMinHead - 0.2, shot == .shoulder ? 1.6 : shot == .ahead || shot == .hybrid ? minHead - 0.05 : 9), rs.tube)
            if L < mn { camS.p = hd + (L > 1e-3 ? dv : V3(-1, 0.3, 0)) * (mn / max(L, 1e-3)) }
        }
        // Never inside the water: leaving the barrel the blend can sweep the camera through the lip or under the face
        // (BarrelScreenshot exit was all blue). Only a camera outside the open hollow is lifted; the tube framing is not.
        if !inHollow(camS.p, 0) {
            let top = waterTop(camS.p.x, camS.p.z) + 0.35 * sz
            if camS.p.y < top { camS.p.y = top; camLifted += 1 }
        }
        // Clearance (barrel anticipation, hard requirement): the camera, its near-plane samples and the path it moved
        // along this frame must all be in air: never in the face, the lip, the trough, the back of the wave or the white
        // water wall. Same geometry the renderer draws and the rules' barrel shapes (World.section).
        camDebug.target = pos; camDebug.approach = ap; camDebug.corrected = false
        do {
            let head = V3(P0.x, P0.y + rs.headH * 0.6, P0.z), prev = lastCamP ?? camS.p
            let margin = 0.18 * sz
            var bad = camClearance(camS.p, aim: camS.t) < margin
            if !bad { for i in 1..<4 where camClearance(mix3(prev, camS.p, Double(i) / 4), aim: camS.t) < 0 { bad = true; break } }
            if bad {
                camDebug.corrected = true; camCorrected += 1
                // 1) slide toward the rider along the line from their chest (always air) to the first clear point;
                // 2) failing that, rise straight up out of the water; 3) failing that, close behind the head.
                // Every way out, each at its first clear point; the one nearest last frame's camera wins, so a correction
                // never swings the camera a long way in one frame (film bar_highline_right f400-402: up 1.8, then down 2.7).
                // 0) under a thrown lip: into the open chamber at the same X (the lip passes over the camera);
                // 1) toward the rider along the line from their chest (always air); 2) straight up out of the water;
                // 3) only part of the way from last frame's camera toward the wanted one.
                var cands: [V3] = []
                if let c = tubeCentre(camS.p.x) {
                    let ctr = V3(camS.p.x, c.y, c.x)
                    var k = 0.0
                    while k <= 1.0 { let q = camS.p + (ctr - camS.p) * k; if camClearance(q, aim: camS.t) >= margin { cands.append(q); break }; k += 0.1 }
                }
                var k = 1.0
                while k > 0.25 { let q = head + (camS.p - head) * k; if camClearance(q, aim: camS.t) >= margin { cands.append(q); break }; k -= 0.05 }
                do {
                    var q = camS.p
                    for _ in 0..<40 { q.y += 0.15 * sz; if camClearance(q, aim: camS.t) >= margin { cands.append(q); break } }
                }
                if lastCamP != nil {
                    var k = 0.9
                    while k > 0.05 {
                        let q = prev + (camS.p - prev) * k
                        if camClearance(q, aim: camS.t) >= margin && camClearance(mix3(prev, q, 0.5), aim: camS.t) >= 0 { cands.append(q); break }
                        k -= 0.1
                    }
                }
                let fixed = cands.min { len($0 - prev) < len($1 - prev) }
                camS.p = fixed ?? head + norm(camS.p - head) * 1.2
            }
            let c = camClearance(camS.p, aim: camS.t)
            camDebug.clearance = c; camDebug.actual = camS.p
            camDebug.violation = c < 0
            if c < 0 { camViolations += 1 }
            lastCamP = camS.p
        }
        let sh = (rs.impact * rs.impact + camS.punchShake * punchK) * 0.22 * sz * (1 - b) + rs.tubeDanger * rs.tubeDanger * 0.12 * b, R = sin(W.tms * 0.09), R2 = cos(W.tms * 0.13)
        lookAt(camS.p, V3(camS.t.x, camS.t.y + sh * R, camS.t.z + sh * R2))
        W.cam.F = camS.F * World.pixelScale; W.cam.cy = Double(World.H) * cy; W.cam.cx = Double(World.W) / 2
        W.cam.basis()
    }

    var lastCamP: V3? = nil

    /// How far the camera at `p` is from water (world units, < 0 inside): in the open hollow, the distance to the chamber's
    /// walls in the cross-section; elsewhere the height over the water's top (face, lip, back, flats, white water). Also
    /// samples the near plane (a little ahead along the aim and to each side) so the lens never cuts into a surface.
    public func camClearance(_ p: V3, aim: V3) -> Double {
        let f = norm(aim - p), side = norm(cross(f, V3(0, 1, 0))), up = cross(side, f)
        var worst = 99.0
        let ahead = f * 0.35, sd = side * 0.3, u = up * 0.25
        let samples: [V3] = [V3(0, 0, 0), ahead, ahead + sd, ahead - sd, ahead + u, ahead - u]
        for o in samples {
            worst = min(worst, pointClearance(p + o))
            if worst < -1 { break }
        }
        return worst
    }

    func pointClearance(_ q: V3) -> Double {
        if let poly = hollowPoly(q.x), inPoly(poly, q.z, q.y) {
            var d = 99.0
            var j = poly.count - 1
            for i in 0..<poly.count {
                defer { j = i }
                if i == 0 { continue }                                     // the open mouth under the tip is air, not water
                let a = poly[i], b = poly[j], ab = V2(b.x - a.x, b.y - a.y), L2 = ab.x * ab.x + ab.y * ab.y
                let t = L2 > 0 ? clamp(((q.z - a.x) * ab.x + (q.y - a.y) * ab.y) / L2, 0, 1) : 0
                d = min(d, hypot(q.z - (a.x + ab.x * t), q.y - (a.y + ab.y * t)))
            }
            return d
        }
        return q.y - waterTop(q.x, q.z)
    }

    func lookAt(_ pos: V3, _ tgt: V3) {
        let d = norm(tgt - pos)
        world.cam.x = pos.x; world.cam.y = pos.y; world.cam.z = pos.z
        world.cam.pitch = asin(clamp(-d.y, -1, 1)); world.cam.yaw = atan2(-d.z, d.x)
    }

    // MARK: spray, wake, contact

    /// Particles alive at most (feel.json spray.maxParticles): bursts stop adding once it is reached.
    public var maxParticles = 900
    /// Below this turn load (|omega| * v / 900) a turn throws only a little rail spray: small corrections stay quiet and
    /// the big fans come from the turn's own burst (sprayBurst at the whip).
    public var weakTurnLoad = 0.35

    func emitSpray(_ dt: Double) {
        if rs.air { return }
        let rail = abs(rs.rail), turn = min(1, abs(rs.omega) / 300)
        let load = min(1, abs(rs.omega) * rs.v / 900), strong = sstep(clamp((load - 0.4 * weakTurnLoad) / max(0.01, weakTurnLoad), 0, 1))
        emitAcc += dt * (rs.v * rs.v * 0.5 + rail * turn * rs.v * (12 + 28 * strong) + (rs.omega < -300 ? 40 * strong : 0) + pumpSpray * rs.v * 14)
        let n = Int(emitAcc.rounded(.down)); emitAcc -= Double(n)
        let outward = rs.omega >= 0 ? rs.Y * -1 : rs.Y
        for _ in 0..<n {
            let tailF = 0.7 + random() * 0.5, at = rs.p + rs.H * (-tailF * RideScene.RIG_K * 0.45) + outward * 0.15
            let pw = (0.6 + rs.v * 0.22) * (0.5 + rail * turn * 1.6) * (0.6 + random() * 0.7)
            let d = norm(outward * (1.1 * (0.3 + turn)) + rs.N * (0.9 + random() * 0.6) + rs.H * -0.35)
            let vx = d.x * pw * 2 + rs.vel.x * 0.4 + (random() - 0.5) * 0.4, vy = d.y * pw * 2, vz = d.z * pw * 2 + (random() - 0.5) * 0.4
            let life = 0.3 + random() * 0.5 * (0.4 + turn)
            wparts.append(Particle(x: at.x, y: at.y + 0.05, z: at.z, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: random() < 0.1 + turn * 0.3))
        }
    }

    /// A camera punch: push in by `zoom` (0.05 = 5 % closer) with a little `shake`, easing out over `seconds`.
    /// A weaker punch never cuts a stronger one short.
    /// Render-side peak hold. The sim is not stepped from here. 0 until notePeak arms it.
    public var peakHoldFrames = 0
    /// 0..1 for the app to play one impact haptic, then clear.
    public var peakHaptic = 0.0
    public private(set) var peakMark = -1
    var peakBuf: [UInt8]? = nil

    /// Freeze the picture around a major move's peak. Frames are 60 Hz display frames, about 66–116 ms.
    public func notePeak(tick: Int, name: String, tier: Int, powerQ: Int) {
        guard peakMark != tick, peakBuf == nil, peakHoldFrames == 0 else { return }
        let major = name == "power carve" || name == "snap" || name == "layback hack" || name == "cutback" || name == "roundhouse" || name == "power roundhouse"
        let q = powerQ > 0 ? powerQ : tier * 340
        guard major, tier >= 2 || q >= 680 else { return }
        peakMark = tick
        peakHoldFrames = 4 + min(3, q / 340)
        peakHaptic = 0.45 + 0.55 * Double(min(q, 1024)) / 1024
        punch(zoom: 0.03 + 0.04 * Double(min(q, 1024)) / 1024, shake: 0.15, seconds: 0.1)
        sprayBurst(.fan, count: 8 + q / 80, power: Double(min(q, 1024)) / 1024)
    }

    public func punch(zoom: Double, shake: Double, seconds: Double) {
        let left = camS.punchDur > 0 ? camS.punchT / camS.punchDur : 0
        if camS.punchZ * left * left > zoom && camS.punchShake * left * left >= shake { return }
        camS.punchZ = zoom; camS.punchShake = shake; camS.punchDur = seconds; camS.punchT = seconds
    }

    public enum Burst { case fan, lip, landing }

    /// A burst of spray for one moment of the ride, scaled by its power 0..1:
    /// fan = the turn's spray thrown off the tail and outside rail at the whip, lip = the lip and tail releasing as the
    /// board leaves the wave, landing = the splash as the board lands back on the face.
    public func sprayBurst(_ kind: Burst, count: Int, power: Double) {
        let room = max(0, maxParticles - wparts.count), n = min(count, room)
        guard n > 0 else { return }
        let p = clamp(power, 0, 1)
        // The outside of the turn: the side the tail is swinging toward.
        let outward = rs.omega >= 0 ? rs.Y * -1 : rs.Y
        for _ in 0..<n {
            switch kind {
            case .fan:
                let tailF = 0.75 + random() * 0.4, at = rs.p + rs.H * (-tailF * RideScene.RIG_K * 0.45) + outward * 0.2
                let pw = (1.2 + rs.v * 0.25) * (0.7 + p * 1.1) * (0.55 + random() * 0.7)
                let d = norm(outward * (1.3 + random() * 0.5) + rs.N * (1.1 + p * 0.7 + random() * 0.6) + rs.H * (-0.6 + random() * 0.5))
                let vx = d.x * pw * 2 + rs.vel.x * 0.3 + (random() - 0.5) * 0.5, vy = d.y * pw * 2, vz = d.z * pw * 2 + (random() - 0.5) * 0.5
                wparts.append(Particle(x: at.x, y: at.y + 0.08, z: at.z, vx: vx, vy: vy, vz: vz, life: 0.45 + random() * (0.4 + 0.5 * p), a: 0,
                                       big: random() < 0.2 + p * 0.35))
            case .lip:
                let at = rs.p + rs.H * (-(0.5 + random() * 0.6) * RideScene.RIG_K * 0.45)
                let pw = (0.8 + p) * (0.5 + random() * 0.8)
                let vx = rs.vel.x * 0.25 + (random() - 0.5) * 0.8, vy = (1.5 + random() * 2.5) * pw, vz = (random() - 0.3) * 1.2 * pw
                wparts.append(Particle(x: at.x, y: at.y + 0.1, z: at.z, vx: vx, vy: vy, vz: vz, life: 0.4 + random() * 0.5, a: 0, big: random() < 0.15))
            case .landing:
                let a = random() * 2 * Double.pi, rr = 0.3 + random() * 0.5
                let at = rs.p + rs.H * ((random() - 0.6) * RideScene.RIG_K * 0.5)
                let pw = (0.8 + p * 1.4) * (0.5 + random() * 0.7)
                let vx = cos(a) * rr * pw * 1.6 + rs.vel.x * 0.35, vy = (1.4 + random() * 2.2) * pw, vz = sin(a) * rr * pw * 1.6
                wparts.append(Particle(x: at.x, y: at.y + 0.05, z: at.z, vx: vx, vy: vy, vz: vz, life: 0.4 + random() * (0.4 + 0.4 * p), a: 0,
                                       big: random() < 0.15 + p * 0.3))
            }
        }
    }

    func stepParts(_ dt: Double) {
        for i in wparts.indices {
            wparts[i].x += wparts[i].vx * dt; wparts[i].y += wparts[i].vy * dt; wparts[i].z += wparts[i].vz * dt
            wparts[i].vy -= 9 * dt; wparts[i].vx *= 1 - 1.2 * dt; wparts[i].vz *= 1 - 0.8 * dt; wparts[i].a += dt
        }
        wparts.removeAll { $0.a > $0.life || $0.y < -0.3 }
        if !rs.air { let tail = rs.p + rs.H * (-RideScene.RIG_K * 0.4); trail.append((tail.x, tail.y, tail.z, world.tms, rs.v / world.PEEL)) }
        while let f = trail.first, world.tms - f.t > 1100 { trail.removeFirst() }
    }

    func emitLip(_ dt: Double) {
        let W = world
        var i = 0.0
        while i < 16 * dt {
            let X = W.Xb + (random() - 0.7) * W.LP, S3 = W.section(X)
            let vx = (random() - 0.5) * 0.5, vy = 0.8 + random() * 1.2, vz = -1.2 - random() * 1.5, life = 0.45 + random() * 0.4
            wparts.append(Particle(x: X, y: S3.h + 0.05, z: 0.1, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: false))
            i += 1
        }
        let X1 = W.Xb - W.LP
        i = 0
        while i < 30 * dt {
            let x = X1 + (random() - 0.5) * 1.4, z = W.H0 * 0.95 + (random() - 0.3) * 0.6
            let vx = (random() - 0.5) * 1, vy = 2.5 + random() * 3.5, vz = 1 + random() * 2, life = 0.45 + random() * 0.5
            wparts.append(Particle(x: x, y: 0.1, z: z, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: random() < 0.08))
            i += 1
        }
    }

    func emitSpit() {
        let X = rs.p.x - 1.2
        for _ in 0..<90 {
            let x = X - random() * 1.5, y = rs.p.y + 0.5 + random() * 1.2, z = rs.p.z + (random() - 0.5) * 0.8
            let vx = world.PEEL * (1.4 + random()), vy = 0.5 + random() * 1.5, vz = (random() - 0.5) * 1.5, life = 0.5 + random() * 0.6
            wparts.append(Particle(x: x, y: y, z: z, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: random() < 0.3))
        }
    }

    /// A burst of white water when the lip lands on the surfer.
    public func wipeoutBurst() {
        for _ in 0..<140 {
            let x = rs.p.x + (random() - 0.5) * 1.5, y = rs.p.y + random() * 0.5, z = rs.p.z + (random() - 0.3) * 1.2
            let vx = (random() - 0.3) * 2, vy = 1 + random() * 4, vz = 0.5 + random() * 2.5, life = 0.5 + random() * 0.9
            wparts.append(Particle(x: x, y: y, z: z, vx: vx, vy: vy, vz: vz, life: life, a: 0, big: random() < 0.25))
        }
    }

    func drawWake() {
        let p = world.pal, W = World.W, H = World.H
        for (i, q) in trail.enumerated() {
            let age = (world.tms - q.t) / 1100, spread = 0.06 + age * 0.35
            for side in [-1.0, 1.0] {
                guard let pr = world.cam.proj(q.x, q.y + 0.02, q.z + side * spread) else { continue }
                let x = Int(jround(pr.x)), y = Int(jround(pr.y))
                if x < 0 || y < 0 || x >= W || y >= H { continue }
                if Double(world.zbuf[y * W + x]) < pr.z - 0.25 { continue }
                if hsh(Double(i * 3 + (side > 0 ? 1 : 0)), (world.tms / 90).rounded(.down)) < age * 0.9 { continue }
                world.put(x, y, age < 0.3 ? p.foam[0] : age < 0.6 ? p.foam[1] : p.foam[2])
            }
        }
    }

    func drawContact() {
        if rs.air { return }
        let W = World.W, H = World.H
        var a = -1.0
        while a <= 1 + 1e-9 {
            var b = -0.12
            while b <= 0.12 + 1e-9 {
                let q = rs.p + rs.H * (a * RideScene.RIG_K * 0.5) + rs.Y * (b * RideScene.RIG_K)
                if let pr = world.cam.proj(q.x, q.y - 0.01, q.z) {
                    let x = Int(jround(pr.x)), y = Int(jround(pr.y + 1))
                    if x >= 0 && y >= 0 && x < W && y < H {
                        let i = (y * W + x) * 4
                        world.buf[i] = byte(Double(world.buf[i]) * 0.74); world.buf[i + 1] = byte(Double(world.buf[i + 1]) * 0.78)
                        world.buf[i + 2] = byte(Double(world.buf[i + 2]) * 0.84)
                    }
                }
                b += 0.04
            }
            a += 0.08
        }
    }

    func drawParts() {
        let p = world.pal, W = World.W, H = World.H
        for q in wparts {
            guard let pr = world.cam.proj(q.x, q.y, q.z) else { continue }
            let x = Int(jround(pr.x)), y = Int(jround(pr.y))
            if x < 0 || y < 0 || x >= W || y >= H { continue }
            if Double(world.zbuf[y * W + x]) < pr.z - 0.3 { continue }
            let k = q.a / q.life, c = k > 0.6 ? p.foam[2] : k > 0.3 ? p.foam[1] : p.foam[0]
            world.put(x, y, c)
            if q.big && k < 0.5 && pr.z < 10 && pr.z > 4 { world.put(x + 1, y, c); world.put(x, y + 1, p.foam[2]); world.put(x + 1, y + 1, p.foam[3]) }
        }
    }

    // MARK: rider

    /// Pixels per body height the rider was last drawn at, and where (for tests and the app's touch layer).
    public private(set) var riderPx = V2(0, 0), riderScale = 0.0
    /// Sitting or lying in the water: rider pixels below this screen row (the water line at the board) are hidden,
    /// so dangling legs read as under the surface. Nil while riding.
    var waterClipY: Double? = nil
    /// Frames on which the camera had to be lifted out of the water (tests: how often the shot would have clipped).
    public internal(set) var camLifted = 0
    /// Where the wipeout has thrown the rider (and board) from the face point, world units; zero while riding.
    var wipeOff = V3(0, 0, 0)
    /// Seconds after the fall when the rider is fully under and stops being drawn.
    static let wipeGone = 1.15

    /// The wipeout, rs.wipe seconds after the fall: the rider and board are bucked, thrown and tumble, then go under.
    /// High on the face (over the top) the throw is out and down the face with a forward somersault; lower down (hit by
    /// the lip or the foam) it is a sideways roll that is swallowed quicker. The body flails (arms up and out, knees
    /// tucked) instead of keeping the riding pose. Presentation only: the rules have already ended the ride.
    func wipeout(_ B: inout BoardBasis, _ pose: inout RigPose) {
        let t = rs.wipe, overTop = rs.s < 0.35
        let buck = sstep(min(1, t / 0.16)), fly = sstep(min(1, t / 0.85))
        // tumble: the whole rig turns about the board's side axis (somersault) or its length (roll)
        let a = (overTop ? -1.0 : 1.0) * (overTop ? 400.0 : 300.0) * Rig.D * fly + (overTop ? -0.35 : 0.25) * buck
        let axis = overTop ? B.Y : B.H
        func rot(_ v: V3) -> V3 { v * cos(a) + cross(axis, v) * sin(a) + axis * (dot(axis, v) * (1 - cos(a))) }
        B = BoardBasis(H: norm(rot(B.H)), Y: norm(rot(B.Y)), Z: norm(rot(B.Z)))
        // throw: out over the face and down it, with a short arc
        let down = rs.U * -1, out = rs.N
        let reach = overTop ? 2.6 : 1.4, arc = overTop ? 1.1 : 0.5
        wipeOff = down * (reach * fly) + out * (arc * sin(Double.pi * min(1, t / 0.7))) + V3(rs.v * 0.12 * fly, 0, 0)
        // flail: arms thrown up and out, knees folded, spine curled
        let f = buck
        pose.P = mix3(pose.P, V3(0, 0, 0.3), f)
        pose.sp = norm(mix3(pose.sp, V3(0.5, 0.15, 0.85), f))
        pose.hf = mix3(pose.hf, V3(0.3, 0.32, 0.62), f); pose.hb = mix3(pose.hb, V3(-0.28, 0.35, 0.66), f)
        pose.fa = nil; pose.ba = nil
        pose.kf = norm(V3(0.4, 0.9, 0.5)); pose.kb = norm(V3(-0.2, 0.9, 0.55))     // knees folded up toward the chest
        pose.lk = norm(mix3(pose.lk, V3(0.4, 0.6, -0.5), f))
        // under: the water line climbs the body from 0.55 s and covers it by wipeGone
        let sink = clamp((t - (overTop ? 0.6 : 0.45)) / (RideScene.wipeGone - (overTop ? 0.6 : 0.45)), 0, 1)
        if sink > 0 {
            let q = rs.p + wipeOff, surf = waterTop(q.x, q.z)
            if let w = world.cam.proj(q.x, surf + (rs.headH + 0.3) * sink - 0.2, q.z) { waterClipY = w.y }
        }
    }

    func drawRider(_ B: BoardBasis, _ pose: RigPose) {
        let W = World.W, H = World.H, RR = world.pal.ramp
        let rp = rs.p + wipeOff
        guard let pr = world.cam.proj(rp.x, rp.y, rp.z) else { return }
        let cam = world.cam
        let view = { (q: V3) -> V3 in let w = B.H * q.y + B.Y * q.x + B.Z * q.z; return V3(dot(w, cam.r), -dot(w, cam.u), dot(w, cam.f)) }
        let c = cam.f * -1, toCam = V3(dot(c, B.Y), dot(c, B.H), dot(c, B.Z))
        let Spx = max(8, jround(cam.F / pr.z * RideScene.RIG_K))
        riderScale = Spx
        // Animated (Legendary) patterns step at 6 fps over a 2 s loop.
        let phase = (world.tms / 1000 * 6).rounded(.down).truncatingRemainder(dividingBy: 12) / 12
        let cv = Rig.sprite(pose, look: look, S: Spx, opt: Rig.Options(goofy: rigGoofy, view: view, toCam: toCam, phase: phase))
        let cx = pr.x, cy = pr.y, depth = pr.z
        let cycleStep = ((Int((world.tms / 1000 * 6).rounded(.down)) % 4) + 4) % 4
        let OUT = mix3(RR[0], RGB(10, 14, 30), 0.35)
        riderPx = V2(cx, cy)
        let palKey = world.palette == .day ? 0 : 1
        for y in 0..<cv.h { for x in 0..<cv.w {
            let part = cv.part[y * cv.w + x]
            if part == .none || part == .shadow { continue }
            let X = Int(jround(cx - Double(cv.ox) + Double(x))), Y = Int(jround(cy - Double(cv.oy) + Double(y)))
            if let wy = waterClipY, Double(Y) > wy { continue }   // under the surface (outlines included)
            if X < 0 || Y < 0 || X >= W || Y >= H { continue }
            if Double(world.zbuf[Y * W + X]) < depth - 0.8 { continue }
            var col: RGB
            if part == .ink { col = OUT } else {
                let tone = Int(cv.tone[y * cv.w + x]), key = (palKey * 64 + Int(part.rawValue)) * 4 + tone
                if let c0 = Rig.cycling(part, tone, cv.look, step: cycleStep) {
                    let lum = (c0.x * 0.3 + c0.y * 0.59 + c0.z * 0.11) / 255
                    col = mix3(mix3(c0, RR[3], (1 - lum) * 0.26), RR[6], 0.07)
                } else if let base = tintCache[key] { col = base } else {
                    let c0 = Rig.color(part, tone, cv.look), lum = (c0.x * 0.3 + c0.y * 0.59 + c0.z * 0.11) / 255
                    let base = mix3(mix3(c0, RR[3], (1 - lum) * 0.26), RR[6], 0.07)
                    tintCache[key] = base; col = base
                }
                let low = Double(y) / Double(cv.h)
                if low > 0.55 && !rs.air { col = mix3(col, RR[9], (low - 0.55) * 0.42) }
                if rs.tube > 0.5 { col = mix3(col, RR[2], 0.25 * rs.tube) }
            }
            if let wy = waterClipY, Double(Y) > wy - 1 { col = mix3(col, RGB(214, 240, 246), 0.55) }   // water line on the body
            world.put(X, Y, RGB(jround(col.x), jround(col.y), jround(col.z)))
        } }
    }

    // MARK: frame

    /// One frame. Before calling, the caller sets the board's state in `rs` (X, s, phi, psi, v, omega, psiRate, roll,
    /// rail, air, ...) and `world.Xb`, then calls `placeOnFace()` (or sets p/vel when airborne). `dt` is the time
    /// since the last frame (0 = redraw without moving anything).
    public func frame(dt: Double, body c: BodyCommand, draw: Bool = true) {
        waterClipY = nil
        let W = world
        if dt > 0 {
            W.tms += dt * 1000; W.flowT += dt * 1.5 * (W.H0 / 3).squareRoot(); W.propT += dt * 0.6
            rs.exitFlash = max(0, rs.exitFlash - dt * 1.6)
            rs.entryPunch = max(0, rs.entryPunch - dt * 2.2)
        }
        W.newFrame()
        updateTube(dt: dt)
        if dt > 0 { settleCompression(c, dt: dt) }
        pumpSpray = c.pump * pow(max(0, cos(2 * Double.pi * (c.pumpPhase - 0.42))), 6)
        // Board mechanics first (the board lies on the face and banks), then the maneuver clip's extra attitude.
        // The clip must not replace the wave-surface frame; feet stay on that deck.
        mech.live = false
        if boardMechanics && !rs.air && rs.wipe == 0 { updateMechanics(c, dt: dt) }
        if dt > 0 {
            for (kind, power) in maneuvers.update(c.maneuver, fs: isFS, style: style.id, dt: dt) {
                sprayBurst(kind == "lip" ? .lip : kind == "landing" ? .landing : .fan, count: Int(10 + 14 * power), power: power)
            }
        }
        let deck = mech.live ? mechBoardFrame() : boardFrame()
        var B = maneuverBoard(deck), pose = buildPose(B, c, dt > 0 ? dt : 0.016)
        wipeOff = V3(0, 0, 0)
        if rs.wipe > 0 { wipeout(&B, &pose) }
        lastPose = pose; lastBoard = B
        camera(dt > 0 ? dt : 0.016)
        if dt > 0 {
            if rs.wipe == 0 { if mech.live { emitRailSpray(B, c, dt) } else { emitSpray(dt) } }
            emitLip(dt); stepParts(dt)
            if rs.spit > 0 { emitSpit(); rs.spit = 0 }
        }
        if draw { render(B, pose) }
        if let saved = peakBuf {
            world.buf = saved
            peakHoldFrames -= 1
            if peakHoldFrames <= 0 { peakBuf = nil }
        } else if peakHoldFrames > 0, draw {
            peakBuf = world.buf
            peakHoldFrames -= 1
        }
        lastBoard = B
    }

    func render(_ B: BoardBasis, _ pose: RigPose) {
        let W = world
        W.drawSky(); W.drawWave(); drawContact(); drawWake()
        if mech.live { drawRailWash(B) }
        if rs.wipe == 0 || rs.wipe < RideScene.wipeGone { drawRider(B, pose) }
        drawParts()
        if mechDebug && mech.live { drawMechDebug(B, pose) }
        // light: the tube is in the lip's shadow; coming out, the light comes back with a brief lift
        let dk = rs.tube * 0.2 * clamp(ts.now.depth / 1.2, 0.3, 1), lift = rs.exitFlash * 0.16
        if dk > 0.01 || lift > 0.01 {
            var i = 0
            while i < W.buf.count {
                let r = Double(W.buf[i]), g = Double(W.buf[i + 1]), b = Double(W.buf[i + 2])
                W.buf[i] = byte(r * (1 - dk) + (255 - r) * lift); W.buf[i + 1] = byte(g * (1 - dk * 0.8) + (255 - g) * lift)
                W.buf[i + 2] = byte(b * (1 - dk * 0.6) + (255 - b) * lift)
                i += 4
            }
        }
        if waveDir == .left { mirror() }
    }

    func mirror() {
        let W = World.W, H = World.H
        for y in 0..<H { for x in 0..<(W / 2) {
            let a = (y * W + x) * 4, b = (y * W + W - 1 - x) * 4
            for k in 0..<4 { W_swap(a + k, b + k) }
        } }
    }
    @inline(__always) func W_swap(_ a: Int, _ b: Int) { let t = world.buf[a]; world.buf[a] = world.buf[b]; world.buf[b] = t }
}
