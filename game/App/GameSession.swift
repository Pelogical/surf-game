// Drives FreeSim at a fixed 60 Hz from a variable frame rate. No graphics.
import Foundation
import SurfCore

/// The values the renderer blends between the last two ticks.
struct Pose {
    var s: Double, h: Double, z: Double, foam: Double, rot: Double

    init(_ st: FreeState) {
        s = Double(st.s) / Double(UNIT)
        h = Double(st.h) / Double(Q10)
        z = Double(st.z) / Double(UNIT)
        foam = Double(st.foam) / Double(UNIT)
        rot = Double(st.rot)
    }

    private init(s: Double, h: Double, z: Double, foam: Double, rot: Double) {
        self.s = s; self.h = h; self.z = z; self.foam = foam; self.rot = rot
    }

    static func blend(_ a: Pose, _ b: Pose, _ k: Double) -> Pose {
        func l(_ x: Double, _ y: Double) -> Double { x + (y - x) * k }
        return Pose(s: l(a.s, b.s), h: l(a.h, b.h), z: l(a.z, b.z), foam: l(a.foam, b.foam), rot: l(a.rot, b.rot))
    }
}

final class GameSession {
    static let maxTicksPerFrame = 5

    private(set) var content: GameContent
    private(set) var sim: FreeSim
    private var previous: Pose
    private var accumulator = 0.0

    init(content: GameContent) throws {
        self.content = content
        sim = try FreeSim(content: content.surf, wave: content.wave)
        previous = Pose(sim.st)
    }

    var finished: Bool { sim.st.mode == .done }

    /// A new ride; with `content`, on another wave (the one caught in the lineup).
    func restart(content next: GameContent? = nil) throws {
        if let next = next { content = next }
        sim = try FreeSim(content: content.surf, wave: content.wave)
        previous = Pose(sim.st)
        accumulator = 0
    }

    /// Runs the ticks that are due after `dt` seconds. `input` is asked once per tick; `observe` sees each step.
    func advance(_ dt: Double, input: () -> FreeInput, observe: (FreeInput, [FreeEvent]) -> Void = { _, _ in }) -> [FreeEvent] {
        if finished { return [] }
        let tick = 1.0 / Double(sim.hz)
        accumulator += min(0.1, max(0, dt))
        var events: [FreeEvent] = []
        var n = 0
        while accumulator >= tick && !finished && n < Self.maxTicksPerFrame {
            previous = Pose(sim.st)
            let sample = input()
            let stepped = sim.step(sample)
            observe(sample, stepped)
            events += stepped
            accumulator -= tick
            n += 1
        }
        if n == Self.maxTicksPerFrame { accumulator = 0 }
        return events
    }

    var pose: Pose {
        let k = finished ? 1 : min(1, accumulator * Double(sim.hz))
        return Pose.blend(previous, Pose(sim.st), k)
    }
}
