// The maneuver camera ("surf drone", Jack 2026-12-09): a layer on top of the chase camera that films a move the way a
// water photographer or a drone pilot would. The chase camera stays the default; for a top turn the drone drops, comes
// in closer and slides toward the beach so it looks slightly up at the board whipping round at the lip; for a powerful
// bottom turn it sits low by the trough; for an air it drops and looks up while keeping the whole rider and the landing
// in frame. It reads the rules' own maneuver clock (FreeState trT / trSwing / trDur / ret, the same clock
// RideAdapter.maneuverBody times the body with), so anticipation, the whip, the hold in the regather and the return
// agree with the body, the spray and the haptics. How strong the treatment is comes from the feel beat's power
// (FeelDirector), so a small correction is barely touched and a committed hack gets the full move.
//
// Renderer independent: it only changes where RideScene.camera puts world.cam (position, aim, focal length), which
// both the CPU pixel renderer and the Metal renderer read. Presentation only: it never writes the rules.
// The barrel camera always wins: the drone fades as the barrel blend or a barrel forecast comes in.
import Foundation

/// Tuning (data/drone_camera.json). Distances in the scene's size unit (World.SZ), aim heights in wave heights (H0).
public struct DroneTuning: Decodable, Equatable {
    /// One maneuver's full-power framing, as offsets from the chase camera.
    public struct Shape: Decodable, Equatable {
        /// + further back, - closer.
        public var dist: Double
        /// + higher, - lower.
        public var height: Double
        /// + toward the beach (the flats in front of the wave), - toward the wave.
        public var shore: Double
        /// Aim point height, in wave heights: + looks up.
        public var aimY: Double
        /// How far ahead down the line the camera aims: - pulls the aim back onto the surfer.
        public var aimAhead: Double
        /// Focal length multiplier: < 1 widens the view (keeps the surfer and the landing in frame when closer).
        public var focal: Double
    }
    public struct Phases: Decodable, Equatable {
        /// Share of the swing spent loading (rail engage) before the move commits; weight reached by then.
        public var loadShare, loadWeight: Double
        /// Seconds the finished move is held after the rules' regather / return ends.
        public var holdS: Double
        /// Spring rates (1/s, critically damped): into the move, back to the chase, out of the way of a barrel.
        public var inRate, outRate, barrelOutRate: Double
    }
    public struct Power: Decodable, Equatable {
        /// Below `weak` the treatment stays at most `weakAmp`; full strength is reached at `full`.
        public var weak, weakAmp, full: Double
        /// Fallback when no feel beat arrives: power from the tier 0...3.
        public var byTier: [Double]
    }
    public struct Air: Decodable, Equatable {
        /// Air height (world units) and spin (degrees) for full treatment.
        public var fullHeight, fullSpin: Double
        /// Extra pull-back per unit of air height so the landing stays in frame.
        public var distPerHeight: Double
    }
    public struct Safety: Decodable, Equatable {
        /// Never closer than this to the head (world units) while the drone is on, and never below the water by less
        /// than `waterMargin` (in SZ).
        public var minHeadDist, waterMargin: Double
        /// Largest swing of the camera's heading away from straight down the line (degrees), so a thumb drag toward
        /// the wall always reads the same way on screen.
        public var maxYawDeg: Double
        /// The aim never pulls back closer than this (SZ) ahead of the surfer: the next section stays in view.
        public var minAimAhead: Double
        /// The rider's head and board must project inside this share of the screen (0.5 = middle half); outside it the
        /// drone backs off.
        public var frameBox: Double
    }
    public var enabled: Bool
    public var top, bottom, carve, cutback, air: Shape
    public var phases: Phases
    public var power: Power
    public var airScale: Air
    public var safety: Safety
    /// A free-steered bottom turn (no trick) gets the bottom shape when the rail load passes this (0..1).
    public var freeTurnLoad: Double
    /// Height on the face (0 trough .. 1 lip) above which a turn is a top turn; below it a bottom turn.
    public var topFromH: Double

    public static func load(_ data: Data) throws -> DroneTuning { try JSONDecoder().decode(DroneTuning.self, from: data) }

    /// The same numbers as data/drone_camera.json, so tests and the scene work without the file.
    public static let standard = DroneTuning(
        enabled: true,
        top: Shape(dist: -3.6, height: -2.5, shore: 2.2, aimY: 0.32, aimAhead: -2.2, focal: 0.88),
        bottom: Shape(dist: -2.8, height: -2.7, shore: 0.9, aimY: 0.12, aimAhead: -1.2, focal: 0.9),
        carve: Shape(dist: -2.2, height: -1.6, shore: 1.2, aimY: 0.16, aimAhead: -1.0, focal: 0.92),
        cutback: Shape(dist: -2.4, height: -1.2, shore: 2.6, aimY: 0.2, aimAhead: -2.0, focal: 0.86),
        air: Shape(dist: -0.6, height: -2.3, shore: 1.4, aimY: 0.22, aimAhead: 0.6, focal: 0.86),
        phases: Phases(loadShare: 0.25, loadWeight: 0.3, holdS: 0.35, inRate: 6.5, outRate: 3.2, barrelOutRate: 9),
        power: Power(weak: 0.3, weakAmp: 0.22, full: 0.8, byTier: [0.3, 0.5, 0.7, 0.9]),
        airScale: Air(fullHeight: 2.2, fullSpin: 360, distPerHeight: 0.6),
        safety: Safety(minHeadDist: 3.0, waterMargin: 0.35, maxYawDeg: 44, minAimAhead: 1.6, frameBox: 0.8),
        freeTurnLoad: 0.75, topFromH: 0.55)
}

