// The arcade run (owner direction 2026-12-20: "a classic indie arcade surfing app experience", Ski Safari / Jetpack
// Joyride feel). One run is 60 seconds of riding: every landed move pops points times a combo multiplier (x1 to x5),
// the combo drops after a slow stretch or a wipeout, and each run carries three goals that pay stars, which unlock
// boards.
//
// This file is the run's rules only: plain integers in, events out, no clocks of its own, no graphics and no SurfCore.
// The app feeds it what the ride reports (a move and its rules points, a barrel, a wipeout, the riding clock) and
// draws what comes back. The same inputs always give the same score, goals and events, so a run replays exactly, and
// the read-only helpers (`timeLeftMs(atMs:)`, `comboMeter(atMs:)`) let the HUD animate without changing the run.
// Every number lives in data/arcade.json (ArcadeConfig); a missing or broken file falls back to `ArcadeConfig.standard`,
// which mirrors it.
import Foundation

// MARK: - Config (data/arcade.json)

public struct ArcadeConfig: Codable, Equatable {
    /// One goal in the pool a run draws its three from.
    public struct Goal: Codable, Equatable {
        public enum Kind: String, Codable, CaseIterable {
            /// Score at least `target` arcade points in one run.
            case score
            /// Reach multiplier x`target`.
            case multiplier
            /// Land `target` different moves (by trick name) in one combo.
            case variety
            /// Land `target` moves of trick family `family` in one run.
            case family
            /// Ride one barrel for at least `target` ms.
            case barrel
            /// Land `target` moves in a row without a wipeout (a combo timing out does not break it).
            case clean
        }
        public var id: String
        public var kind: Kind
        public var target: Int
        /// Only for `.family`: a value of `trickFamilies`, or "barrel".
        public var family: String?
        /// The line the goal list and the pop-up show (the game's font is upper case).
        public var text: String
        /// Offered only once the player has this many stars in total, so harder goals come later. nil = 0.
        public var minStars: Int?
        public init(id: String, kind: Kind, target: Int, family: String? = nil, text: String, minStars: Int? = nil) {
            self.id = id; self.kind = kind; self.target = target; self.family = family; self.text = text; self.minStars = minStars
        }
    }

    /// A board class the player gets once they hold this many stars in total.
    public struct Unlock: Codable, Equatable {
        public var board: String
        public var stars: Int
        public init(board: String, stars: Int) { self.board = board; self.stars = stars }
    }

    public var version: Int
    /// Riding time in one run.
    public var runSeconds: Int
    /// Combo length (moves landed in the combo) at which the multiplier becomes x2, x3, ... One entry per step, rising;
    /// the multiplier caps at x(count + 1).
    public var multiplierAt: [Int]
    /// The combo drops when no move lands for this long (riding time).
    public var comboTimeoutMs: Int
    /// Riding time a wipeout takes off the clock (0 = only the combo is lost).
    public var wipeoutCostMs: Int
    /// Arcade points = rules points (milli) / milliPerPoint, before the repeat factor and the multiplier.
    public var milliPerPoint: Int
    /// Every landed move pays at least this (before the multiplier), so even a small turn pops a number.
    public var minMovePoints: Int
    /// The same trick landed back to back pays this permille: the first repeat pays [1], the second [2], and so on,
    /// holding at the last entry. [0] is the first landing and is 1000.
    public var repeatPermille: [Int]
    /// Whether a back-to-back repeat adds to the combo count. False: it keeps the combo alive but does not build it,
    /// so the multiplier only climbs when the player mixes moves.
    public var repeatsBuildCombo: Bool
    /// A barrel ridden out pays basePoints + pointsPerSecond per second held (pro rata), and counts as this many moves.
    public var barrelBasePoints: Int
    public var barrelPointsPerSecond: Int
    public var barrelComboMoves: Int
    /// The rules' trick names (SurfCore free.json) mapped to the family a family goal counts. Unknown names are their
    /// own family; a barrel is family "barrel".
    public var trickFamilies: [String: String]
    public var goalsPerRun: Int
    public var goals: [Goal]
    public var unlocks: [Unlock]

