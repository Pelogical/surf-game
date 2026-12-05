// Which rider drawing to show, from the ride's state and events. Presentation only: it reads the rules and never
// writes them. Moves and their frames come from the sprite manifest; the swing, regather and boost of a trick are
// timed by the rules' own counters, everything else by `RiderLook.timingMs` in data/presentation.json.
// No SpriteKit here, so it is tested on its own.
import SurfCore

/// What the animator needs from one tick of the ride.
struct RideSnapshot: Equatable {
    var mode = Mode.ride
    var outcome = "riding"
    var trKind = 0, trExt = 0, trT = 0, trSwing = 0, trDur = 0
    var driveT = 0
    var floatT = 0
    var inTube = false, dragging = false
    var airT = 0, airTicks = 0
    var angDeg = 0.0            // heading: + climbs the face, - drops down it
    var low = false             // low on the face (the rules' rearm zone)

    init() {}
    init(_ sim: FreeSim) {
        let st = sim.st
        mode = st.mode; outcome = sim.outcome
        trKind = st.trKind; trExt = st.trExt; trT = st.trT; trSwing = st.trSwing; trDur = st.trDur
        driveT = st.driveT; floatT = st.floatT
        inTube = st.inTube != 0; dragging = st.dragging != 0
        airT = st.airT; airTicks = st.airTicks
        angDeg = Double(normAng(st.ang)) * 360 / 1024
        low = st.low != 0
    }
}

struct RiderFrame: Equatable {
    let move: String
    let index: Int              // into the move's frames
    let column: String
    let kind: String            // key, inbetween, breathe
    let freeRide: Bool          // plain riding: the drawing may lean with the heading
}

struct RiderAnimator {
    struct Config {
        var timingMs: [String: Int]
        var trickCodes: [Int: String]           // rules trick code -> move
        var boostTicks: Int
        var floaterRideTicks: Int, floaterDropTicks: Int
        var dropBelowDeg = -30.0, bottomTurnAboveDeg = 12.0
    }

    let moves: [String: SpriteManifest.Move]
    let config: Config
    private(set) var frame: RiderFrame

    /// A move played by the clock: (move, first frame, time into it in seconds).
    private var timed: (move: String, from: Int, t: Double)?
    private var lastTrick: String?
    private var wasMode = Mode.ride
    private var loopT = 0.0                     // clock for held loops (trim, tube, drag)
    private var prevAng = 0.0
    private var prevDrive = 0
    private var sinceDown = 99.0                // seconds since the heading last pointed down the face
    private var loopMove = ""

    init(manifest: SpriteManifest, config: Config) {
        self.init(moves: manifest.moves, config: config)
    }

    init(moves: [String: SpriteManifest.Move], config: Config) {
        self.moves = moves
        self.config = config
        frame = RiderFrame(move: "trim", index: 0, column: "trim", kind: "key", freeRide: true)
    }

    /// The ride starts already up and riding: show the end of the takeoff (lunge, then the drive). From the lineup the
    /// whole takeoff plays, prone first (`from: 0`), while the camera moves into the riding view.
    mutating func startRide(popUp: Bool, from: Int = 2) {
        timed = popUp ? ("takeoff", from, 0) : nil
        lastTrick = nil
        wasMode = .ride
        loopT = 0
    }

    private func seconds(_ phase: String) -> Double { Double(config.timingMs[phase] ?? 300) / 1000 }

    private func make(_ move: String, _ i: Int, free: Bool = false) -> RiderFrame {
        let m = moves[move]!
        let k = min(max(0, i), m.frames.count - 1)
        return RiderFrame(move: move, index: k, column: m.frames[k], kind: m.kinds[k], freeRide: free)
    }

    /// Key `key` of a move (0-based key number), its in-between once `p` passes the half.
    private func keyed(_ move: String, key: Int, _ p: Double) -> RiderFrame { make(move, 2 * key + (p >= 0.5 ? 1 : 0)) }

    /// A held key and its breathing drawing, alternating.
    private mutating func loop(_ move: String, phase: String, free: Bool = false) -> RiderFrame {
        if loopMove != move { loopMove = move; loopT = 0 }     // a held pose starts on its key
        let step = seconds(phase) / 2
        return make(move, Int(loopT / step) % 2, free: free)
    }

