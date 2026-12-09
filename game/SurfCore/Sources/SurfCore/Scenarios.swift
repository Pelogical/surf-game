// QA scenarios (brief "Operation One More Wave" 5.1): scripted thumb input for a ride, the same on every run, so the
// rules can be measured headless (ScenarioTests, Linux CI) and filmed in the app (capture tapes with a "script").
// A script only knows the tick, never the ride state: the same input goes into the old and the new rules, which is
// what a before/after comparison needs. Integer only, so every platform feeds the same input. Steer is the thumb's drag (-100...100), swipe 1 = up flick, 2 = down flick.
import Foundation

public enum ScenarioKind: String, CaseIterable, Codable {
    case handsOff = "hands-off"            // no touch at all: ordinary trimming, what the assists do alone
    case beginner                          // slow wide sweeps, thumb always down
    case lateral                           // full left/right, every half second
    case smallAdjust = "small-adjust"      // little corrections around the middle
    case pumpRhythm = "pump-rhythm"        // two full pump cycles, then trim (rhythm recognition)
    case pumpSustained = "pump-sustained"  // steady pumping for the whole ride
    case irregular                         // random holds and changes (seeded)
    case spam                              // flips every 2 ticks plus flick spam
    case pumpAndFlick = "pump-and-flick"   // pumping with an up flick every 2 s (airs and turns)
    case pumpSmall = "pump-small"          // small quick pumps: +-18 sweeps, 0.3 s each (what PR 31 reads as a pump)
    case turnsBig = "turns-big"            // long holds to each side: bottom turn, top turn, cutback
}

public struct ScenarioScript: Codable, Equatable {
    public var kind: ScenarioKind
    public var seed: UInt64
    public init(_ kind: ScenarioKind, seed: UInt64 = 1) { self.kind = kind; self.seed = seed }

    /// Ticks per pump cycle (0.8 s at 60 Hz): a full there-and-back of the thumb.
    public static let pumpPeriod = 48
    /// Small pump: 0.3 s per sweep, 0.6 s there-and-back. pump-rhythm/pump-sustained sweep +-80, which rhythm pumping
    /// (PR 31) reads as turning (its pump range tops out at 140 of travel), so they measure carving.
    public static let smallPumpPeriod = 36

    public func input(at t: Int) -> FreeInput {
        switch kind {
        case .handsOff:
            return FreeInput()
        case .beginner:
            return FreeInput(steer: Self.wave(t, period: 240, amp: 45), thumb: 1)
        case .lateral:
            return FreeInput(steer: (t / 30) % 2 == 0 ? 100 : -100, thumb: 1)
        case .smallAdjust:
            return FreeInput(steer: Self.wave(t, period: 232, amp: 15) + Self.wave(t, period: 69, amp: 8), thumb: 1)
        case .pumpRhythm:
            if t < 2 * Self.pumpPeriod + 30 { return pump(t - 30, thumbDownFrom: 0, t) }
            return FreeInput(steer: 0, thumb: 1)
        case .pumpSustained:
            return pump(t, thumbDownFrom: 0, t)
        case .irregular:
            var r = Rand(seed &+ UInt64(t / 7))
            let hold = 5 + Int(r.next() % 36)
            var r2 = Rand(seed &+ UInt64(t / hold) &* 31)
            let steer = Int(r2.next() % 201) - 100
            return FreeInput(steer: steer, thumb: r2.next() % 9 == 0 ? 0 : 1)
        case .spam:
            return FreeInput(steer: (t / 2) % 2 == 0 ? 100 : -100, swipe: t % 10 == 5 ? 1 : 0, thumb: t % 10 == 5 ? 0 : 1)
        case .pumpAndFlick:
            var i = pump(t, thumbDownFrom: 0, t)
            if t % 120 == 100 { i.swipe = 1; i.thumb = 0 }   // a flick is a release, like ThumbInput
            return i
        case .pumpSmall:
            return FreeInput(steer: Self.wave(t, period: Self.smallPumpPeriod, amp: 18), thumb: 1)
        case .turnsBig:
            let phase = (t / 70) % 4    // down-the-line, bottom turn, top turn, cutback
            let steer = [0, -100, 100, -80][phase]
            return FreeInput(steer: steer, thumb: 1)
        }
    }

