// Wave selection, paddling and takeoff (data/wave_catching.json, briefs/wave-catching-spec.md).
// Line-by-line port of tools/wave-catching/sim.mjs. tests/fixtures/wave-catching/ is the cross-language contract:
// a change to these rules regenerates the fixtures (node tools/wave-catching/make-fixtures.mjs) in the same commit.
// Unlike the ride sim this layer uses doubles (as the reference does); every outcome it reports is tick-aligned ms.
import Foundation

// MARK: - Config (field names match the JSON)

public struct WaveCatchConfig: Codable, Equatable {
    public struct Arrival: Codable, Equatable {
        public let visibleMs: Int
        public let readyWindowMs: [Int]
        public let gapMs: [String: [Int]]
        public let setGapPermille: Int
        public let passMs: Int
    }
    public struct Generator: Codable, Equatable {
        public let sizePermille: [Int]
        public let setSizePermille: Int
        public let steepPermille: [Int]
        public let reachPermille: [Int]
        public let taperPermille: [Int]
        public let peelPermille: [Int]
        public let rideMs: [Int]
        public let closeoutPermille: Int
        public let setEvery: [Int]
    }
    public struct SetBoost: Codable, Equatable { public let steep, reach, ride: Int }
    public struct Generators: Codable, Equatable {
        public let point, reef, beach: Generator
        public let setBoostPermille: SetBoost
        public let streakSetEvery: Int
        public func kind(_ k: WaveKind) -> Generator {
            switch k { case .point: return point; case .reef: return reef; case .beach: return beach }
        }
    }
    public struct Paddle: Codable, Equatable { public let strokeGainPermille, dragPermillePerSec, vmaxPermille, turnToShoreMs, strokeAnimMs: Int }
    public struct Catch: Codable, Equatable {
        public let faceMs, assistPermille, catchAtPermille, pickupPermille, pickupPowerExpPermille: Int
        public let earlyHoldGraceMs, holdToPopMs, lateMs, hollowFallsAtPermille, popAnimMs: Int
    }
    public struct Stoke: Codable, Equatable {
        public let strokePermillePerRank, vmaxPermillePerRank, assistPermillePerRank, latePermillePerRank, recoverPermillePerRank: Int
        /// Extra set waves per rank (permille of a wave per ride): rank 10 at 25 brings one extra set every 4 waves.
        public let setBonusPermillePerRank: Int?
    }
    public struct Session: Codable, Equatable {
        public struct Free: Codable, Equatable { public let afterRideMs, afterWipeMs: Int; public let streakMultPermille: [Int]; public let wipeResetsStreak: Bool }
        public struct Heat: Codable, Equatable { public let lengthMs, countBest, afterRideMs, afterWipeMs: Int }
        public let free: Free
        public let heat: Heat
    }
    public struct CameraKey: Codable, Equatable {
        public let fovDeg: Int?
        public let blendMs: Int?
        public let posMm: [Int]?
        public let lookMm: [Int]?
        public let arcUpMm: Int?
        public let arcShoreMm: Int?
    }
    public struct Cameras: Codable, Equatable {
        public let A, B, C: CameraKey
        /// The takeoff cutscene's shot: from the beach, a little wider than the riding camera. Offsets are mm from the
        /// surfer at a 6 ft wave and scale with the riding camera's size factor.
        public let beach: CameraKey?
    }
    /// The takeoff cutscene that starts every wave (owner 2026-12-09): paddle in, the wave lifts the board, pop-up and
    /// drop, then the camera blends into the riding camera. Not interactive. Times in ms; face places in permille of the
    /// face (0 lip, 1000 trough).
    public struct Cutscene: Codable, Equatable {
        public let paddleMs, liftMs, popMs, blendMs, strokeMs: Int
        public let liftSPermille, dropSPermille: Int
        /// A tap skips to the hand-off once this much has played.
        public let skipAfterMs: Int
        /// Where the peak sits relative to the surfer for the drop, permille of the pitching lip's length (negative:
        /// the surfer is that far ahead of where the lip lands). Default -600; the data uses -200 so the lip is pitching over the drop.
        public let peakPhasePermille: Int?
        /// Consecutive rides start this far in (a shorter paddle); the first wave of a session plays it whole.
        public let repeatStartMs: Int?
    }

