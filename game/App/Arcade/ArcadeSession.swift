// The arcade run in the app (owner 2026-12-20: "a classic indie arcade surfing app experience", Ski Safari / Jetpack
// Joyride feel). SurfFrontEnd's ArcadeRun holds the run's rules; this file feeds it from the ride and keeps what lasts
// between runs. No graphics here, so it is unit-tested on its own (AppTests/ArcadeAppTests).
//
// - ArcadeRide: one live run. Fed once per rules tick with that tick's SurfCore events; its clock is the rules' own
//   ticks (riding time only: a paused game, the menus and the gap between waves run no ticks), so the same ride always
//   gives the same arcade score. The run's points are a layer on top: the rules' own score is never touched.
// - ArcadeProfile: best score, total stars, goals done and boards unlocked, saved in the front end's store.
import Foundation
import SurfCore
import SurfFrontEnd

extension ArcadeConfig {
    /// data/arcade.json from the bundle (the built-in standard if it is missing or broken). DEBUG: `-arcadeSeconds N`
    /// shortens the run for UI tests.
    static func bundled(_ bundle: Bundle = .main, defaults: UserDefaults = .standard) -> ArcadeConfig {
        var c = ArcadeConfig.load(bundle.url(forResource: "arcade", withExtension: "json").flatMap { try? Data(contentsOf: $0) })
        #if DEBUG
        let s = defaults.integer(forKey: "arcadeSeconds")
        if s > 0 { c.runSeconds = s }
        #endif
        return c
    }

    /// Whether the app plays arcade runs: on with the side-on ride, unless `-arcade NO` (the plain free-surf loop
    /// with its score card, kept for comparison and for the tests that cover it).
    static func wanted(sideView: Bool, defaults: UserDefaults = .standard) -> Bool {
        sideView && (defaults.object(forKey: "arcade") == nil || defaults.bool(forKey: "arcade"))
    }
}

/// What a new run starts from. A new `runId` starts a new run; the same id carries the run on to the next wave.
struct ArcadeSetup: Equatable {
    var runId: Int
    var seed: UInt64
    var totalStars: Int
    var done: Set<String>
}

/// The HUD's numbers at one moment (read-only).
struct ArcadeHUDState: Equatable {
    var score: Int
    var timeLeftMs: Int
    var multiplier: Int
    /// 1 just after a move, draining to 0 when the combo would drop.
    var comboMeter: Double
    var comboMoves: Int
    var goals: [ArcadeGoalStatus]
    var over: Bool

    /// "0:42" (whole seconds, rounded up, so the clock reads 0:00 only when the run is over).
    var clock: String {
        let s = (timeLeftMs + 999) / 1000
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }
}

/// One live run, fed from the ride.
struct ArcadeRide {
    let setup: ArcadeSetup
    let hz: Int
    private(set) var run: ArcadeRun
    /// Rules ticks ridden in this run, across every wave.
    private(set) var ticks = 0

    /// Outcomes that end a wave as a fall (GameScene counts the same ones as a wiped ride).
    static let wipeOutcomes: Set<String> = ["foam", "fall_lip", "fall_tube"]

    init(setup: ArcadeSetup, config: ArcadeConfig, hz: Int) {
        self.setup = setup
        self.hz = max(1, hz)
        run = ArcadeRun(seed: setup.seed, config: config, totalStars: setup.totalStars, done: setup.done)
    }

    var nowMs: Int { ticks * 1000 / hz }
    var over: Bool { run.isOver }

    /// One rules tick and the events it produced: a scored move, a barrel ridden out, a wave ending in a fall.
    @discardableResult
    mutating func tick(_ events: [FreeEvent]) -> [ArcadeEvent] {
        guard !run.isOver else { return [] }
        ticks += 1
        let t = nowMs
        var out: [ArcadeEvent] = []
        for e in events {
            switch e.type {
            case "trick_scored":
                out += run.landed(trick: e.name, pointsMilli: e.pointsMilli ?? 0, atMs: t)
            case "tube_exited" where (e.values["passive"] ?? 0) == 0:
                out += run.barrel(heldMs: (e.values["ticks"] ?? 0) * 1000 / hz, atMs: t)
            case "wave_finished" where Self.wipeOutcomes.contains(e.text):
                out += run.wipeout(atMs: t)
            default: break
            }
        }
        out += run.advance(toMs: t)
        return out
    }

    var hud: ArcadeHUDState {
        ArcadeHUDState(score: run.score, timeLeftMs: run.timeLeftMs(atMs: nowMs), multiplier: run.multiplier,
                       comboMeter: run.comboMeter(atMs: nowMs), comboMoves: run.comboMoves, goals: run.goalStatus, over: run.isOver)
    }
}

