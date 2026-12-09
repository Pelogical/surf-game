// Which rider drawing to show, from the ride's state and events. Presentation only: it reads the rules and never
// writes them. Moves and their frames come from the sprite manifest; the swing, regather and boost of a trick are
// timed by the rules' own counters, everything else by `RiderLook.timingMs` in data/presentation.json.
//
// Two layers. The first picks the drawing the ride calls for (a trick's frame, a steering drawing, the bottom turn...).
// The second shows it smoothly: a change the manifest does not make smooth (see `Transitions`) goes through the shortest
// chain of drawings that is, and no drawing shows for fewer than `minTicks`. No SpriteKit here, so it is tested on its own.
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
    /// In the barrel: ticks covered, and how far off the sweet line (+ high, - low) in band halves.
    var tubeT = 0
    var tubeOffset = 0.0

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
        tubeT = st.tubeT
        tubeOffset = Double(st.h - sim.tubeSweet) / Double(max(1, sim.tubeBandHalf(st.tubeT)))
    }
}

struct RiderFrame: Equatable {
    let move: String
    let index: Int              // into the move's frames
    let column: String
    let kind: String            // key, inbetween, breathe
    let freeRide: Bool          // plain riding: trim, the steering drawings or the drop
}

/// Which changes of drawing are smooth (the camera pull-in brief, 6.3): next to each other in a move; an in-between
/// `X__Y` and `X` or `Y`; into a move's bridge and from it into its first key; into the first frame of a wipeout; from
/// the last frame of a move into trim or steering. Anything else goes the shortest smooth way round.
struct Transitions {
    private let columns: [String]
    private let index: [String: Int]
    private var edges: [Int: Set<Int>] = [:]
    /// bridge column -> the first key it leads into, and back
    private let bridgeTo: [Int: Int], bridgeInto: [Int: Int]
    /// Drawings never passed through on the way to something else (shown only when asked for).
    private let detour: Set<Int>
    private var cache: [Int: [Int: [Int]]] = [:]

    static let steering: Set<String> = ["trim", "steer_up", "steer_down", "trim__steer_up", "trim__steer_down", "steer_up__breathe", "steer_down__breathe"]

    init(manifest: SpriteManifest) {
        columns = manifest.columns
        var ix: [String: Int] = [:]
        for (i, c) in columns.enumerated() { ix[c] = i }
        index = ix
        var e: [Int: Set<Int>] = [:]
        func link(_ a: String, _ b: String) { if let i = ix[a], let j = ix[b], i != j { e[i, default: []].insert(j) } }
        var away = Set<Int>()
        for (id, m) in manifest.moves {
            for i in 0..<(m.frames.count - 1) { link(m.frames[i], m.frames[i + 1]); link(m.frames[i + 1], m.frames[i]) }
            if id.hasPrefix("wipeout") || id.hasPrefix("lineup") || id == "air_spin" || id == "takeoff" {
                for f in m.frames { if let i = ix[f] { away.insert(i) } }
            }
            // A wipeout starts from anything.
            if id.hasPrefix("wipeout"), let first = m.frames.first { for c in columns { link(c, first) } }
        }
        for c in columns {
            let p = c.components(separatedBy: "__")
            if p.count == 2 { link(c, p[0]); link(p[0], c); link(c, p[1]); link(p[1], c) }
        }
        for a in Set(manifest.moves.values.compactMap { $0.frames.last }) { for b in Self.steering { link(a, b) } }
        // Steering and trim are where everything settles: never detours.
        for c in Self.steering { if let i = ix[c] { away.remove(i) } }
        detour = away
        edges = e
        var to: [Int: Int] = [:], into: [Int: Int] = [:]
        for (key, b) in manifest.bridges ?? [:] { if let i = ix[b], let j = ix[key] { to[i] = j; into[j] = i } }
        bridgeTo = to; bridgeInto = into
    }

