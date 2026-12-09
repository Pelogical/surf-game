// D026 (polish 2026-12-09): a ride with no input trims along the face for ever. After `afterMs` with the thumb up and
// nothing pressed, the section closes in: over `closeMs` the white water runs the surfer down (outcome "foam").
// Any touch resets it. Numbers in data/free.json `idle` are provisional for the owner.
import Foundation

public struct IdleRule {
    public let cfg: FreeData.Idle
    public let hz: Int
    public private(set) var idleTicks = 0

    public init(cfg: FreeData.Idle, hz: Int) { self.cfg = cfg; self.hz = hz }

    var afterTicks: Int { cfg.afterMs * hz / 1000 }
    var closeTicks: Int { max(1, cfg.closeMs * hz / 1000) }
    public var closing: Bool { idleTicks > afterTicks }

    /// Call after each FreeSim step with that step's input. Returns the ticks left before the white water has the
    /// surfer (pass to FreeSim.closeIn), or nil while the surfer is riding.
    public mutating func step(_ inp: FreeInput, _ st: FreeState) -> Int? {
        let touched = inp.thumb != 0 || inp.steer != nil || inp.lean != 0 || inp.tap != 0 || inp.swipe != 0 || inp.hold != 0 || inp.drag != 0
        if touched || st.mode == .done || st.inTube != 0 { idleTicks = 0; return nil }
        if st.mode == .air { return nil }    // the landing decides; the count waits
        idleTicks += 1
        guard closing else { return nil }
        return max(1, afterTicks + closeTicks - idleTicks + 1)
    }
}