/// A finished run, for the results card.
struct ArcadeResult: Equatable {
    var score: Int
    var best: Int
    var newBest: Bool
    var starsEarned: Int
    var totalStars: Int
    var goals: [ArcadeGoalStatus]
    /// Board classes opened by this run's stars (data/board_classes.json ids).
    var newBoards: [String]
    /// The next board still locked, and the stars it needs in total.
    var nextUnlock: ArcadeConfig.Unlock?
}

/// What lasts between runs. Saved as JSON in the front end's store; fields added later decode as their defaults.
struct ArcadeProfile: Codable, Equatable {
    var best = 0
    var totalStars = 0
    var done: [String] = []
    var boards: [String] = []
    var runs = 0

    static let key = "arcade.profile"

    init() {}
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        best = try c.decodeIfPresent(Int.self, forKey: .best) ?? 0
        totalStars = try c.decodeIfPresent(Int.self, forKey: .totalStars) ?? 0
        done = try c.decodeIfPresent([String].self, forKey: .done) ?? []
        boards = try c.decodeIfPresent([String].self, forKey: .boards) ?? []
        runs = try c.decodeIfPresent(Int.self, forKey: .runs) ?? 0
    }

    static func load(_ store: KeyValueStore) -> ArcadeProfile {
        store.data(for: key).flatMap { try? JSONDecoder().decode(ArcadeProfile.self, from: $0) } ?? ArcadeProfile()
    }
    func save(_ store: KeyValueStore) { store.set(try? JSONEncoder().encode(self), for: Self.key) }

    /// A new run's setup: its goals skip the ones done before (while enough kinds remain).
    func setup(runId: Int, seed: UInt64) -> ArcadeSetup {
        ArcadeSetup(runId: runId, seed: seed, totalStars: totalStars, done: Set(done))
    }

    /// The board class every player can ride in an arcade run.
    static let starter = "shortboard"

    /// Board classes this player may ride in arcade runs, in unlock order: the starter, every class the stars have
    /// opened, and any opened before (an unlock is never taken back, even if data/arcade.json later asks for more).
    func rideable(_ config: ArcadeConfig) -> [String] {
        let opened = Set(boards).union(config.unlockedBoards(stars: totalStars)).union([Self.starter])
        var order = config.unlocks.map(\.board).filter { opened.contains($0) }
        if !order.contains(Self.starter) { order.insert(Self.starter, at: 0) }
        for b in boards where !order.contains(b) { order.append(b) }
        return order
    }

    /// The class a run rides: `current` when the arcade has opened it (and `allowed`, the classes the player has a
    /// board for, holds it), otherwise the starter.
    func rideClass(_ current: String, config: ArcadeConfig, allowed: Set<String>? = nil) -> String {
        rideable(config).contains(current) && (allowed?.contains(current) ?? true) ? current : Self.starter
    }

    /// Adds a finished run: best, stars (one per goal done this run), goals done, boards opened.
    mutating func record(_ run: ArcadeRun) -> ArcadeResult {
        let newBest = run.score > best
        best = max(best, run.score)
        totalStars += run.starsEarned
        for id in run.completedGoals where !done.contains(id) { done.append(id) }
        runs += 1
        let open = run.config.unlockedBoards(stars: totalStars)
        let fresh = open.filter { !boards.contains($0) }
        boards += fresh
        // The starter board (0 stars) is never news.
        let news = fresh.filter { b in (run.config.unlocks.first { $0.board == b }?.stars ?? 0) > 0 }
        return ArcadeResult(score: run.score, best: best, newBest: newBest && run.score > 0, starsEarned: run.starsEarned,
                            totalStars: totalStars, goals: run.goalStatus, newBoards: news,
                            nextUnlock: run.config.nextUnlock(stars: totalStars))
    }
}

#if DEBUG
/// UI tests (`-arcadeBot YES`): ordinary thumb inputs that climb, top-turn and drop on a loop, so a run lands moves
/// without synthesised touches. Inputs only, like the barrel bots; the rules judge every move as usual.
enum ArcadeBot {
    static func input(tick: Int) -> FreeInput {
        let phase = tick % 90
        if phase < 36 { return FreeInput(steer: -90, thumb: 1) }          // climb
        if phase == 36 { return FreeInput(steer: -60, swipe: 2, thumb: 1) } // flick: the top turn
        if phase < 80 { return FreeInput(steer: 80, thumb: 1) }            // drop
        return FreeInput(steer: 0, thumb: 1)
    }
}
#endif