    /// Integer triangle wave from 0 up to amp, down to -amp and back over `period` ticks (no floats: the same input on
    /// every platform, like the rules themselves).
    public static func wave(_ t: Int, period: Int, amp: Int) -> Int {
        let p = ((t % period) + period) % period, q = period / 4
        if p < q { return amp * p / q }
        if p < 3 * q { return amp - 2 * amp * (p - q) / (2 * q) }
        return -amp + amp * (p - 3 * q) / q
    }

    private func pump(_ k: Int, thumbDownFrom: Int, _ t: Int) -> FreeInput {
        guard k >= 0 else { return FreeInput(steer: 0, thumb: 1) }
        return FreeInput(steer: Self.wave(k, period: Self.pumpPeriod, amp: 80), thumb: 1)
    }
}

/// splitmix64: small, fast and the same on every platform.
struct Rand {
    var x: UInt64
    init(_ seed: UInt64) { x = seed &+ 0x9E3779B97F4A7C15 }
    mutating func next() -> UInt64 {
        x = x &+ 0x9E3779B97F4A7C15
        var z = x
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
}

/// What one scripted ride did, for the scenario report (5.2).
public struct ScenarioMetrics: Codable {
    public var scenario: String, wave: String, board: String, build: String
    public var ticks = 0, outcome = "", scoreMilli = 0, tricks = 0, pumps = 0, tubeTicks = 0
    public var vMeanMmps = 0, vMinMmps = 0, vMaxMmps = 0, vStdMmps = 0
    /// Distance from the breaking curl (s - foam, mm): how far out of the pocket the surfer sits.
    public var pocketMeanMm = 0, pocketMinMm = 0, pocketMaxMm = 0
    public var firstTrickTick = -1
    /// Speed at 2 s and 6 s minus speed at the start: how fast momentum builds.
    public var vGain2sMmps = 0, vGain6sMmps = 0

    /// Rides `script` on `sim` until the ride ends or `maxTicks`.
    public static func ride(_ sim: FreeSim, script: ScenarioScript, scenario: String, wave: String, board: String,
                            build: String, maxTicks: Int = 60 * 90) -> ScenarioMetrics {
        var m = ScenarioMetrics(scenario: scenario, wave: wave, board: board, build: build)
        var vs: [Int] = [], pockets: [Int] = []
        var t = 0
        while sim.st.mode != .done && t < maxTicks {
            let ev = sim.step(script.input(at: t))
            if m.firstTrickTick < 0, ev.contains(where: { $0.type == "trick" }) { m.firstTrickTick = t }
            vs.append(sim.st.v)
            pockets.append(unitsToMm(sim.st.s - sim.st.foam))
            if sim.st.inTube != 0 { m.tubeTicks += 1 }
            t += 1
        }
        m.ticks = sim.st.tick
        m.outcome = sim.outcome
        m.scoreMilli = sim.st.score
        m.tricks = sim.st.nTricks
        m.pumps = sim.st.nPumps
        if !vs.isEmpty {
            let mean = Double(vs.reduce(0, +)) / Double(vs.count)
            m.vMeanMmps = Int(mean.rounded())
            m.vMinMmps = vs.min()!
            m.vMaxMmps = vs.max()!
            var sq = 0.0
            for v in vs { let d = Double(v) - mean; sq += d * d }
            m.vStdMmps = Int(sqrt(sq / Double(vs.count)).rounded())
            m.vGain2sMmps = vs[min(vs.count - 1, 120)] - vs[0]
            m.vGain6sMmps = vs[min(vs.count - 1, 360)] - vs[0]
        }
        if !pockets.isEmpty {
            m.pocketMeanMm = pockets.reduce(0, +) / pockets.count
            m.pocketMinMm = pockets.min()!
            m.pocketMaxMm = pockets.max()!
        }
        return m
    }
}