    /// The first key a bridge leads into; nil for any other drawing.
    func bridgeTarget(_ c: String) -> String? { index[c].flatMap { bridgeTo[$0] }.map { columns[$0] } }

    /// The chain of drawings from `a` to `b`, both included; nil if there is none.
    mutating func path(_ a: String, _ b: String) -> [String]? {
        guard let i = index[a], let j = index[b] else { return nil }
        if i == j { return [a] }
        if let p = cache[i]?[j] { return p.map { columns[$0] } }
        // Breadth first. A bridge is entered from anything, but only on its way into its own first key.
        var prev: [Int: Int] = [i: -1], queue = [i], k = 0
        while k < queue.count, prev[j] == nil {
            let x = queue[k]; k += 1
            var next = edges[x] ?? []
            if let br = bridgeInto[j] { next.insert(br) }
            for y in next where prev[y] == nil {
                if y != j && detour.contains(y) { continue }
                // A bridge reached only by "entered from anything" must lead into the target.
                if let t = bridgeTo[y], t != j, !(edges[x]?.contains(y) ?? false) { continue }
                prev[y] = x
                queue.append(y)
            }
        }
        guard prev[j] != nil else { return nil }
        var p = [j]
        while let q = prev[p[0]], q >= 0 { p.insert(q, at: 0) }
        cache[i, default: [:]][j] = p
        return p.map { columns[$0] }
    }
}

struct RiderAnimator {
    struct Config {
        var timingMs: [String: Int]
        var trickCodes: [Int: String]           // rules trick code -> move
        var boostTicks: Int
        var floaterRideTicks: Int, floaterDropTicks: Int
        var dropBelowDeg = -30.0
        /// Steering bands (brief 5.1): enter and leave, degrees of heading.
        var steerDownEnterDeg = -14.0, steerDownLeaveDeg = -8.0, steerUpEnterDeg = 16.0, steerUpLeaveDeg = 10.0
        /// Bottom turn (brief 5.2).
        var bottomLeanBelowDeg = -10.0, bottomNeutralDeg = 10.0, bottomHoldTicks = 6, bottomLeanMemory = 0.3
        /// No drawing shows for fewer ticks than this; a steering in-between shows for `steerInbetweenTicks`.
        var minTicks = 3, steerInbetweenTicks = 4
        /// Barrel camera (sprint A): the high and low drawings, entered past `tubeLineEnter` band halves off the sweet
        /// line and left inside `tubeLineLeave`.
        var tubeLineEnter = 0.45, tubeLineLeave = 0.25
    }

    let moves: [String: SpriteManifest.Move]
    let config: Config
    private var transitions: Transitions
    /// On screen, and how long it has been.
    private(set) var frame: RiderFrame
    private var shownT = 0.0
    /// What the ride calls for this tick (the screen may still be on its way there).
    private(set) var wanted: RiderFrame

    /// A move played by the clock: (move, first frame, time into it in seconds).
    private var timed: (move: String, from: Int, t: Double)?
    private var lastTrick: String?
    private var wasMode = Mode.ride
    private var wasTube = false
    private var prevDrive = 0
    private var loopT = 0.0                     // clock for held loops (trim, steer, tube, drag)
    private var loopKey = "", usedLoop = false
    /// Steering band: -1 down, 0 trim, 1 up.
    private var band = 0
    /// Bottom turn: leaning in, or holding the crouch (ticks held).
    private enum Bottom: Equatable { case lean, hold(Int) }
    private var bottom: Bottom?
    private var sinceLean = 99.0
    /// Seconds since the ride ended (the finish plays by this clock).
    private var endT = 0.0
    /// The barrel camera is up (set by the scene each frame): the rider is drawn from behind.
    var barrelView = false
    /// Barrel line: -1 low, 0 the hold, 1 high.
    private var tubeLine = 0
    /// Why the rider fell in the barrel (the rules' tube_fall reason), once they have.
    private(set) var tubeFall: String?

