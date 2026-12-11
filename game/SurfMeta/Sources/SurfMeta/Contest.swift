// Career contests (owner 2026-12-08): a timed heat against 3 AI rivals, priority, best two waves count, a five-judge
// panel that drops the high and low score. 1st or 2nd clears the stop. Rivals are seeded: the same seed always gives
// the same heat. Numbers in data/contests.json.
import Foundation

/// A small, fast, seedable generator with the same output on every platform.
public struct SplitMix64: Codable, Equatable {
    public private(set) var state: UInt64
    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// 0 ..< n
    public mutating func nextInt(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }

    /// [0, 1)
    public mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }

    /// A standard normal draw (Box-Muller).
    public mutating func gaussian() -> Double {
        let u1 = max(unit(), 1e-12), u2 = unit()
        return (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
    }
}

public struct ContestRules: Decodable, Equatable {
    public struct Judging: Decodable, Equatable {
        public struct Band: Decodable, Equatable { public let fromMilli: Int; public let label: String }
        public struct Scale: Decodable, Equatable { public let maxMilli: Int; public let stepMilli: Int; public let bands: [Band] }
        public let panel: Int
        public let dropHighLow: Bool
        public let judgeSpreadMilli: Int
        public let scale: Scale
        public let criteria: [String]
        public let countingWaves: Int
        public let tieBreak: [String]

        /// POOR ... EXCELLENT for a score.
        public func band(_ milli: Int) -> String { scale.bands.last { milli >= $0.fromMilli }?.label ?? "" }
    }
    public struct Format: Decodable, Equatable {
        public let tier: Int
        public let heatSeconds: Int
        public let rivals: Int
        public let maxWaves: Int
        public let fieldMeanShiftMilli: Int
    }
    public struct Rival: Decodable, Equatable {
        public let id: String
        public let name: String
        public let stance: String
        public let board: String
        /// Lowest and highest tier they surf in.
        public let tiers: [Int]
        public let meanMilli: Int
        public let spreadMilli: Int
        /// Fewest and most waves they ride in a heat.
        public let waves: [Int]
        public let specialty: String
        /// One line of personality for the contest card.
        public let bio: String?
    }
    public struct Rewards: Decodable, Equatable {
        public let clearXp: [Int]
        public let clearCoins: [Int]
        public let firstPlacePermille: Int
        public let repeatClearPermille: Int
    }
    public struct Challenges: Decodable, Equatable {
        public let xpEach: [Int]
        public let perBreakByTier: [Int]
        public let breaks: [String: [Challenge]]
        public func xp(tier: Int) -> Int { xpEach[min(max(tier, 1), xpEach.count) - 1] }
    }

    public let judging: Judging
    public let formats: [Format]
    public let rivals: [Rival]
    public let rewards: Rewards
    public let challenges: Challenges

    public static func load(_ url: URL) throws -> ContestRules {
        try JSONDecoder().decode(ContestRules.self, from: Data(contentsOf: url))
    }

    public func format(tier: Int) -> Format { formats.first { $0.tier == tier } ?? formats[formats.count - 1] }
}

public struct Challenge: Decodable, Equatable {
    public let id: String
    public let label: String
    public let goal: Goal
}

/// The five judges' scores for one wave, and the final score (high and low dropped, the rest averaged).
public struct JudgedWave: Codable, Equatable {
    public let judges: [Int]
    public let finalMilli: Int

    public static func judge(_ rawMilli: Int, rules: ContestRules.Judging, rng: inout SplitMix64) -> JudgedWave {
        let top = rules.scale.maxMilli, step = max(1, rules.scale.stepMilli * 10)
        let raw = min(max(0, rawMilli), top)
        // A ride the rules score as perfect stays perfect; judges only disagree below it.
        let judges: [Int] = (0..<rules.panel).map { _ in
            if raw >= top { return top }
            let j = Double(raw) + rng.gaussian() * Double(rules.judgeSpreadMilli)
            let snapped = Int((j / Double(step)).rounded()) * step
            return min(max(0, snapped), top - step)
        }
        var counted = judges.sorted()
        if rules.dropHighLow, counted.count > 2 { counted = Array(counted.dropFirst().dropLast()) }
        let mean = counted.reduce(0, +) / max(1, counted.count)
        let final = mean / rules.scale.stepMilli * rules.scale.stepMilli
        return JudgedWave(judges: judges, finalMilli: final)
    }
}