/// What the move is, read from the rules each frame (RideAdapter fills it).
public struct DroneCue: Equatable {
    public enum Kind: Int { case none, top, bottom, carve, cutback, air }
    public var kind = Kind.none
    /// The move's clock: ticks into it, the swing and the whole move (swing + regather), and the rules' return ticks.
    public var t = 0, swing = 0, dur = 0, ret = 0
    public var tier = 0
    /// Free steering (no trick): rail load 0..1 while low on the face.
    public var freeLoad = 0.0
    /// In the air: height above the lip (world units), spin so far (degrees), rising.
    public var airH = 0.0, airSpin = 0.0
    public init() {}
}

/// The offset the drone adds to the chase camera this frame.
public struct DroneOffset: Equatable {
    public var dist = 0.0, height = 0.0, shore = 0.0, aimY = 0.0, aimAhead = 0.0, focal = 1.0
    public init() {}
    static func + (a: DroneOffset, b: DroneOffset) -> DroneOffset {
        var r = DroneOffset()
        r.dist = a.dist + b.dist; r.height = a.height + b.height; r.shore = a.shore + b.shore; r.aimY = a.aimY + b.aimY
        r.aimAhead = a.aimAhead + b.aimAhead; r.focal = a.focal + b.focal - 1
        return r
    }
    func scaled(_ k: Double) -> DroneOffset {
        var r = DroneOffset()
        r.dist = dist * k; r.height = height * k; r.shore = shore * k; r.aimY = aimY * k; r.aimAhead = aimAhead * k; r.focal = 1 + (focal - 1) * k
        return r
    }
    /// How far from the plain chase camera, for tests and the capture log.
    public var magnitude: Double { abs(dist) + abs(height) + abs(shore) + abs(aimAhead) + abs(aimY) * 4 + abs(focal - 1) * 10 }
}

public struct DroneCamera {
    public var tuning: DroneTuning
    /// Which phase the move is in, for tests and the capture log.
    public enum Phase: String { case idle, anticipation, execution, hold, recovery, returning }
    public private(set) var phase = Phase.idle
    /// The weight 0..1 the move asks for now, and the power of the current move.
    public private(set) var envelope = 0.0, power = 0.0
    public private(set) var offset = DroneOffset()
    /// 1 = free to move; eased toward 0 as the barrel comes in or the rider leaves the safe frame.
    public private(set) var allow = 1.0
    var vel: DroneOffset = { var v = DroneOffset(); v.focal = 0; return v }()   // spring velocities (focal as focal - 1, at rest 0)
    var kind = DroneCue.Kind.none           // the move being framed (kept through hold and return)
    var holdLeft = 0.0
    var lastT = -1, beatPower: Double? = nil, beatKindAir = false, beatAge = 0.0
    var airPeak = 0.0, airSpinPeak = 0.0

    public init(tuning: DroneTuning = .standard) { self.tuning = tuning }

    public mutating func reset() { self = DroneCamera(tuning: tuning) }

    /// The power of the move just started, from its feel beat (rail engage or air launch).
    public mutating func note(power p: Double, air: Bool) { beatPower = min(1, max(0, p)); beatKindAir = air; beatAge = 0 }

    /// A free-steered turn's power: nothing at the threshold load, 0.8 at the hardest.
    func freePower(_ load: Double) -> Double { 0.8 * min(1, max(0, (load - tuning.freeTurnLoad) / max(0.01, 1 - tuning.freeTurnLoad))) }

    func amp(_ p: Double) -> Double {
        let P = tuning.power
        if p <= P.weak { return P.weakAmp * max(0, p) / max(0.01, P.weak) }
        return P.weakAmp + (1 - P.weakAmp) * sstep((p - P.weak) / max(0.01, P.full - P.weak))
    }

    func shape(_ k: DroneCue.Kind) -> DroneTuning.Shape? {
        switch k {
        case .top: return tuning.top
        case .bottom: return tuning.bottom
        case .carve: return tuning.carve
        case .cutback: return tuning.cutback
        case .air: return tuning.air
        case .none: return nil
        }
    }