    public static let barrelTrick = "barrel"

    public var runMs: Int { runSeconds * 1000 }
    public var maxMultiplier: Int { multiplierAt.count + 1 }

    /// The multiplier a combo of `moves` moves plays at.
    public func multiplier(forComboMoves moves: Int) -> Int { 1 + multiplierAt.filter { moves >= $0 }.count }

    public func family(of trick: String) -> String {
        trick == Self.barrelTrick ? Self.barrelTrick : trickFamilies[trick] ?? trick
    }

    /// Board classes open at `stars` total stars, in unlock order.
    public func unlockedBoards(stars: Int) -> [String] { unlocks.filter { $0.stars <= stars }.map(\.board) }

    /// The next board still locked at `stars`, and the stars it needs in total. Nil once every board is open.
    public func nextUnlock(stars: Int) -> Unlock? { unlocks.filter { $0.stars > stars }.min { $0.stars < $1.stars } }

    public static let standard = ArcadeConfig(
        version: 1,
        runSeconds: 60,
        multiplierAt: [2, 4, 7, 11],
        comboTimeoutMs: 3_500,
        wipeoutCostMs: 3_000,
        milliPerPoint: 10,
        minMovePoints: 5,
        repeatPermille: [1000, 500, 250],
        repeatsBuildCombo: false,
        barrelBasePoints: 150,
        barrelPointsPerSecond: 100,
        barrelComboMoves: 2,
        trickFamilies: [
            "check turn": "snap", "snap": "snap", "big hack": "snap",
            "wrap": "wrap", "full wrap": "wrap", "power wrap": "wrap",
            "cutback": "cutback", "roundhouse": "cutback", "power roundhouse": "cutback",
            "carve": "carve", "power carve": "carve",
            "floater": "floater",
            "pop": "air", "air": "air", "big spin": "air",
        ],
        goalsPerRun: 3,
        goals: [
            Goal(id: "score_800", kind: .score, target: 800, text: "SCORE 800 IN ONE RUN"),
            Goal(id: "score_2000", kind: .score, target: 2_000, text: "SCORE 2,000 IN ONE RUN", minStars: 3),
            Goal(id: "score_4000", kind: .score, target: 4_000, text: "SCORE 4,000 IN ONE RUN", minStars: 9),
            Goal(id: "mult_2", kind: .multiplier, target: 2, text: "REACH X2"),
            Goal(id: "mult_3", kind: .multiplier, target: 3, text: "REACH X3", minStars: 3),
            Goal(id: "mult_5", kind: .multiplier, target: 5, text: "REACH X5", minStars: 9),
            Goal(id: "variety_3", kind: .variety, target: 3, text: "LAND 3 DIFFERENT MOVES IN ONE COMBO"),
            Goal(id: "variety_5", kind: .variety, target: 5, text: "LAND 5 DIFFERENT MOVES IN ONE COMBO", minStars: 6),
            Goal(id: "snap_3", kind: .family, target: 3, family: "snap", text: "LAND 3 SNAPS"),
            Goal(id: "cutback_2", kind: .family, target: 2, family: "cutback", text: "LAND 2 CUTBACKS"),
            Goal(id: "floater_1", kind: .family, target: 1, family: "floater", text: "LAND A FLOATER"),
            Goal(id: "air_1", kind: .family, target: 1, family: "air", text: "LAND AN AIR", minStars: 3),
            Goal(id: "air_3", kind: .family, target: 3, family: "air", text: "LAND 3 AIRS", minStars: 12),
            Goal(id: "barrel_1500", kind: .barrel, target: 1_500, text: "GET BARRELED FOR 1.5 SECONDS", minStars: 3),
            Goal(id: "barrel_3000", kind: .barrel, target: 3_000, text: "GET BARRELED FOR 3 SECONDS", minStars: 12),
            Goal(id: "clean_6", kind: .clean, target: 6, text: "LAND 6 MOVES WITHOUT A WIPEOUT"),
            Goal(id: "clean_15", kind: .clean, target: 15, text: "LAND 15 MOVES WITHOUT A WIPEOUT", minStars: 9),
        ],
        unlocks: [
            Unlock(board: "shortboard", stars: 0),
            Unlock(board: "fish", stars: 3),
            Unlock(board: "longboard", stars: 7),
            Unlock(board: "midlength", stars: 12),
            Unlock(board: "gun", stars: 18),
        ])