/// A Career stop's own contest set-up (data/campaign.json `contest`), over its tier's format. What makes two stops at
/// the same break different contests: heat length, wave count, a named field whose specialties the day favours, and
/// how high the field scores.
public struct StopContest: Decodable, Equatable {
    public let heatSeconds: Int?
    public let maxWaves: Int?
    /// Added to every rival's mean (milli): the judging bar of the event.
    public let fieldMeanShiftMilli: Int?
    /// A fixed field (rival ids), drawn in this order; nil = drawn from the tier's pool.
    public let rivals: [String]?
    /// Rival specialties the conditions suit ("tubes", "airs"...): those rivals score `favorBonusMilli` more.
    public let favors: [String]?
    public let favorBonusMilli: Int?
    /// One line for the contest card ("Dawn barrels on the south side. Nalu lives for these.").
    public let headline: String?

    public init(heatSeconds: Int? = nil, maxWaves: Int? = nil, fieldMeanShiftMilli: Int? = nil, rivals: [String]? = nil,
                favors: [String]? = nil, favorBonusMilli: Int? = nil, headline: String? = nil) {
        self.heatSeconds = heatSeconds; self.maxWaves = maxWaves; self.fieldMeanShiftMilli = fieldMeanShiftMilli
        self.rivals = rivals; self.favors = favors; self.favorBonusMilli = favorBonusMilli; self.headline = headline
    }
}

/// One heat. Competitor 0 is the player. The clock runs in heat seconds; the app advances it and reports the
/// player's waves, and rival rides happen on their seeded schedule.
public struct Heat: Codable, Equatable {
    public struct Competitor: Codable, Equatable {
        public let id: String
        public let name: String
        public let isPlayer: Bool
        public var waves: [JudgedWave] = []

        /// Best `counting` wave scores added up.
        public func total(counting: Int) -> Int { waves.map(\.finalMilli).sorted(by: >).prefix(counting).reduce(0, +) }
        public func best(_ n: Int) -> Int { let s = waves.map(\.finalMilli).sorted(by: >); return n < s.count ? s[n] : 0 }
    }
    public struct RivalRide: Codable, Equatable {
        public let atSec: Int
        public let competitor: Int
        public let wave: JudgedWave
    }
    public struct Standing: Equatable {
        public let competitor: Int
        public let name: String
        public let totalMilli: Int
        public let bestMilli: Int
        public let place: Int
    }
    public enum Event: Equatable {
        case rivalRode(competitor: Int, scoreMilli: Int)
        case horn
    }

    public let breakId: String
    public let tier: Int
    public let seconds: Int
    public let maxWaves: Int
    public let counting: Int
    public private(set) var competitors: [Competitor]
    public private(set) var schedule: [RivalRide]
    /// Competitor indices, first has priority.
    public private(set) var priority: [Int]
    public private(set) var clock = 0
    private var rng: SplitMix64
    private var nextRide = 0

    /// Draws the field and the rivals' rides for a heat at `breakId` (Career tier `tier`).
    public init(breakId: String, tier: Int, seed: UInt64, rules: ContestRules, playerName: String = "YOU",
                stop: StopContest? = nil) {
        let f = rules.format(tier: tier)
        let heatSeconds = stop?.heatSeconds ?? f.heatSeconds, waveCap = stop?.maxWaves ?? f.maxWaves
        let shift = stop?.fieldMeanShiftMilli ?? f.fieldMeanShiftMilli
        self.breakId = breakId; self.tier = tier; seconds = heatSeconds; maxWaves = waveCap
        counting = rules.judging.countingWaves
        var r = SplitMix64(seed: seed)
        var field: [ContestRules.Rival] = []
        if let ids = stop?.rivals {
            field = ids.compactMap { id in rules.rivals.first { $0.id == id } }
        } else {
            var pool = rules.rivals.filter { $0.tiers.count == 2 && $0.tiers[0] <= tier && tier <= $0.tiers[1] }
            while field.count < f.rivals, !pool.isEmpty { field.append(pool.remove(at: r.nextInt(pool.count))) }
        }
        let favoured = Set(stop?.favors ?? []), bonus = stop?.favorBonusMilli ?? 500
        competitors = [Competitor(id: "player", name: playerName, isPlayer: true)]
            + field.map { Competitor(id: $0.id, name: $0.name, isPlayer: false) }
        var rides: [RivalRide] = []
        for (i, rv) in field.enumerated() {
            let lo = rv.waves.first ?? 3, hi = max(lo, rv.waves.last ?? lo)
            let n = min(waveCap, lo + r.nextInt(hi - lo + 1))
            let mean = rv.meanMilli + shift + (favoured.contains(rv.specialty) ? bonus : 0)
            for _ in 0..<n {
                let at = 10 + r.nextInt(max(1, heatSeconds - 20))
                let raw = Int(Double(mean) + r.gaussian() * Double(rv.spreadMilli))
                rides.append(RivalRide(atSec: at, competitor: i + 1,
                                       wave: JudgedWave.judge(min(raw, rules.judging.scale.maxMilli - 100), rules: rules.judging, rng: &r)))
            }
        }
        schedule = rides.sorted { ($0.atSec, $0.competitor) < ($1.atSec, $1.competitor) }
        var order = Array(0..<competitors.count)
        for i in stride(from: order.count - 1, to: 0, by: -1) { order.swapAt(i, r.nextInt(i + 1)) }
        priority = order
        rng = r
    }