    public struct BreakCatch: Codable, Equatable { public let kind: WaveKind; public let swellFtPermille: Int }
    public let version: Int
    public let tickHz: Int
    /// Catch generator and swell per playable break, by break id.
    public let breaks: [String: BreakCatch]?
    public let arrival: Arrival
    public let generator: Generators
    public let paddle: Paddle
    public let `catch`: Catch
    public let stoke: Stoke
    public let session: Session
    public let camera: Cameras
    public let cutscene: Cutscene?

    public static func load(_ url: URL) throws -> WaveCatchConfig {
        try JSONDecoder().decode(WaveCatchConfig.self, from: Data(contentsOf: url))
    }
}

@inline(__always) func pm(_ v: Int) -> Double { Double(v) / 1000 }

/// JavaScript Math.round: halves round toward +infinity.
@inline(__always) func jsRound(_ x: Double) -> Double { (x + 0.5).rounded(.down) }

// MARK: - Wave record

public enum WaveKind: String, Codable, CaseIterable { case point, reef, beach }

/// One generated wave. The incoming swell, selection, catch, takeoff and the ride all read this one record.
public struct CatchWave: Codable, Equatable {
    public var kind: WaveKind
    public var set: Bool
    public var ft: Double
    public var steep: Double
    public var reach: Double
    public var taper: Double
    public var peel: Double
    public var rideMs: Int
    public var closeout: Bool
    /// How hard the face pulls a paddling surfer in (bigger and steeper pulls harder).
    public var power: Double
    /// steep * reach: how far the lip throws. Drives late-takeoff falls and barrel chances.
    public var hollow: Double

    public init(kind: WaveKind, set: Bool, ft: Double, steep: Double, reach: Double, taper: Double, peel: Double,
                rideMs: Int, closeout: Bool, power: Double, hollow: Double) {
        self.kind = kind; self.set = set; self.ft = ft; self.steep = steep; self.reach = reach; self.taper = taper
        self.peel = peel; self.rideMs = rideMs; self.closeout = closeout; self.power = power; self.hollow = hollow
    }
}

/// The reference sim's Lehmer generator (rngFrom in sim.mjs), so generated waves match JavaScript seed for seed.
public struct CatchRng {
    var s: Int64
    public init(seed: Int) { let u = Int64(UInt32(truncatingIfNeeded: seed)); s = u == 0 ? 1 : u }
    public mutating func next() -> Double { s = (s &* 16807) % 2147483647; return Double(s) / 2147483647 }
    /// P(R2(rng, r)) in sim.mjs: drawn in permille, then scaled, in that order (the float rounding is part of the contract).
    mutating func range(_ r: [Int]) -> Double { let a = Double(r[0]), b = Double(r[1]); return (a + (b - a) * next()) / 1000 }
    mutating func rangeInt(_ r: [Int]) -> Double { let a = Double(r[0]), b = Double(r[1]); return a + (b - a) * next() }
}

public struct StokeK: Equatable { public let stroke, vmax, assist, late, recover: Double }

public func stokeK(_ cfg: WaveCatchConfig, rank: Int) -> StokeK {
    let s = cfg.stoke, r = Double(rank)
    return StokeK(stroke: 1 + pm(s.strokePermillePerRank) * r, vmax: 1 + pm(s.vmaxPermillePerRank) * r,
                  assist: 1 + pm(s.assistPermillePerRank) * r, late: 1 + pm(s.latePermillePerRank) * r,
                  recover: 1 + pm(s.recoverPermillePerRank) * r)
}