    /// Reads data/arcade.json; anything missing or broken falls back to the built-in standard.
    public static func load(_ data: Data?) -> ArcadeConfig {
        guard let d = data, let c = try? JSONDecoder().decode(ArcadeConfig.self, from: d) else { return .standard }
        return c
    }

    /// The pool a run draws from: unlocked by `stars`, and goals in `done` (already completed in earlier runs) left
    /// out while enough kinds remain without them, so players meet new goals first.
    func eligibleGoals(stars: Int, done: Set<String>) -> [Goal] {
        let open = goals.filter { ($0.minStars ?? 0) <= stars }
        let fresh = open.filter { !done.contains($0.id) }
        return Set(fresh.map(\.kind)).count >= goalsPerRun ? fresh : open
    }
}

// MARK: - Goal draw

/// SplitMix64: a tiny, fixed pseudo-random sequence, so a seed draws the same goals on every device and in tests.
struct SplitMix64 {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    /// 0 ..< n, n > 0.
    mutating func below(_ n: Int) -> Int { Int(next() % UInt64(n)) }
}

public enum ArcadeGoals {
    /// `config.goalsPerRun` goals for a run, never two of the same kind: the eligible pool shuffled by `seed`, then
    /// the first goal of each kind not taken yet. Fewer than goalsPerRun only if the pool has fewer kinds.
    public static func draw(seed: UInt64, config: ArcadeConfig, totalStars: Int = 0, done: Set<String> = []) -> [ArcadeConfig.Goal] {
        var pool = config.eligibleGoals(stars: totalStars, done: done)
        var rng = SplitMix64(seed: seed)
        if pool.count > 1 {
            for i in stride(from: pool.count - 1, to: 0, by: -1) { pool.swapAt(i, rng.below(i + 1)) }
        }
        var out: [ArcadeConfig.Goal] = [], kinds = Set<ArcadeConfig.Goal.Kind>()
        for g in pool where out.count < config.goalsPerRun && !kinds.contains(g.kind) {
            out.append(g); kinds.insert(g.kind)
        }
        return out
    }
}

// MARK: - Events

/// What just happened, for the arcade feel (pop-up text, rising combo pitch, multiplier flash, goal pop-up). Within
/// one call events come in this order: a combo dropped by the clock, then the move's multiplierUp and points, then
/// goalDone in the run's goal order, then runOver.
public enum ArcadeEvent: Equatable {
    public enum DropReason: Equatable { case timeout, wipeout }
    /// A move paid `points` (already multiplied) at `multiplier`; `combo` is the combo length after it.
    case points(Int, multiplier: Int, trick: String, combo: Int)
    /// The multiplier just stepped up to this (the move that reached the threshold plays at it).
    case multiplierUp(Int)
    /// The combo ended; it had `moves` moves.
    case comboDropped(DropReason, moves: Int)
    case goalDone(String)
    case runOver(finalScore: Int)
}

/// One goal's state for the goal list.
public struct ArcadeGoalStatus: Equatable {
    public let goal: ArcadeConfig.Goal
    /// Best value toward the target so far this run (score, multiplier, different moves in a combo, family moves,
    /// longest barrel ms, moves without a wipeout).
    public let current: Int
    public let done: Bool
    public var progress: Double { goal.target > 0 ? min(1, Double(current) / Double(goal.target)) : 1 }
}

// MARK: - The run

/// One arcade run. Time is the app's riding clock in ms, rising from 0 at the start of the run; the app decides what
/// counts as riding (paddling and menus should not). Calls with a time earlier than the last one are treated as
/// happening at the last time. Once the run is over every input is ignored.
public struct ArcadeRun: Equatable {
    public let config: ArcadeConfig
    public let goals: [ArcadeConfig.Goal]

