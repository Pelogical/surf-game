// Barrel phases (Jack 2026-12-12, "barrel anticipation"): where the rider is in the life of a barrel section, read from
// the wave record the rules already ride (FreeSim.barrelZones, cover(atFoam:), foamAfter) and the rules' own tube state.
// Normal riding -> forming (a barrel section will throw within formingLeadMs) -> approach (the covered stretch will reach
// the rider within approachLeadMs at their present speeds) -> entry -> deep -> exit (or collapse) -> normal. A barrel that
// throws and passes without covering the rider is `missed`, with the reason (outran it, fell behind it, wrong line).
// Read-only and integer: it never writes the rules, so fixtures, replays and scores are untouched. The camera, the
// renderer, the time dilation and the debug overlay read it.
import Foundation

public enum BarrelFlowPhase: Int, CaseIterable {
    case normal, forming, approach, entry, deep, exit, missed, collapse
    public var name: String { ["normal", "forming", "approach", "entry", "deep", "exit", "missed", "collapse"][rawValue] }
}

public struct BarrelFlowTuning: Codable, Equatable {
    /// A barrel section throwing within this long reads as forming (the wave shows it; tuned 2-4 s).
    public var formingLeadMs = 4000
    /// The covered stretch reaching the rider within this long (at present speeds) is the approach.
    public var approachLeadMs = 1500
    /// Covered this long is entry; after it, deep.
    public var entryMs = 500
    /// Exit and missed phases hold this long before normal riding.
    public var exitMs = 800, missedMs = 1000
    /// How often the forecast runs (ticks) and its horizon step (ticks).
    public var forecastEveryTicks = 6, forecastStepTicks = 6
    /// Subtle time dilation by phase (game seconds per real second); nil = none.
    public var dilation: Dilation? = nil
    public struct Dilation: Codable, Equatable {
        public var approach = 0.95, entry = 0.87, deep = 0.93, exit = 1.0
        public var easeInMs = 350, easeOutMs = 700
        public init() {}
        public func target(_ p: BarrelFlowPhase) -> Double {
            switch p {
            case .approach: return approach
            case .entry: return entry
            case .deep: return deep
            case .exit: return exit
            default: return 1
            }
        }
    }
    public init() {}
    public static func load(_ data: Data) throws -> BarrelFlowTuning { try JSONDecoder().decode(BarrelFlowTuning.self, from: data) }
}

public struct BarrelFlow {
    public var tuning: BarrelFlowTuning
    public private(set) var phase = BarrelFlowPhase.normal
    /// Ticks in the current phase.
    public private(set) var phaseTicks = 0
    /// Ticks until the white water reaches the next barrel section and it starts throwing (0 while it throws); nil if
    /// none within the forming lead.
    public private(set) var throwEtaTicks: Int? = nil
    /// Ticks until the covered stretch reaches the rider at present speeds (0 while covered); nil if not within the lead.
    public private(set) var entryEtaTicks: Int? = nil
    /// The zone (index into FreeSim.barrelZones) the phase is about, if any.
    public private(set) var zone: Int? = nil
    /// Why the last barrel was missed: "outran", "behind", "line", or "".
    public private(set) var missReason = ""
    /// Most the zone covered while it was in play (mm), and the rider's gap ahead of the white water then (mm).
    public private(set) var coverPeakMm = 0
    var sPrev: Int? = nil, alongUPT = 0, tick = 0, touched = false, zoneThrew = false, lineOffMax = 0

    public init(tuning: BarrelFlowTuning = BarrelFlowTuning()) { self.tuning = tuning }

    mutating func set(_ p: BarrelFlowPhase) { if p != phase { phase = p; phaseTicks = 0 } }

