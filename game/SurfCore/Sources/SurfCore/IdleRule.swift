// D026 (polish 2026-12-09): a ride with no input trims along the face for ever. After `afterMs` with the thumb up and
// nothing pressed, the section closes in: the white water gains `catchUpMmps` on the surfer until it has them (outcome
// "foam"). Any touch resets it. Numbers in data/free.json `idle` are provisional for the owner.
import Foundation

public struct IdleRule {
    public let cfg: FreeData.Idle
    public let hz: Int
    public private(set) var idleTicks = 0
    private var carryMm = 0

    public init(cfg: FreeData.Idle, hz: Int) { self.cfg = cfg; self.hz = hz }

    public var closing: Bool { idleTicks * 1000 >= cfg.afterMs * hz }

    /// Call after each FreeSim step with that step's input; returns how far (mm) to close the white water in.
    public mutating func step(_ inp: FreeInput, _ st: FreeState) -> Int {
        let touched = inp.thumb != 0 || inp.steer != nil || inp.lean != 0 || inp.tap != 0 || inp.swipe != 0 || inp.hold != 0 || inp.drag != 0
        if touched || st.mode == .done || st.mode == .air || st.inTube != 0 { idleTicks = 0; carryMm = 0; return 0 }
        idleTicks += 1
        guard closing else { return 0 }
        // whole millimetres per tick, carrying the remainder so the speed is exact
        carryMm += cfg.catchUpMmps
        let mm = carryMm / hz
        carryMm -= mm * hz
        return mm
    }
}