    /// One frame. `barrel` is the barrel camera's blend 0..1 and `barrelSoon` a barrel forecast (the drone gets out of
    /// the way), `safe` is whether the rider was inside the safe frame last frame.
    public mutating func step(_ c: DroneCue, barrel: Double, barrelSoon: Bool, safe: Bool, dt: Double) -> DroneOffset {
        let ph = tuning.phases
        var target = 0.0
        beatAge += dt
        if beatAge > 0.25 { beatPower = nil }            // a beat nobody's move claimed (a floater, a pump) goes stale
        // A new move (or the rules' clock went back to the start): take its kind and power.
        if c.kind != .none && c.kind != .air && (c.kind != kind || lastT < 0 || c.t < lastT) {
            kind = c.kind
            let fallback = tuning.power.byTier[max(0, min(tuning.power.byTier.count - 1, c.tier))]
            power = c.freeLoad > 0 && c.swing == 0 ? freePower(c.freeLoad) : fallback
            holdLeft = ph.holdS
        }
        if c.kind == .air && kind != .air {
            kind = .air; airPeak = 0; airSpinPeak = 0; power = tuning.power.byTier[min(3, max(0, c.tier))]; holdLeft = ph.holdS
        }
        // The move's feel beat (it may arrive a frame either side of the rules' clock) sets its power.
        if let bp = beatPower, kind != .none, (kind == .air) == beatKindAir, phase != .returning || c.kind != .none {
            power = bp; beatPower = nil
        }
        if c.kind == .air {
            airPeak = max(airPeak, c.airH); airSpinPeak = max(airSpinPeak, abs(c.airSpin))
            phase = .execution; target = 1
        } else if c.kind != .none && c.swing > 0 {
            let u = Double(c.t) / Double(c.swing)
            if u <= ph.loadShare { phase = .anticipation; target = ph.loadWeight * sstep(u / ph.loadShare) }
            else if u <= 1 { phase = .execution; target = ph.loadWeight + (1 - ph.loadWeight) * sstep((u - ph.loadShare) / 0.45) }
            else { phase = .hold; target = 1 }
            holdLeft = ph.holdS
        } else if c.kind != .none {                       // free-steered bottom turn: follows the load
            phase = .execution; target = 1; holdLeft = ph.holdS
            power = max(power * 0.98, freePower(c.freeLoad))
        } else if c.ret > 0 && kind != .none && kind != .air {
            phase = .recovery; target = 1; holdLeft = ph.holdS
        } else if kind != .none && holdLeft > 0 {
            holdLeft -= dt; phase = .hold; target = 1
        } else if kind != .none {
            phase = .returning; target = 0
            if envelope < 0.02 && offset.magnitude < 0.05 { kind = .none; phase = .idle; power = 0 }
        }
        lastT = c.kind == .none ? -1 : c.t
        envelope = target

        // Out of the barrel's way, and back off if the rider is leaving the safe frame.
        let wantAllow = (barrelSoon ? 0 : 1) * (safe ? 1 : 0.4)
        let ar = wantAllow < allow ? ph.barrelOutRate : ph.outRate
        allow += (wantAllow - allow) * (1 - exp(-dt * ar))

        var want = DroneOffset()
        if let s = shape(kind) {
            var a = amp(power)
            var extraDist = 0.0
            if kind == .air {
                let hK = min(1, airPeak / max(0.01, tuning.airScale.fullHeight)), sK = min(1, airSpinPeak / max(1, tuning.airScale.fullSpin))
                a = min(1, a * (0.55 + 0.3 * hK + 0.15 * sK) + 0.2 * hK)
                extraDist = tuning.airScale.distPerHeight * airPeak
            }
            var o = DroneOffset()
            o.dist = s.dist; o.height = s.height; o.shore = s.shore; o.aimY = s.aimY; o.aimAhead = s.aimAhead; o.focal = s.focal
            want = o.scaled(a * envelope * allow)
            want.dist += extraDist * envelope * allow
        }
        // Critically damped springs per channel: fast in, gentle out, so consecutive moves blend through each other.
        func spring(_ x: inout Double, _ v: inout Double, _ to: Double) {
            let rate = abs(to) > abs(x) ? ph.inRate : (barrelSoon || barrel > 0.01 ? ph.barrelOutRate : ph.outRate)
            v += (-2 * rate * v - rate * rate * (x - to)) * dt
            x += v * dt
        }
        var fo = offset.focal - 1, fv = vel.focal
        spring(&offset.dist, &vel.dist, want.dist)
        spring(&offset.height, &vel.height, want.height)
        spring(&offset.shore, &vel.shore, want.shore)
        spring(&offset.aimY, &vel.aimY, want.aimY)
        spring(&offset.aimAhead, &vel.aimAhead, want.aimAhead)
        spring(&fo, &fv, want.focal - 1)
        offset.focal = 1 + fo; vel.focal = fv
        // The barrel camera's own blend is a spring already: the drone simply gives way to it, all the way.
        let give = 1 - min(1, barrel * 2)
        if give < 1 {
            offset = offset.scaled(give)
            vel.dist *= give; vel.height *= give; vel.shore *= give; vel.aimY *= give; vel.aimAhead *= give; vel.focal *= give
        }
        return offset
    }
}
