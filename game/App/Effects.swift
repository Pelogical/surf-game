// Wipeouts and lip spray: when they happen and how big they are. Drawing is in WaveRenderer. Presentation
// only: it reads the ride and never writes it. Numbers are in data/presentation.json.
import Foundation
import SurfCore

struct Wipeout {
    enum Kind: Equatable { case overTop, whiteWater }

    /// nil when the ride ended well.
    static func kind(for outcome: String) -> Kind? {
        switch outcome {
        case "fall_lip": return .overTop
        case "foam", "fall_tube": return .whiteWater
        default: return nil
        }
    }

    let kind: Kind
    let duration: Double
    private(set) var elapsed = 0.0
    private var beats: [Presentation.Beat]

    init(kind: Kind, tuning: Presentation) {
        self.kind = kind
        let look = kind == .overTop ? tuning.wipeout.overTop : tuning.wipeout.whiteWater
        duration = Double(look.durationMs) / 1000
        beats = look.beats
    }

    var progress: Double { min(1, elapsed / duration) }

    /// Moves time on and returns the haptic beats that have come due.
    mutating func advance(_ dt: Double) -> [Feedback.Cue] {
        elapsed += dt
        let due = beats.prefix { Double($0.atMs) / 1000 <= elapsed }
        beats.removeFirst(due.count)
        return due.map { Feedback.Cue(strength: Double($0.strengthMilli) / 1000, style: Feedback.Style(rawValue: $0.style) ?? .medium, zoom: 0) }
    }
}

/// Water thrown off the lip. Each drop starts on the lip at `s` along the wave; x is across (negative = out the
/// back) and y is up, in metres from there.
struct Spray {
    struct Drop {
        let s: Double
        var x = 0.0, y = 0.0
        var vx: Double, vy: Double
        var age = 0.0
        let size: Double
    }

    let tuning: Presentation.Spray
    private(set) var drops: [Drop] = []
    private var turnDone = -1               // start tick of the turn that has already thrown its spray
    private var floaterTick = 0

    init(tuning: Presentation.Spray) { self.tuning = tuning }

    var life: Double { Double(tuning.lifeMs) / 1000 }

    /// `power` is 0...1 within the tier.
    mutating func burst(at s: Double, tier: Int, power: Double, count: Int? = nil) {
        let t = max(0, min(2, tier))
        let n = count ?? tuning.tierCount[t]
        let speed = Double(tuning.tierSpeedMmps[t]) / 1000 * (0.6 + 0.4 * power)
        let size = Double(tuning.tierSizeMm[t]) / 1000
        for i in 0..<n {
            // An even, fixed scatter: no random numbers, so the same move looks the same.
            let a = (Double(i) * 0.618).truncatingRemainder(dividingBy: 1)
            let b = (Double(i) * 0.371).truncatingRemainder(dividingBy: 1)
            let angle = (50 + 80 * a) * .pi / 180, v = speed * (0.55 + 0.45 * b)
            drops.append(Drop(s: s + (b - 0.5) * 1.6, vx: v * (0.5 * cos(angle) - 0.3), vy: v * sin(angle), size: size * (0.6 + 0.8 * a)))
        }
    }

    /// Once per frame with the ride's state: throws spray for a top turn at its highest point and along a floater.
    mutating func follow(_ st: FreeState, turnCode: Int, s: Double, floaterRideTicks: Int) {
        if st.floatT > 0 && st.floatT <= floaterRideTicks {
            if st.tick - floaterTick >= tuning.floaterEveryTicks {
                floaterTick = st.tick
                burst(at: s, tier: 0, power: 1, count: tuning.floaterCount)
            }
        }
        guard st.mode == .move, st.trKind == turnCode, st.trExt == 0, st.trT >= st.trApexT else { return }
        let start = st.tick - st.trT
        let peak = st.trPeak / 64
        guard start != turnDone, peak >= tuning.minPeakHQ10 else { return }
        turnDone = start
        burst(at: s, tier: st.trTier, power: min(1, Double(peak - tuning.minPeakHQ10) / Double(max(1, 1024 - tuning.minPeakHQ10))))
    }

    mutating func advance(_ dt: Double) {
        let gravity = 9.0
        for i in drops.indices {
            drops[i].age += dt
            drops[i].vy -= gravity * dt
            drops[i].x += drops[i].vx * dt
            drops[i].y += drops[i].vy * dt
        }
        let end = life
        drops.removeAll { $0.age >= end }
    }
}
