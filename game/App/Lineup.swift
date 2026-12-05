// The lineup (decisions brief 4a): sitting out the back watching waves come in, turning round, paddling by tapping,
// holding to pop up. No clock and no wave limit: waves keep coming. A missed wave means a 3 s paddle back out.
// Numbers come from data/lineup.json. No graphics and no touches, so it is tested on its own.
import Foundation

struct LineupConfig: Decodable, Equatable {
    let waves: [String]
    let firstArrivalMs: Int, intervalMs: Int, approachMs: Int
    let turnMs: Int, catchWindowMs: Int, catchLateMs: Int
    let tapsBase: Int, tapsPerMetreOver1m: Int, decayMilliPerSec: Int
    let holdMs: Int, popMs: Int, missPaddleOutMs: Int

    /// Strokes needed to catch a wave: a few on a normal wave, more on a bigger one.
    func tapsNeeded(heightMm: Int) -> Int {
        tapsBase + (max(0, heightMm - 1000) * tapsPerMetreOver1m + 999) / 1000
    }
}

struct Lineup {
    enum Phase: Equatable { case seated, turning, paddling, popping, paddleOut }
    enum Event: Equatable { case none, ready, caught(wave: Int), missed, backInLineup }

    let config: LineupConfig
    /// Heights of the waves in order; the sequence repeats.
    let heightsMm: [Int]
    private(set) var phase = Phase.seated
    /// Seconds since the lineup opened. Waves arrive at the surfer on this clock.
    private(set) var clock = 0.0
    /// Seconds in the current phase.
    private(set) var inPhase = 0.0
    /// Paddling momentum, in strokes. Each tap adds one; it fades while you stop.
    private(set) var power = 0.0
    /// The wave being paddled for (its number in the endless sequence).
    private(set) var target: Int?
    private(set) var holding = false
    private var held = 0.0
    private var wasReady = false

    init(config: LineupConfig, heightsMm: [Int]) {
        precondition(!heightsMm.isEmpty)
        self.config = config
        self.heightsMm = heightsMm
    }

    private func s(_ ms: Int) -> Double { Double(ms) / 1000 }

    /// Wave `k` reaches the surfer at this time.
    func arrival(_ k: Int) -> Double { s(config.firstArrivalMs) + Double(k) * s(config.intervalMs) }
    func height(_ k: Int) -> Int { heightsMm[((k % heightsMm.count) + heightsMm.count) % heightsMm.count] }
    /// Which record (index into config.waves) wave `k` is.
    func record(_ k: Int) -> Int { ((k % heightsMm.count) + heightsMm.count) % heightsMm.count }

    /// How far wave `k` has come: 0 on the horizon, 1 at the surfer, past 1 gone toward the shore. Nil before it shows.
    func progress(_ k: Int) -> Double? {
        let p = 1 - (arrival(k) - clock) / s(config.approachMs)
        return p >= 0 ? p : nil
    }
    /// The waves to draw: every one between the horizon and just past the surfer.
    var visible: [(k: Int, p: Double)] {
        let first = max(0, Int(((clock - s(config.approachMs) * 0.3 - s(config.firstArrivalMs)) / s(config.intervalMs)).rounded(.down)))
        return (first...(first + 3)).compactMap { k in progress(k).flatMap { $0 <= 1.3 ? (k, $0) : nil } }
    }

    /// The first wave that has not yet reached the surfer.
    var next: Int { max(0, Int(((clock - s(config.firstArrivalMs)) / s(config.intervalMs)).rounded(.up))) }

    var needed: Int { target.map { config.tapsNeeded(heightMm: height($0)) } ?? 0 }
    /// The target wave is close enough to catch: on its way in, or just passing under (a short grace, catchLateMs).
    var inWindow: Bool { target.map { clock >= arrival($0) - s(config.catchWindowMs) && clock <= arrival($0) + s(config.catchLateMs) } ?? false }
    /// Paddled hard enough, with the wave here: holding now pops up.
    var ready: Bool { phase == .paddling && inWindow && power >= Double(needed) - 1e-9 }

    // MARK: input

    /// The turn-around button, from the seated view.
    mutating func turn() {
        guard phase == .seated else { return }
        enter(.turning)
        // Paddle for the next wave that still leaves time to turn.
        var k = next
        while arrival(k) < clock + s(config.turnMs) { k += 1 }
        target = k
        power = 0
    }

    /// A finger down while paddling: one stroke, and the start of a hold.
    mutating func touchDown() {
        guard phase == .turning || phase == .paddling else { return }
        power += 1
        holding = true
        held = 0
    }

    mutating func touchUp() { holding = false; held = 0 }

    // MARK: time

    mutating func advance(_ dt: Double) -> Event {
        let dt = max(0, dt)
        clock += dt
        inPhase += dt
        power = max(0, power - dt * Double(config.decayMilliPerSec) / 1000)
        switch phase {
        case .seated:
            return .none
        case .turning:
            if inPhase >= s(config.turnMs) { enter(.paddling) }
            return .none
        case .paddling:
            guard let k = target else { return .none }
            if ready {
                if holding { held += dt }
                // Summed frame times fall just short of a round number; a hold of holdMs counts.
                if held + 1e-6 >= s(config.holdMs) { enter(.popping); return .caught(wave: k) }
                if !wasReady { wasReady = true; return .ready }
                return .none
            }
            wasReady = false
            if clock > arrival(k) + s(config.catchLateMs) { enter(.paddleOut); return .missed }
            return .none
        case .popping:
            return .none
        case .paddleOut:
            if inPhase >= s(config.missPaddleOutMs) { enter(.seated); target = nil; power = 0; return .backInLineup }
            return .none
        }
    }

    private mutating func enter(_ p: Phase) {
        phase = p
        inPhase = 0
        held = 0
        holding = false
        wasReady = false
    }
}