    public private(set) var score = 0
    /// The riding clock as last reported.
    public private(set) var nowMs = 0
    /// Time taken off by wipeouts.
    public private(set) var penaltyMs = 0
    public private(set) var isOver = false

    /// Moves in the current combo (a barrel counts as barrelComboMoves); 0 = no combo.
    public private(set) var comboMoves = 0
    public private(set) var multiplier = 1
    public private(set) var bestMultiplier = 1
    /// Riding time of the last landed move (nil: no combo running).
    public private(set) var lastMoveMs: Int?
    private var lastTrick: String?
    private var repeats = 0
    private var comboTricks = Set<String>()

    public private(set) var bestVariety = 0
    public private(set) var familyCounts: [String: Int] = [:]
    public private(set) var longestBarrelMs = 0
    public private(set) var cleanMoves = 0
    public private(set) var bestClean = 0
    public private(set) var wipeouts = 0
    public private(set) var movesLanded = 0

    /// Goal ids completed this run, in completion order.
    public private(set) var completedGoals: [String] = []

    /// A run with goals drawn from `seed` (see ArcadeGoals.draw).
    public init(seed: UInt64, config: ArcadeConfig = .standard, totalStars: Int = 0, done: Set<String> = []) {
        self.init(goals: ArcadeGoals.draw(seed: seed, config: config, totalStars: totalStars, done: done), config: config)
    }

    /// A run with these goals (tests, replays, a daily challenge).
    public init(goals: [ArcadeConfig.Goal], config: ArcadeConfig = .standard) {
        self.config = config; self.goals = goals
    }

    // MARK: Reading (never changes the run)

    public var finalScore: Int { score }
    public var starsEarned: Int { completedGoals.count }

    /// Riding time left at `atMs` (never below 0).
    public func timeLeftMs(atMs: Int) -> Int {
        isOver ? 0 : max(0, config.runMs - penaltyMs - max(atMs, nowMs))
    }

    /// The HUD's combo bar: 1 just after a move, falling to 0 when the combo would drop. 0 with no combo.
    public func comboMeter(atMs: Int) -> Double {
        guard !isOver, let last = lastMoveMs, comboMoves > 0, config.comboTimeoutMs > 0 else { return 0 }
        let left = last + config.comboTimeoutMs - max(atMs, nowMs)
        return max(0, min(1, Double(left) / Double(config.comboTimeoutMs)))
    }

    public var goalStatus: [ArcadeGoalStatus] {
        goals.map { g in ArcadeGoalStatus(goal: g, current: current(g), done: completedGoals.contains(g.id)) }
    }

    private func current(_ g: ArcadeConfig.Goal) -> Int {
        switch g.kind {
        case .score: return score
        case .multiplier: return bestMultiplier
        case .variety: return bestVariety
        case .family: return familyCounts[g.family ?? "", default: 0]
        case .barrel: return longestBarrelMs
        case .clean: return bestClean
        }
    }

    // MARK: Input

    /// Moves the clock to `toMs`: the combo drops if its time ran out, the run ends at runSeconds (less wipeout time).
    @discardableResult
    public mutating func advance(toMs: Int) -> [ArcadeEvent] {
        var ev: [ArcadeEvent] = []
        tick(to: toMs, &ev)
        return ev
    }

    /// A maneuver or air landed, with the rules' points for it in milli (SurfCore `trick_scored` pointsMilli).
    @discardableResult
    public mutating func landed(trick: String, pointsMilli: Int, atMs: Int) -> [ArcadeEvent] {
        var ev: [ArcadeEvent] = []
        tick(to: atMs, &ev)
        guard !isOver else { return ev }
        let isRepeat = trick == lastTrick
        repeats = isRepeat ? repeats + 1 : 0
        let table = config.repeatPermille.isEmpty ? [1000] : config.repeatPermille
        let factor = table[min(repeats, table.count - 1)]
        let base = max(config.minMovePoints, max(0, pointsMilli) * factor / (1000 * max(1, config.milliPerPoint)))
        land(trick: trick, base: base, moves: isRepeat && !config.repeatsBuildCombo ? 0 : 1, &ev)
        return ev
    }

