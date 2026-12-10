// The Free Surf lineup on the wave-catching rules (briefs/wave-catching-spec.md): sit and read the incoming swell,
// tap to commit (the surfer turns to shore) and keep tapping to paddle, hold to pop up. One record per wave goes from
// the horizon through the catch to the ride (`rideWave`). A fixed 60 Hz tick, no randomness beyond the seed, and no
// graphics or touches, so it is tested on Linux. The app draws it with SurfRide's takeoff frame.
import Foundation

/// Where the lineup is: the break's catch generator and its ride generator.
public struct LineupBreak {
    public let id: String
    public let kind: WaveKind
    /// The swell the catch generator scales (face height in feet of an average wave).
    public let swellFt: Double
    public let ride: BreakGenerator
    public let sectionTypes: [SectionType]
    public init(id: String, kind: WaveKind, swellFt: Double, ride: BreakGenerator, sectionTypes: [SectionType]) {
        self.id = id; self.kind = kind; self.swellFt = swellFt; self.ride = ride; self.sectionTypes = sectionTypes
    }
}

public struct CatchLineup {
    public enum Phase: Equatable { case watching, attempt, passing, standing, wiped, away }
    public enum Event: Equatable {
        case none
        /// Committing now would catch the next wave (the surfer leans forward; a light haptic).
        case ready
        case committed
        case stroke
        /// The face has the board (tail lifts; a 20 ms haptic).
        case caught
        /// Standing: the ride starts on `rideWave(target)` with this lateness (0 clean, 1 as late as possible).
        case popped(late: Double)
        case missed, early, overTheFalls
        /// Back to watching after a pass, a ride or a wipeout.
        case back
    }

    public let cfg: WaveCatchConfig
    public let place: LineupBreak
    public let stoke: Int
    /// Arcade (the Free Surf default): the surfer commits and paddles by themself; the player only holds to pop up.
    public let auto: Bool
    public private(set) var stream: SwellStream
    public private(set) var phase = Phase.watching
    /// Lineup clock, ms, on the 60 Hz tick.
    public private(set) var ms = 0
    public private(set) var tick = 0
    public private(set) var inPhaseMs = 0
    public private(set) var target: IncomingWave?
    public private(set) var live: LiveCatch?
    public private(set) var outcome: CatchOutcome?
    private var commitTick = 0
    private var wasReady = false
    private var holdingDown = false
    private var nextAutoTap = 0
    private var resumeSet = false
    /// Stoke's extra set waves, permille accumulated per ride.
    private var setBonus = 0

    /// Commit this far ahead of the arrival when nobody taps (arcade), ms.
    public static let autoCommitLeadMs = 1300
    /// Arcade paddling rate.
    public static let autoTapMs = 240

    public init(cfg: WaveCatchConfig, place: LineupBreak, seed: Int, stoke: Int = 0, auto: Bool = false) {
        self.cfg = cfg; self.place = place; self.stoke = stoke; self.auto = auto
        stream = SwellStream(cfg: cfg, kind: place.kind, swellFt: place.swellFt, seed: seed)
        _ = stream.next(after: 0)
    }

    private func msAt(_ t: Int) -> Int { Int(jsRound(Double(t) * 1000 / Double(cfg.tickHz))) }

    /// The wave a commit now would go for: the first one still far enough out to turn round for.
    public var candidate: IncomingWave? {
        stream.waves.first { $0.arriveMs - ms >= cfg.paddle.turnToShoreMs && $0.arriveMs - ms <= cfg.arrival.visibleMs }
    }
    /// Committing now lands in the good window (the cue, with no meter).
    public var ready: Bool {
        guard phase == .watching, let c = candidate else { return false }
        let lead = c.arriveMs - ms, w = cfg.arrival.readyWindowMs
        return lead >= w[0] && lead <= w[1]
    }
    /// Waves to draw: how far each has come (0 on the horizon, 1 at the surfer, more once past).
    public var visible: [(wave: IncomingWave, progress: Double)] {
        stream.waves.compactMap { w in
            let p = 1 - Double(w.arriveMs - ms) / Double(cfg.arrival.visibleMs)
            return p >= 0 && Double(w.arriveMs - ms) > -Double(cfg.arrival.passMs) * 1.5 ? (w, p) : nil
        }
    }
    /// Ms since the commit (the takeoff animation's clock).
    public var sinceCommitMs: Int { live?.t ?? 0 }