    /// One rules tick: call after sim.step with the events it returned.
    public mutating func step(_ sim: FreeSim, _ events: [FreeEvent]) {
        let st = sim.st, hz = sim.hz
        tick += 1; phaseTicks += 1
        if let p = sPrev { alongUPT += (st.s - p - alongUPT) / 4 }       // the rider's speed down the line, smoothed (units/tick)
        sPrev = st.s
        for e in events {
            switch e.type {
            case "tube_entered": set(.entry); touched = true
            case "tube_exited": set(.exit)
            case "tube_fall": set(.collapse)
            default: break
            }
        }
        if st.mode == .done { if phase != .collapse && phase != .exit { if phase == .entry || phase == .deep { set(.collapse) } }; return }
        let ms = { (t: Int) in t * hz / 1000 }
        let cover = sim.barrelLength
        if cover > 0 {
            coverPeakMm = max(coverPeakMm, unitsToMm(cover)); zoneThrew = true
            if st.inTube == 0 { lineOffMax = max(lineOffMax, abs(idiv(st.hF, 64) - sim.tubeSweet)) }
        }
        if st.inTube != 0 {
            entryEtaTicks = 0; throwEtaTicks = 0
            if phase != .entry && phase != .deep { set(.entry) }
            if phase == .entry && phaseTicks >= ms(tuning.entryMs) { set(.deep) }
            return
        }
        // A barrel that has thrown and gone without covering the rider: missed, and why.
        if zoneThrew && cover == 0 {
            if !touched {
                let gap = unitsToMm(st.s - st.foam)
                let line = sim.F.freeMovement?.barrel?.entryLineHQ10 ?? Int.max
                missReason = gap <= sim.F.tube.foamBallMm + 300 ? "behind" : lineOffMax > line ? "line" : gap > coverPeakMm ? "outran" : "line"
                set(.missed)
            }
            zoneThrew = false; touched = false; coverPeakMm = 0; lineOffMax = 0
        }
        if (phase == .exit && phaseTicks < ms(tuning.exitMs)) || (phase == .missed && phaseTicks < ms(tuning.missedMs)) || phase == .collapse { return }
        // The forecast (every few ticks): when the next barrel throws, and when its covered stretch would reach the rider.
        if tick % max(1, tuning.forecastEveryTicks) == 1 || tuning.forecastEveryTicks <= 1 || (throwEtaTicks == nil && cover > 0) {
            forecast(sim)
        }
        if let e = entryEtaTicks, e <= ms(tuning.approachLeadMs) { set(.approach) }
        else if throwEtaTicks != nil || cover > 0 { set(.forming) }
        else { set(.normal) }
    }

    mutating func forecast(_ sim: FreeSim) {
        let st = sim.st, lead = tuning.formingLeadMs * sim.hz / 1000, dt = max(1, tuning.forecastStepTicks)
        throwEtaTicks = nil; entryEtaTicks = nil; zone = nil
        let zones = sim.barrelZones
        var f = st.foam, s = st.s, t = 0
        while t <= lead {
            let c = sim.cover(atFoam: f)
            if c > 0 {
                if throwEtaTicks == nil {
                    throwEtaTicks = t
                    let fm = unitsToMm(f)
                    zone = zones.firstIndex { fm >= $0.startMm && fm < $0.endMm }
                }
                if s < f + c && s > f { entryEtaTicks = t; return }
            }
            f = sim.foamAfter(dt, from: f); s += alongUPT * dt; t += dt
        }
    }
}

/// Eased presentation time scale for the barrel phases. It only changes how fast game time passes on screen (the app's
/// accumulator); the rules still run 60 ticks per game second on the same inputs, so replays, scores and timers are
/// unchanged. Wipeouts and missed barrels go straight back toward 1.
public struct BarrelDilation {
    public private(set) var scale = 1.0
    public init() {}
    public mutating func step(_ phase: BarrelFlowPhase, realDt: Double, tuning: BarrelFlowTuning.Dilation?) -> Double {
        guard let d = tuning else { scale = 1; return 1 }
        let want = d.target(phase)
        let tau = Double(want < scale ? d.easeInMs : d.easeOutMs) / 1000
        scale += (want - scale) * (1 - exp(-max(0, realDt) / max(1e-3, tau)))
        if abs(scale - want) < 1e-4 { scale = want }
        return scale
    }
}