    init(manifest: SpriteManifest, config: Config) {
        moves = manifest.moves
        self.config = config
        transitions = Transitions(manifest: manifest)
        frame = RiderFrame(move: "trim", index: 0, column: "trim", kind: "key", freeRide: true)
        wanted = frame
    }

    /// The ride starts already up and riding: show the end of the takeoff (lunge, then the drive). From the lineup the
    /// whole takeoff plays, prone first (`from: 0`), while the camera moves into the riding view.
    mutating func startRide(popUp: Bool, from: Int = 2) {
        timed = popUp ? ("takeoff", from, 0) : nil
        lastTrick = nil
        wasMode = .ride
        wasTube = false
        prevDrive = 0
        loopT = 0
        band = 0
        bottom = nil
        endT = 0
        tubeLine = 0
        tubeFall = nil
        barrelView = false
        frame = popUp ? make("takeoff", from) : make("trim", 0, free: true)
        wanted = frame
        shownT = 0
    }

    private func seconds(_ phase: String) -> Double { Double(config.timingMs[phase] ?? 300) / 1000 }

    private func make(_ move: String, _ i: Int, free: Bool = false) -> RiderFrame {
        let m = moves[move]!
        let k = min(max(0, i), m.frames.count - 1)
        return RiderFrame(move: move, index: k, column: m.frames[k], kind: m.kinds[k], freeRide: free)
    }

    /// Key `key` of a move (0-based key number), its in-between once `p` passes the half.
    private func keyed(_ move: String, key: Int, _ p: Double) -> RiderFrame { make(move, 2 * key + (p >= 0.5 ? 1 : 0)) }

    /// A held key and its breathing drawing, alternating; `at` is the key's frame in the move.
    private mutating func loop(_ move: String, at: Int = 0, phase: String, free: Bool = false) -> RiderFrame {
        let key = "\(move):\(at)"
        usedLoop = true
        if loopKey != key { loopKey = key; loopT = 0 }     // a held pose starts on its key
        let step = seconds(phase) / 2
        return make(move, at + Int(loopT / step) % 2, free: free)
    }

    /// One frame: what the ride calls for, shown smoothly. `wipeProgress` is 0...1 through the wipeout once the ride
    /// has ended in one.
    mutating func update(_ s: RideSnapshot, events: [FreeEvent], dt: Double, wipeProgress: Double? = nil) -> RiderFrame {
        loopT += dt
        usedLoop = false
        for e in events where e.type == "tube_fall" { tubeFall = e.text }
        wanted = choose(s, events: events, dt: dt, wipeProgress: wipeProgress)
        wasMode = s.mode; prevDrive = s.driveT; wasTube = s.inTube
        if !usedLoop { loopKey = "" }              // a held pose no longer asked for starts on its key next time
        show(wanted, dt: dt)
        return frame
    }

    /// Moves the screen toward `w`: straight there when that change is smooth, else one step along the smooth chain.
    /// Every drawing stays at least `minTicks` (a steering in-between `steerInbetweenTicks`).
    /// `shownT` is how long the drawing on screen has already been shown, this tick not counted.
    private mutating func show(_ w: RiderFrame, dt: Double) {
        if w.column == frame.column { frame = w; shownT += dt; return }
        let steerIB = frame.column == "trim__steer_up" || frame.column == "trim__steer_down"
        guard shownT >= Double(steerIB ? config.steerInbetweenTicks : config.minTicks) / 60 - 1e-6 else { shownT += dt; return }
        shownT = dt
        // A bridge always goes on into its own key, even if the ride has moved on (a wipeout too: it waits 3 ticks).
        if let key = transitions.bridgeTarget(frame.column) { frame = located(key, w); return }
        guard let p = transitions.path(frame.column, w.column), p.count > 2 else { frame = w; return }
        frame = located(p[1], w)
    }

