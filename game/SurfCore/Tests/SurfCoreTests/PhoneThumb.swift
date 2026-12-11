// A thumb on a phone screen, for tests: touch points in view points (y down) go through ThumbGesture, the same reader
// the app uses, once per 60 Hz tick, and the sample drives FreeSim. Scripts move the thumb the way a player does
// (drag, hold, flick, lift); they never write FreeInput themselves. A lifted thumb sends what the phone sends
// (steer 0, thumb 0), not the bots' nil.
import Foundation
@testable import SurfCore

final class PhoneThumb {
    let sim: FreeSim
    var g: ThumbGesture
    var down = false
    var p = ThumbPoint(200, 600)
    var events: [FreeEvent] = []
    var log: [(tick: Int, inp: FreeInput, hQ: Int, ang: Int, gapMm: Int, v: Int, mode: Mode)] = []
    /// Moves still to play: each entry is the thumb's position for one tick (nil = lifted).
    var queued: [ThumbPoint?] = []

    init(_ sim: FreeSim) {
        self.sim = sim
        g = ThumbGesture(tuning: sim.F.input)
    }

    var hQ: Int { idiv(sim.st.hF, 64) }
    var a: Int { normAng(sim.st.ang) }
    var gapMm: Int { unitsToMm(sim.st.s - sim.st.foam) }
    var done: Bool { sim.st.mode == .done }

    func touch(_ at: ThumbPoint) { p = at; g.pointerDown(1, at: at); down = true }
    func lift() { if down { g.pointerUp(1); down = false } }
    /// Moves the thumb to `to` over `ticks` ticks (a drag; 1-6 ticks over 130 pt is a flick).
    func move(to: ThumbPoint, ticks: Int) {
        let from = queued.last.flatMap { $0 } ?? p
        for i in 1...max(1, ticks) {
            let u = Double(i) / Double(max(1, ticks))
            queued.append(ThumbPoint(from.x + (to.x - from.x) * u, from.y + (to.y - from.y) * u))
        }
    }
    func hold(_ ticks: Int) { for _ in 0..<ticks { queued.append(queued.last.flatMap { $0 } ?? p) } }

    /// One tick: play the next queued thumb position, sample like the phone, step the rules.
    @discardableResult func tick() -> [FreeEvent] {
        if !queued.isEmpty {
            let q = queued.removeFirst()
            if let q = q {
                if !down { touch(q) } else { p = q; g.pointerMove(1, to: q) }
            } else { lift() }
        }
        let inp = g.sample()
        let ev = sim.step(inp)
        events += ev
        log.append((sim.st.tick, inp, hQ, a, gapMm, sim.st.v, sim.st.mode))
        return ev
    }

    /// Runs until `until` is true, the ride ends, or `max` ticks pass. Returns true if `until` happened.
    @discardableResult func run(max: Int = 60 * 90, until: () -> Bool = { false }) -> Bool {
        for _ in 0..<max {
            if done { return false }
            if until() { return true }
            tick()
        }
        return false
    }

    /// Plays every queued move.
    func play() { while !queued.isEmpty && !done { tick() } }

    var fell: FreeEvent? { events.first { $0.type == "fell" } }
}