    /// One frame. `wipeProgress` is 0...1 through the wipeout once the ride has ended in one.
    mutating func update(_ s: RideSnapshot, events: [FreeEvent], dt: Double, wipeProgress: Double? = nil) -> RiderFrame {
        loopT += dt
        sinceDown = s.angDeg < -10 ? 0 : sinceDown + dt
        defer { wasMode = s.mode; prevAng = s.angDeg; prevDrive = s.driveT; if frame.move != loopMove { loopMove = "" } }

        if s.mode == .done {
            let wipe: String? = s.outcome == "fall_lip" ? "wipeout_over_top" : s.outcome == "foam" || s.outcome == "fall_tube" ? "wipeout_whitewater" : nil
            guard let move = wipe else { frame = make("trim", 0, free: true); return frame }
            frame = phased(move, progress: wipeProgress ?? 0)
            return frame
        }

        for e in events {
            switch e.type {
            // Pumping is going back and forth: the rules mark each linked change of direction with "flow".
            case "flow" where s.mode == .ride && timed == nil && s.floatT == 0 && !s.inTube && !s.dragging: timed = ("pump", 0, 0)
            case "air_landed": timed = ("air", 4, 0)
            default: break
            }
        }

        switch s.mode {
        case .move:
            timed = nil
            let base = config.trickCodes[s.trKind] ?? "snap"
            let move = base == "snap" && s.trExt != 0 ? "held_wrap" : base
            lastTrick = move
            frame = trick(move, s)
            return frame
        case .air:
            timed = nil
            lastTrick = nil
            let p = Double(s.airT) / Double(max(1, s.airTicks))
            frame = p < 0.3 ? keyed("air", key: 0, p / 0.3) : make("air", p < 0.85 ? 2 : 3)
            return frame
        default: break
        }

        // Riding. A trick that just ended drives off (the rules' boost), or eases back into trim.
        if (wasMode == .move || prevDrive > 0), let t = lastTrick, s.driveT == 0 {
            timed = (t, moves[t]!.frames.count - 1, 0)
            lastTrick = nil
        }
        if s.floatT > 0 {
            timed = nil
            let ride = Double(config.floaterRideTicks), f = Double(s.floatT)
            if f <= ride * 0.4 { frame = keyed("floater", key: 0, f / (ride * 0.4)) }
            else if f <= ride { frame = keyed("floater", key: 1, (f - ride * 0.4) / (ride * 0.6)) }
            else { frame = keyed("floater", key: 2, (f - ride) / Double(max(1, config.floaterDropTicks))) }
            return frame
        }
        if s.driveT > 0, let t = lastTrick {
            let p = 1 - Double(s.driveT) / Double(max(1, config.boostTicks))
            frame = keyed(t, key: moves[t]!.frames.count / 2 - 1, p)
            return frame
        }
        if s.inTube { timed = nil; frame = loop("tube", phase: "hold"); return frame }
        if s.dragging { timed = nil; frame = loop("hand_drag", phase: "hold"); return frame }

        // A bottom turn: low on the face, the heading swinging from down the face to up it.
        if timed == nil && s.low && prevAng < config.bottomTurnAboveDeg && s.angDeg >= config.bottomTurnAboveDeg && sinceDown < 0.8 {
            timed = ("bottom_turn", 0, 0)
        }
        if var tm = timed {
            let m = moves[tm.move]!
            tm.t += dt
            // Each frame shows for half its phase's time; frames before `from` are skipped.
            var t = tm.t, i = tm.from
            while i < m.frames.count {
                let d = seconds(m.phases[i]) / 2
                if t < d { break }
                t -= d; i += 1
            }
            if i < m.frames.count {
                timed = tm
                frame = make(tm.move, i)
                return frame
            }
            timed = nil
        }
        // Plain riding: the drive frame while dropping down the face, otherwise trim and its breath.
        frame = s.angDeg < config.dropBelowDeg ? make("regather_drive", 0, free: true) : loop("trim", phase: "trim", free: true)
        return frame
    }

    /// A trick timed by the rules: swing from 0 to trSwing, then the regather to trDur.
    private mutating func trick(_ move: String, _ s: RideSnapshot) -> RiderFrame {
        let swinging = s.trT <= s.trSwing
        let p = swinging ? Double(s.trT) / Double(max(1, s.trSwing)) : Double(s.trT - s.trSwing) / Double(max(1, s.trDur - s.trSwing))
        if move == "held_wrap" {
            // The extension's swing: out of the whip, then the held wrap and its breath.
            if swinging {
                if p < 0.2 { return make(move, 0) }
                if p < 0.4 { return make(move, 1) }
                let held = loop(move, phase: "hold")            // the held wrap and its breath (frames 2 and 3)
                return make(move, 2 + held.index)
            }
            return keyed(move, key: 2, p)
        }
        return keyed(move, key: swinging ? 0 : 1, p)
    }

    /// A move timed as a whole by its phases (the wipeouts), at `progress` 0...1.
    private func phased(_ move: String, progress: Double) -> RiderFrame {
        let m = moves[move]!
        let w = m.phases.map(seconds)
        var t = progress * w.reduce(0, +), i = 0
        while i < w.count - 1 && t >= w[i] { t -= w[i]; i += 1 }
        return make(move, i)
    }
}

extension RiderAnimator.Config {
    /// From the bundled data: presentation timing and the rules' trick codes and counters.
    init(_ content: GameContent) {
        let free = content.surf.free
        var codes: [Int: String] = [:]
        for (name, t) in free.tricks { codes[t.code] = name == "turn" ? "snap" : name }
        self.init(timingMs: content.presentation.rider.timingMs, trickCodes: codes,
                  boostTicks: free.animations.boostMs * 60 / 1000,
                  floaterRideTicks: free.floater.rideTicks, floaterDropTicks: free.floater.dropTicks)
    }
}