/// genWave in sim.mjs. The draw order is part of the contract.
public func generateCatchWave(_ cfg: WaveCatchConfig, kind: WaveKind, swellFt: Double, rng: inout CatchRng, set: Bool = false) -> CatchWave {
    let g = cfg.generator.kind(kind), b = cfg.generator.setBoostPermille
    let size = rng.range(g.sizePermille)
    let setMul = set ? pm(g.setSizePermille) * (1 + 0.12 * rng.next()) : 1
    let ft = jsRound(swellFt * size * setMul * 2) / 2
    let steep = rng.range(g.steepPermille) * (set ? pm(b.steep) : 1)
    let reach = rng.range(g.reachPermille) * (set ? pm(b.reach) : 1)
    var taper = rng.range(g.taperPermille)
    let peel = rng.range(g.peelPermille)
    var rideMs = Int(jsRound(rng.rangeInt(g.rideMs) * (set ? pm(b.ride) : 1)))
    let closeout = rng.next() < pm(g.closeoutPermille)
    if closeout { taper = min(taper, 0.35); rideMs = min(rideMs, 6000) }
    let power = steep * pow(ft / swellFt, 0.35)
    return CatchWave(kind: kind, set: set, ft: ft, steep: steep, reach: reach, taper: taper, peel: peel, rideMs: rideMs,
                     closeout: closeout, power: power, hollow: steep * reach)
}

// MARK: - Attempt

/// What the player did, in ms counted from the commit (the turn toward shore).
public struct CatchTimeline: Equatable {
    /// When the face reaches the surfer.
    public var arriveMs: Int
    /// Paddle taps. Taps before the board has turned to shore, and taps once caught, do nothing.
    public var taps: [Int]
    /// Absolute ms the pop-up hold starts, if the player has held.
    public var holdMs: Int?
    /// For bots: hold this long after the catch (used when holdMs is nil). Default 250.
    public var popDelayMs: Int?

    public init(arriveMs: Int, taps: [Int], holdMs: Int? = nil, popDelayMs: Int? = nil) {
        self.arriveMs = arriveMs; self.taps = taps; self.holdMs = holdMs; self.popDelayMs = popDelayMs
    }

    /// steadyTimeline in sim.mjs.
    public static func steady(_ cfg: WaveCatchConfig, arriveMs: Int, tapHz: Double = 0, popDelayMs: Int = 250, maxTaps: Int = 40) -> CatchTimeline {
        var taps: [Int] = []
        if tapHz > 0 { for i in 0..<maxTaps { taps.append(Int(jsRound(Double(cfg.paddle.turnToShoreMs) + Double(i) * 1000 / tapHz))) } }
        return CatchTimeline(arriveMs: arriveMs, taps: taps, holdMs: nil, popDelayMs: popDelayMs)
    }
}

public struct CatchOutcome: Equatable {
    public enum Result: String { case popped, missed, falls, early }
    public let result: Result
    public let taps: Int
    public let catchMs: Int?
    public let popMs: Int?
    /// Commit to standing (popped), or when the attempt ended.
    public let ms: Int
    /// 0 = popped the moment the wave had the board, 1 = as late as possible.
    public let late: Double?
}

/// attempt in sim.mjs: a pure function of (wave record, input timeline, Stoke rank) on a fixed 60 Hz tick.
public func attemptCatch(_ cfg: WaveCatchConfig, wave w: CatchWave, timeline tl: CatchTimeline, stoke: Int = 0) -> CatchOutcome {
    var lc = LiveCatch(cfg, wave: w, arriveMs: tl.arriveMs, stoke: stoke, autoPopDelayMs: tl.popDelayMs ?? 250)
    for ms in tl.taps { lc.tap(at: ms) }
    if let h = tl.holdMs { lc.hold(at: h) }
    for _ in 1...(cfg.tickHz * 20) { if let o = lc.step() { return o } }
    return CatchOutcome(result: .missed, taps: lc.used, catchMs: nil, popMs: nil, ms: lc.t, late: nil)
}