    /// A drawing shown on the way to `w`, named by the first move that has it.
    private func located(_ column: String, _ w: RiderFrame) -> RiderFrame {
        if column == w.column { return w }
        return moves.lazy.compactMap { id, m in
            m.frames.firstIndex(of: column).map { RiderFrame(move: id, index: $0, column: column, kind: m.kinds[$0], freeRide: false) }
        }.first ?? RiderFrame(move: w.move, index: w.index, column: column, kind: "inbetween", freeRide: false)
    }

    private mutating func choose(_ s: RideSnapshot, events: [FreeEvent], dt: Double, wipeProgress: Double?) -> RiderFrame {
        if s.mode == .done {
            endT += dt
            switch s.outcome {
            case "fall_lip": return phased("wipeout_over_top", progress: wipeProgress ?? 0)
            case "fall_tube" where wipeProgress == nil:
                // The barrel's own fall first (sprint A), seen from behind; the white-water wipeout follows.
                let m = "wipeout_tube_" + (tubeFall ?? "foam")
                return make(moves[m] == nil ? "wipeout_tube_foam" : m, endT < seconds("fall") ? 0 : 1)
            case "foam", "fall_tube": return phased("wipeout_whitewater", progress: wipeProgress ?? 0)
            case "completed":
                // The finish by the clock (brief 5.6), then hold the claim.
                let m = moves["finish"]!
                var t = endT, i = 0
                while i < 2 && t >= seconds(m.phases[i]) / 2 { t -= seconds(m.phases[i]) / 2; i += 1 }
                return make("finish", i)
            case "closeout": return make("regather_drive", 0)
            default: return make("trim", 0, free: true)
            }
        }

        for e in events {
            switch e.type {
            // Pumping is going back and forth: the rules mark each linked change of direction with "flow".
            case "flow" where s.mode == .ride && timed == nil && s.floatT == 0 && !s.inTube && !s.dragging: timed = ("pump", 0, 0)
            case "pump_stroke" where e.values["on"] == 1 && s.mode == .ride && timed == nil && s.floatT == 0 && !s.inTube && !s.dragging: timed = ("pump", 0, 0)
            case "air_landed": timed = ("air", 4, 0)
            default: break
            }
        }

        switch s.mode {
        case .move:
            timed = nil; bottom = nil
            let base = config.trickCodes[s.trKind] ?? "snap"
            let move = base == "snap" && s.trExt != 0 ? "held_wrap" : base
            lastTrick = move
            return trick(move, s)
        case .air:
            // No spins yet (brief 5.4): the rules count st.rot in tenths of a degree, not the units the brief expected.
            timed = nil; bottom = nil
            lastTrick = nil
            let p = Double(s.airT) / Double(max(1, s.airTicks))
            return p < 0.3 ? keyed("air", key: 0, p / 0.3) : make("air", p < 0.85 ? 2 : 3)
        default: break
        }

        // Riding. A trick that just ended drives off (the rules' boost), or eases back into trim.
        if (wasMode == .move || prevDrive > 0), let t = lastTrick, s.driveT == 0 {
            timed = (t, moves[t]!.frames.count - 1, 0)
            lastTrick = nil
        }
        if s.floatT > 0 {
            timed = nil; bottom = nil
            let ride = Double(config.floaterRideTicks), f = Double(s.floatT)
            if f <= ride * 0.4 { return keyed("floater", key: 0, f / (ride * 0.4)) }
            if f <= ride { return keyed("floater", key: 1, (f - ride * 0.4) / (ride * 0.6)) }
            return keyed("floater", key: 2, (f - ride) / Double(max(1, config.floaterDropTicks)))
        }
        if s.driveT > 0, let t = lastTrick {
            bottom = nil
            let p = 1 - Double(s.driveT) / Double(max(1, config.boostTicks))
            return keyed(t, key: moves[t]!.frames.count / 2 - 1, p)
        }
        if s.inTube {
            timed = nil; bottom = nil
            // Seen from behind (sprint A): into the crouch, then the hold, leaning high or low off the sweet line.
            if s.tubeT < Int(seconds("regather") * 60) { return make("tube_cam", s.tubeT < Int(seconds("regather") * 30) ? 0 : 1) }
            switch tubeLine {
            case 1 where s.tubeOffset < config.tubeLineLeave: tubeLine = 0
            case -1 where s.tubeOffset > -config.tubeLineLeave: tubeLine = 0
            default: break
            }
            if tubeLine == 0 { tubeLine = s.tubeOffset > config.tubeLineEnter ? 1 : s.tubeOffset < -config.tubeLineEnter ? -1 : 0 }
            if tubeLine == 1 { return loop("tube_cam_high", phase: "hold") }
            if tubeLine == -1 { return loop("tube_cam_low", phase: "hold") }
            return loop("tube_cam", at: 2, phase: "hold")
        }
        // Out of the barrel: standing tall out of the spit while the camera is still behind, then off into trim.
        if barrelView { timed = nil; bottom = nil; tubeLine = 0; return make("tube_cam_exit", 0) }
        if wasTube || (frame.column == "tubecam_exit" && timed == nil) { timed = ("tube_cam_exit", 1, 0) }
        if s.dragging { timed = nil; bottom = nil; return loop("hand_drag", phase: "hold") }

        // The bottom turn as a state (brief 5.2): lean in while dropping low, hold the crouch round the bottom, and
        // drive off into the rest of the move once the crouch has been held and the rider leaves the low zone.
        sinceLean += dt
        if s.low {
            if s.angDeg < config.bottomLeanBelowDeg {
                bottom = .lean; sinceLean = 0; timed = nil
                return make("bottom_turn", 0)
            }
            if let b = bottom, !(abs(s.angDeg) < config.bottomNeutralDeg && sinceLean > config.bottomLeanMemory) {
                if case .hold(let n) = b { bottom = .hold(n + 1) } else { bottom = .hold(1) }
                timed = nil
                return make("bottom_turn", 2)
            }
            bottom = nil
        } else if let b = bottom {
            bottom = nil
            if case .hold(let n) = b, n >= config.bottomHoldTicks { timed = ("bottom_turn", 3, 0) }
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
                return make(tm.move, i)
            }
            timed = nil
        }

