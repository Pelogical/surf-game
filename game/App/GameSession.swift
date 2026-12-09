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
    /// D026: a surfer who stops touching the screen is caught by the white water (data/free.json `idle`).
    private var idle: IdleRule?
    private var previous: Pose
    private var accumulator = 0.0
    /// Game seconds per real second (slow motion). The rules still step in fixed 1/60 s ticks with one input each;
    /// slow motion only runs fewer of them per real second, so a replay is the same with it on or off.
    var timeScale = 1.0

    /// The surfer stats and loadout each ride starts with (the player's ranks). Kept for every restart.
    private(set) var options: FreeOptions

    init(content: GameContent, options: FreeOptions = FreeOptions()) throws {
        self.content = content
        self.options = options
        sim = try FreeSim(content: content.surf, wave: content.wave, options: options)
        previous = Pose(sim.st)
        resetIdle()
    }

    /// Off for capture replays, so a recorded tape plays back exactly as the reference rules ran it.
    var idleRuleOn = true { didSet { resetIdle() } }
    private func resetIdle() { idle = idleRuleOn ? content.surf.free.idle.map { IdleRule(cfg: $0, hz: sim.hz) } : nil }

    var finished: Bool { sim.st.mode == .done }

    /// A new ride; with `content`, on another wave (the one caught in the lineup).
    /// With `options`, the surfer changed since the last ride (a token spent).
    func restart(content next: GameContent? = nil, options nextOptions: FreeOptions? = nil) throws {
        if let next = next { content = next }
        if let o = nextOptions { options = o }
        sim = try FreeSim(content: content.surf, wave: content.wave, options: options)
        previous = Pose(sim.st)
        resetIdle()
        accumulator = 0
        timeScale = 1
    }

    /// Runs the ticks that are due after `dt` seconds. `input` is asked once per tick; `observe` sees each step.
    func advance(_ dt: Double, input: () -> FreeInput, observe: (FreeInput, [FreeEvent]) -> Void = { _, _ in }) -> [FreeEvent] {
        if finished { return [] }
        let tick = 1.0 / Double(sim.hz)
        accumulator += min(0.1, max(0, dt)) * min(1, max(0, timeScale))
        var events: [FreeEvent] = []
        var n = 0
        while accumulator >= tick && !finished && n < Self.maxTicksPerFrame {
            previous = Pose(sim.st)
            let sample = input()
            let stepped = sim.step(sample)
            if var r = idle { if let left = r.step(sample, sim.st) { sim.closeIn(ticksLeft: left) }; idle = r }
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

/// Slow motion on the pull-in (sprint A, data/presentation.json "slowMotion"): eases in to `scale` when the barrel
/// is entered, holds while the player settles into the band (at most `maxHoldMs`), then eases back to full speed.
/// Real time throughout. Presentation only: it sets how many rules ticks run per real second, never what they do.
struct SlowMotion {
    let tuning: Presentation.SlowMotion
    private enum Phase: Equatable { case off, easeIn, hold, easeOut(from: Double) }
    private var phase = Phase.off
    private var t = 0.0
    private(set) var scale = 1.0

    init(tuning: Presentation.SlowMotion) { self.tuning = tuning }

    var active: Bool { phase != .off }

    private static func smooth(_ x: Double) -> Double { let k = min(1, max(0, x)); return k * k * (3 - 2 * k) }

    /// The pull-in: start slowing.
    mutating func start() { phase = .easeIn; t = 0 }

    /// Back to full speed from wherever it is (the barrel ended).
    mutating func release() {
        switch phase {
        case .off, .easeOut: return
        default: phase = .easeOut(from: scale); t = 0
        }
    }

    /// One drawn frame of `dt` real seconds. `settled`: the pull-in is over and the rider is inside the band.
    mutating func advance(_ dt: Double, settled: Bool) {
        t += dt
        let s = tuning.scale
        switch phase {
        case .off: scale = 1
        case .easeIn:
            let d = Double(tuning.easeInMs) / 1000
            scale = 1 + (s - 1) * Self.smooth(t / d)
            if t >= d { phase = .hold; t = 0; scale = s }
        case .hold:
            scale = s
            if settled || t >= Double(tuning.maxHoldMs) / 1000 { phase = .easeOut(from: s); t = 0 }
        case .easeOut(let from):
            let d = Double(tuning.easeOutMs) / 1000
            scale = from + (1 - from) * Self.smooth(t / d)
            if t >= d { phase = .off; scale = 1 }
        }
    }
}