/// The same catch rules, one 60 Hz tick at a time, for the game: taps and the hold arrive as they happen (ms counted
/// from the commit, the turn toward shore). attemptCatch drives this too, so the live catch matches the fixtures.
public struct LiveCatch {
    public let cfg: WaveCatchConfig
    public let wave: CatchWave
    public let arriveMs: Int
    let K: StokeK, dt: Double, vmax: Double, gain: Double, drag: Double, pickup: Double, lateMs: Double
    /// Bots: pop this long after the catch when nobody holds (nil = wait for the hold).
    let autoPopDelayMs: Int?
    private var taps: [Int] = []
    private var ti = 0
    public private(set) var holdMs: Int? = nil
    public private(set) var tick = 0, t = 0, used = 0
    /// Board speed (fraction of what catches) and how much face is left to catch it on.
    public private(set) var v = 0.0, f = 1.0
    public private(set) var caughtMs: Int? = nil
    public private(set) var outcome: CatchOutcome? = nil

    public init(_ cfg: WaveCatchConfig, wave: CatchWave, arriveMs: Int, stoke: Int = 0, autoPopDelayMs: Int? = nil) {
        self.cfg = cfg; self.wave = wave; self.arriveMs = arriveMs; self.autoPopDelayMs = autoPopDelayMs
        K = stokeK(cfg, rank: stoke); dt = 1000 / Double(cfg.tickHz)
        let pd = cfg.paddle, ct = cfg.catch
        vmax = pm(pd.vmaxPermille) * K.vmax; gain = pm(pd.strokeGainPermille) * K.stroke; drag = pm(pd.dragPermillePerSec)
        pickup = pm(ct.pickupPermille) * pow(max(0.5, wave.power), -pm(ct.pickupPowerExpPermille))
        lateMs = Double(ct.lateMs) * K.late / max(0.8, wave.hollow)
    }

    /// A paddle stroke at `ms` (taps must come in time order).
    public mutating func tap(at ms: Int) { taps.append(ms) }
    /// The pop-up hold starts at `ms` (the first hold counts).
    public mutating func hold(at ms: Int) { if holdMs == nil { holdMs = ms } }
    public var caught: Bool { caughtMs != nil }

    /// One tick. Returns the outcome on the tick the attempt ends.
    public mutating func step() -> CatchOutcome? {
        if outcome != nil { return nil }
        let pd = cfg.paddle, ct = cfg.catch
        tick += 1
        t = Int(jsRound(Double(tick) * dt))
        if caughtMs == nil {
            while ti < taps.count && taps[ti] <= t {
                if taps[ti] >= pd.turnToShoreMs { v += gain * max(0.1, 1 - v / vmax); used += 1 }
                ti += 1
            }
            v -= drag * v * dt / 1000
            if t >= arriveMs {
                // The face only picks the board up once it is moving fast enough (weaker waves need more paddle
                // speed); then its slope accelerates the board, more the higher up the face.
                if v >= pickup { v += pm(ct.assistPermille) * K.assist * wave.power * (1 - f) * dt / 1000 }
                if v >= pm(ct.catchAtPermille) && f > 0.05 { caughtMs = t }
                else {
                    f -= (1 - min(0.98, v)) * dt / Double(ct.faceMs)
                    if f <= 0 { return end(CatchOutcome(result: .missed, taps: used, catchMs: nil, popMs: nil, ms: t, late: nil)) }
                }
                if caughtMs == nil, let h = holdMs, Double(h) <= Double(t) - Double(ct.earlyHoldGraceMs) * K.late {
                    // Stood up before the wave had the board: it rolls through.
                    return end(CatchOutcome(result: .early, taps: used, catchMs: nil, popMs: nil, ms: t, late: nil))
                }
            }
        } else if let caught = caughtMs {
            let since = t - caught
            var popAt: Int? = nil
            if let h = holdMs { popAt = h <= caught ? caught : h + ct.holdToPopMs }
            else if let d = autoPopDelayMs { popAt = caught + d + ct.holdToPopMs }
            if let p = popAt, t >= p {
                return end(CatchOutcome(result: .popped, taps: used, catchMs: caught, popMs: t, ms: t + ct.popAnimMs, late: min(1, Double(since) / lateMs)))
            }
            if Double(since) > lateMs {
                if wave.hollow * 1000 >= Double(ct.hollowFallsAtPermille) {
                    return end(CatchOutcome(result: .falls, taps: used, catchMs: nil, popMs: nil, ms: t, late: nil))
                }
                return end(CatchOutcome(result: .popped, taps: used, catchMs: caught, popMs: t, ms: t + ct.popAnimMs, late: 1))   // late drop on a soft wave
            }
        }
        return nil
    }