        // Plain riding (brief 5.1): the drop, then the steering bands with their hysteresis, otherwise trim.
        switch band {
        case -1 where s.angDeg > config.steerDownLeaveDeg: band = 0
        case 1 where s.angDeg < config.steerUpLeaveDeg: band = 0
        default: break
        }
        if band == 0 { band = s.angDeg <= config.steerDownEnterDeg ? -1 : s.angDeg >= config.steerUpEnterDeg ? 1 : 0 }
        if s.angDeg < config.dropBelowDeg { return make("regather_drive", 0, free: true) }
        if band == -1 { return loop("steer", at: 2, phase: "trim", free: true) }
        if band == 1 { return loop("steer", at: 0, phase: "trim", free: true) }
        return loop("trim", phase: "trim", free: true)
    }

    /// A trick timed by the rules: swing from 0 to trSwing, then the regather to trDur.
    private mutating func trick(_ move: String, _ s: RideSnapshot) -> RiderFrame {
        let swinging = s.trT <= s.trSwing
        let p = swinging ? Double(s.trT) / Double(max(1, s.trSwing)) : Double(s.trT - s.trSwing) / Double(max(1, s.trDur - s.trSwing))
        if move == "held_wrap" {
            // The extension's swing: out of the whip, then the held wrap and its breath (frames 2 and 3).
            if swinging {
                if p < 0.2 { return make(move, 0) }
                if p < 0.4 { return make(move, 1) }
                return loop(move, at: 2, phase: "hold")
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