    public var isOver: Bool { clock >= seconds }
    public var secondsLeft: Int { max(0, seconds - clock) }
    public var playerHasPriority: Bool { priority.first == 0 }
    public var playerWavesLeft: Int { max(0, maxWaves - competitors[0].waves.count) }

    /// Runs the clock to `sec`, returning the rival rides that happened (and the horn).
    @discardableResult
    public mutating func advance(to sec: Int) -> [Event] {
        guard !isOver else { return [] }
        let to = min(sec, seconds)
        var out: [Event] = []
        while nextRide < schedule.count, schedule[nextRide].atSec <= to {
            let ride = schedule[nextRide]
            competitors[ride.competitor].waves.append(ride.wave)
            toBack(ride.competitor)
            out.append(.rivalRode(competitor: ride.competitor, scoreMilli: ride.wave.finalMilli))
            nextRide += 1
        }
        clock = max(clock, to)
        if isOver { out.append(.horn) }
        return out
    }

    /// Records a wave the player rode, scored by the rules (`rawMilli`), then by the panel. Nil when the heat is over
    /// or the player has no waves left. Paddling for a wave and missing it also loses priority: call `playerMissed`.
    @discardableResult
    public mutating func recordPlayerWave(rawMilli: Int, rules: ContestRules) -> JudgedWave? {
        guard !isOver, playerWavesLeft > 0 else { return nil }
        let w = JudgedWave.judge(rawMilli, rules: rules.judging, rng: &rng)
        competitors[0].waves.append(w)
        toBack(0)
        return w
    }

    public mutating func playerMissed() { toBack(0) }

    private mutating func toBack(_ i: Int) {
        priority.removeAll { $0 == i }
        priority.append(i)
    }

    /// Places now: total of the best two, then best wave, then second wave; still level shares the place.
    public var standings: [Standing] {
        let rows = competitors.indices.map { i in (i, competitors[i].total(counting: counting), competitors[i].best(0), competitors[i].best(1)) }
        let sorted = rows.sorted { ($0.1, $0.2, $0.3, -$0.0) > ($1.1, $1.2, $1.3, -$1.0) }
        var out: [Standing] = []
        for (n, r) in sorted.enumerated() {
            let place: Int
            if let prev = out.last, let p = sorted.dropLast(sorted.count - n).last, (p.1, p.2, p.3) == (r.1, r.2, r.3) { place = prev.place }
            else { place = n + 1 }
            out.append(Standing(competitor: r.0, name: competitors[r.0].name, totalMilli: r.1, bestMilli: r.2, place: place))
        }
        return out
    }

    public var playerPlace: Int { standings.first { $0.competitor == 0 }?.place ?? competitors.count }

    /// The score the player needs on one wave to reach `place` (the HUD's "needs a 6.35"). 0 when already there,
    /// nil when one wave can't do it.
    public func playerNeeds(place: Int, maxMilli: Int = 10_000) -> Int? {
        if playerPlace <= place { return 0 }
        let me = competitors[0]
        let others = standings.filter { $0.competitor != 0 }
        guard place - 1 < others.count else { return 0 }
        let target = others[place - 1].totalMilli
        // One more wave replaces the player's lowest counting wave.
        let counted = me.waves.map(\.finalMilli).sorted(by: >).prefix(counting)
        let keep = counted.count < counting ? counted.reduce(0, +) : counted.dropLast().reduce(0, +)
        let need = target - keep + 10
        return need <= maxMilli ? max(10, need) : nil
    }

    /// Plays out a whole heat for the player with these rule scores, in order, spread over the clock. For simulations.
    public mutating func simulate(playerScores: [Int], rules: ContestRules) {
        let n = max(1, playerScores.count)
        for (i, s) in playerScores.enumerated() {
            advance(to: (i + 1) * seconds / (n + 1))
            recordPlayerWave(rawMilli: s, rules: rules)
        }
        advance(to: seconds)
    }
}