    private mutating func end(_ o: CatchOutcome) -> CatchOutcome { outcome = o; return o }
}

// MARK: - Incoming swell

/// One incoming wave: when it reaches the seated surfer, its catch record, and the seed of the ride record it becomes.
public struct IncomingWave: Equatable {
    public let arriveMs: Int
    public let wave: CatchWave
    /// Seed for WaveGen: the same wave always rides the same sections.
    public let rideSeed: Int
}

/// The endless stream of waves approaching the seated surfer in Free Surf: one record per wave, generated in order
/// from a seed, with sets every few waves arriving after a longer gap. The renderer draws the swell from the same
/// record that the catch and the ride use.
public struct SwellStream {
    public let cfg: WaveCatchConfig
    public let kind: WaveKind
    public let swellFt: Double
    private var rng: CatchRng
    private var untilSet: Int
    private var forceSet = false
    public private(set) var waves: [IncomingWave] = []

    public init(cfg: WaveCatchConfig, kind: WaveKind, swellFt: Double, seed: Int, firstArrivalMs: Int = 2500) {
        self.cfg = cfg; self.kind = kind; self.swellFt = swellFt
        rng = CatchRng(seed: seed)
        let se = cfg.generator.kind(kind).setEvery
        untilSet = se[0] + Int(rng.next() * Double(se[1] - se[0] + 1))
        append(at: firstArrivalMs)
    }

    private mutating func append(at ms: Int) {
        untilSet -= 1
        let isSet = untilSet <= 0 || forceSet
        forceSet = false
        if isSet { let se = cfg.generator.kind(kind).setEvery; untilSet = se[0] + Int(rng.next() * Double(se[1] - se[0] + 1)) }
        let w = generateCatchWave(cfg, kind: kind, swellFt: swellFt, rng: &rng, set: isSet)
        waves.append(IncomingWave(arriveMs: ms, wave: w, rideSeed: Int(rng.next() * 2_000_000_000)))
    }

    /// Makes sure every wave arriving before `ms` + the visible time exists, and returns the index of the next one to
    /// arrive at or after `ms`.
    public mutating func next(after ms: Int) -> Int {
        while waves.last!.arriveMs < ms + cfg.arrival.visibleMs {
            let gap = cfg.arrival.gapMs[kind.rawValue] ?? [2000, 2000]
            let w = waves.last!
            var g = rng.rangeInt(gap)
            if w.wave.set { g *= pm(cfg.arrival.setGapPermille) }
            append(at: w.arriveMs + Int(g.rounded()))
        }
        return waves.firstIndex { $0.arriveMs >= ms } ?? waves.count - 1
    }

    /// Back from a ride: the waves that would have arrived meanwhile are gone, and a fresh one shows `leadMs` from now.
    /// `set` makes it a set wave (the Free Surf streak reward).
    public mutating func resume(at ms: Int, leadMs: Int, set: Bool = false) {
        waves.removeAll { $0.arriveMs >= ms || $0.arriveMs < ms - 10_000 }
        forceSet = set
        append(at: ms + leadMs)
    }
}