    // MARK: input

    /// A tap: from watching it commits to the candidate wave; while paddling it is a stroke.
    @discardableResult
    public mutating func tap() -> Event {
        switch phase {
        case .watching:
            return commit()
        case .attempt:
            guard var l = live, !l.caught else { return .none }
            l.tap(at: msAt(tick - commitTick) + 1)   // lands on the next tick
            live = l
            return .stroke
        default:
            return .none
        }
    }

    /// A finger held down: the pop-up hold (counts from the next tick; only once committed).
    public mutating func holdDown() {
        holdingDown = true
        guard phase == .attempt, var l = live else { return }
        l.hold(at: msAt(tick - commitTick) + 1)
        live = l
    }
    public mutating func holdUp() { holdingDown = false }

    private mutating func commit() -> Event {
        guard let c = candidate else { return .none }
        target = c
        commitTick = tick
        live = LiveCatch(cfg, wave: c.wave, arriveMs: c.arriveMs - ms, stoke: stoke)
        nextAutoTap = cfg.paddle.turnToShoreMs
        enter(.attempt)
        return .committed
    }

    // MARK: time

    /// One 60 Hz tick.
    public mutating func step() -> Event {
        tick += 1
        let before = ms
        ms = msAt(tick)
        inPhaseMs += ms - before
        _ = stream.next(after: ms)
        let K = stokeK(cfg, rank: stoke)
        switch phase {
        case .watching:
            if auto, let c = candidate, c.arriveMs - ms <= Self.autoCommitLeadMs { return commit() }
            let r = ready
            defer { wasReady = r }
            return r && !wasReady ? .ready : .none
        case .attempt:
            guard var l = live else { return .none }
            let since = msAt(tick - commitTick)
            if auto && !l.caught && since + 1 >= nextAutoTap { l.tap(at: since + 1); nextAutoTap += Self.autoTapMs }
            let wasCaught = l.caught
            let o = l.step()
            live = l
            guard let o else { return !wasCaught && l.caught ? .caught : .none }
            outcome = o
            switch o.result {
            case .popped: enter(.standing); return .popped(late: o.late ?? 0)
            case .missed: enter(.passing); return .missed
            case .early: enter(.passing); return .early
            case .falls: enter(.wiped); return .overTheFalls
            }
        case .passing:
            if inPhaseMs >= cfg.arrival.passMs { finish(); return .back }
            return .none
        case .wiped:
            if Double(inPhaseMs) >= Double(cfg.session.free.afterWipeMs) * K.recover { resume(); return .back }
            return .none
        case .standing, .away:
            return .none
        }
    }

    /// The ride is over (or the app moved on): back to the lineup after the recovery time. `setNext` brings a set wave
    /// (Free Surf every Nth streak wave).
    public mutating func rideEnded(wiped: Bool, setNext: Bool = false) {
        // Stoke brings extra set waves (owner 2026-12-09: Stoke is no longer a paddling stat). Ordinary set timing is
        // untouched, so a low-Stoke surfer still gets the stream's own sets.
        setBonus += stoke * (cfg.stoke.setBonusPermillePerRank ?? 0)
        var bonus = false
        if setBonus >= 1000 { setBonus -= 1000; bonus = true }
        resumeSet = setNext || bonus
        enter(.away)
        let K = stokeK(cfg, rank: stoke)
        let wait = Double(wiped ? cfg.session.free.afterWipeMs : cfg.session.free.afterRideMs) * K.recover
        // The lineup clock jumps over the ride; the next wave shows a moment after the surfer is back.
        ms += Int(wait)
        resume()
    }