    /// A barrel ridden out (counts once, when the player comes out of it), held `heldMs`.
    @discardableResult
    public mutating func barrel(heldMs: Int, atMs: Int) -> [ArcadeEvent] {
        var ev: [ArcadeEvent] = []
        tick(to: atMs, &ev)
        guard !isOver else { return ev }
        let held = max(0, heldMs)
        longestBarrelMs = max(longestBarrelMs, held)
        repeats = 0
        let base = config.barrelBasePoints + config.barrelPointsPerSecond * held / 1000
        land(trick: ArcadeConfig.barrelTrick, base: base, moves: max(1, config.barrelComboMoves), &ev)
        return ev
    }

    /// The surfer fell: the combo and the clean streak reset, and wipeoutCostMs comes off the clock.
    @discardableResult
    public mutating func wipeout(atMs: Int) -> [ArcadeEvent] {
        var ev: [ArcadeEvent] = []
        tick(to: atMs, &ev)
        guard !isOver else { return ev }
        wipeouts += 1
        cleanMoves = 0
        dropCombo(.wipeout, &ev)
        penaltyMs += max(0, config.wipeoutCostMs)
        if nowMs + penaltyMs >= config.runMs { end(&ev) }
        return ev
    }

    // MARK: Rules

    private mutating func tick(to t: Int, _ ev: inout [ArcadeEvent]) {
        guard !isOver else { return }
        let to = max(t, nowMs)
        let endAt = config.runMs - penaltyMs
        if let last = lastMoveMs, comboMoves > 0 {
            let dropAt = last + config.comboTimeoutMs
            // The run ending first just ends it; a drop at the same moment as a new move happens before the move.
            if dropAt < endAt && dropAt <= to { dropCombo(.timeout, &ev) }
        }
        nowMs = to
        if nowMs >= endAt { end(&ev) }
    }

    /// Scores a move: the combo grows by `moves`, the multiplier steps first (so the move that reaches a threshold
    /// already plays at the new multiplier, which is what makes "x2!" feel earned), then the points land.
    private mutating func land(trick: String, base: Int, moves: Int, _ ev: inout [ArcadeEvent]) {
        comboMoves += moves
        lastMoveMs = nowMs
        lastTrick = trick
        let m = min(config.maxMultiplier, config.multiplier(forComboMoves: comboMoves))
        if m > multiplier { ev.append(.multiplierUp(m)) }
        multiplier = m
        bestMultiplier = max(bestMultiplier, m)
        let pts = base * m
        score += pts
        ev.append(.points(pts, multiplier: m, trick: trick, combo: comboMoves))

        movesLanded += 1
        comboTricks.insert(trick)
        bestVariety = max(bestVariety, comboTricks.count)
        familyCounts[config.family(of: trick), default: 0] += 1
        cleanMoves += 1
        bestClean = max(bestClean, cleanMoves)
        checkGoals(&ev)
    }

    private mutating func dropCombo(_ why: ArcadeEvent.DropReason, _ ev: inout [ArcadeEvent]) {
        if comboMoves > 0 { ev.append(.comboDropped(why, moves: comboMoves)) }
        comboMoves = 0; multiplier = 1; lastMoveMs = nil; lastTrick = nil; repeats = 0; comboTricks = []
    }

    private mutating func checkGoals(_ ev: inout [ArcadeEvent]) {
        for g in goals where !completedGoals.contains(g.id) && current(g) >= g.target {
            completedGoals.append(g.id)
            ev.append(.goalDone(g.id))
        }
    }

    private mutating func end(_ ev: inout [ArcadeEvent]) {
        guard !isOver else { return }
        isOver = true
        comboMoves = 0; multiplier = 1; lastMoveMs = nil
        ev.append(.runOver(finalScore: score))
    }
}