    /// The takeoff cutscene (owner 2026-12-09): no lineup to play. The next wave in the stream is the one the surfer
    /// paddles into; the lineup clock moves to its arrival and the lineup waits for `rideEnded`, as after a pop-up.
    public mutating func takeNext() -> IncomingWave {
        let w = stream.waves[stream.next(after: ms)]
        if w.arriveMs > ms {
            tick = Int((Double(w.arriveMs) * Double(cfg.tickHz) / 1000).rounded(.up))
            ms = msAt(tick)
            _ = stream.next(after: ms)
        }
        target = w; live = nil; outcome = nil
        enter(.standing)
        return w
    }

    private mutating func resume() {
        stream.resume(at: ms, leadMs: max(cfg.arrival.readyWindowMs[1] + 600, cfg.arrival.visibleMs / 2), set: resumeSet)
        resumeSet = false
        finish()
    }

    private mutating func finish() {
        target = nil; live = nil
        enter(.watching)
        wasReady = false
    }

    private mutating func enter(_ p: Phase) { phase = p; inPhaseMs = 0 }

    // MARK: the ride record

    /// The catch height mapped linearly from the break's range onto a Career band (same maths as WaveDesign.waveHeight).
    public static func bandHeight(_ h0: Int, range H: [Int], band b: [Int]) -> Int {
        let lo = clampi(b[0], H[0], H[1]), hi = clampi(max(b[0], b[1]), lo, H[1])
        let t = clampi(h0, H[0], H[1]) - H[0]
        return clampi((lo + idiv(t * (hi - lo), max(1, H[1] - H[0])) + 50) / 100 * 100, lo, hi)
    }

    /// The ride record for an incoming wave: its seed picks the sections; its face height (clamped to the break's
    /// range) is the ride's wave height. Peel follows the catch record's peel factor.
    /// `heightBand` [lo, hi] mm (a Career stop's waveMm): the break's size range maps onto the band (see
    /// WaveDesign.waveHeight), with or without composed waves.
    public func rideWave(_ w: IncomingWave, design: WaveDesignConfig? = nil, plan: WavePlan? = nil, heightBand: [Int]? = nil) -> Wave {
        let G = place.ride
        var h = min(G.heightMm[1], max(G.heightMm[0], Int((w.wave.ft * 304.8 / 100).rounded()) * 100))
        // Wave design (workstream 02): the ride is composed from readable sections for the director's tier and Newport
        // condition. Same seed, same catch record: the same wave.
        if let D = design, let p = plan {
            return WaveDesign.compose(D, seed: w.rideSeed, heightMm: h, tier: p.tier, condition: p.condition,
                                      peelPermille: Int((w.wave.peel * 1000).rounded()), closeout: w.wave.closeout, heightBand: heightBand)
        }
        if let b = heightBand, b.count >= 2 { h = CatchLineup.bandHeight(h, range: G.heightMm, band: b) }
        let base = WaveGen.generate(breakId: place.id, gen: G, sectionTypes: place.sectionTypes, seed: w.rideSeed, heightMm: h)
        var src = base.sections
        if w.wave.closeout, src.count > 2 {
            // A closeout: one section to make the drop, then it shuts down.
            let first = src[0], co = src[src.count - 1]
            src = [first, WaveSection(type: co.type, startMm: first.lengthMm, lengthMm: co.lengthMm, peelMmps: co.peelMmps, pace: co.pace,
                                      barrelMm: co.barrelMm, sweetMm: co.sweetMm.map { $0 - co.startMm + first.lengthMm })]
        }
        let sections = src.map { s in
            WaveSection(type: s.type, startMm: s.startMm, lengthMm: s.lengthMm,
                        peelMmps: s.type == "closeout" ? s.peelMmps : Int((Double(s.peelMmps) * w.wave.peel / 100).rounded()) * 100,
                        pace: s.pace, barrelMm: s.barrelMm, sweetMm: s.sweetMm)
        }
        return Wave(breakId: base.breakId, heightMm: base.heightMm, lengthMm: sections.last.map { $0.startMm + $0.lengthMm } ?? base.lengthMm, startSurferMm: base.startSurferMm,
                    startFoamMm: base.startFoamMm, sections: sections, seed: base.seed)
    }
}
