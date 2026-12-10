// The progression tables added with the Career and Free Surf loop (owner decisions 2026-12-08), read from
// data/progression.json. Numbers are permille (1000 = x1.0) so the maths stays in integers.
import Foundation

public struct EarnedBoard: Decodable, Equatable {
    public struct When: Decodable, Equatable {
        /// Earned when every contest of this Career tier is cleared.
        public let careerTierComplete: Int?
        /// Earned on reaching this level.
        public let level: Int?
    }
    public let design: BoardDesign
    public let rarity: Rarity
    public let when: When
    public let label: String
}

/// Past the level cap: unlimited Legend levels that pay coins, a Legend pack every few levels and badges, never tokens.
public struct LegendRules: Decodable, Equatable {
    public let xpPerLevel: Int
    public let coinsPerLevel: Int
    public let packEvery: Int
    public let pack: String
    public let badgesAt: [Int]
}

/// Pay by the break's Career tier (index 0 = tier 1).
public struct TierPay: Decodable, Equatable {
    public let xp: [Int]
    public let coins: [Int]

    public func xp(tier: Int) -> Int { xp[min(max(tier, 1), xp.count) - 1] }
    public func coins(tier: Int) -> Int { coins[min(max(tier, 1), coins.count) - 1] }
}

/// The Free Surf streak: steps x1 to x5, what each pays, and which outcomes grow, hold or reset it.
public struct StreakRules: Decodable, Equatable {
    public let labels: [String]
    public let sessionScorePermille: [Int]
    public let xpBonusPermille: [Int]
    public let coinMultPermille: [Int]
    public let growAtScoreMilli: Int
    public let setWaveEveryGrowingWaves: Int
    public let grow: [String]
    public let reset: [String]
    public let hold: [String]

    public var maxStep: Int { labels.count - 1 }
    func clamp(_ step: Int) -> Int { min(max(step, 0), maxStep) }
}

public struct BonusCaps: Decodable, Equatable {
    public let xpBonusMaxPermille: Int
    public let coinMultMaxPermille: Int
}

/// Something to do: a daily goal, a Career challenge. `scope` "wave" means the target must be reached on one wave.
public struct Goal: Decodable, Equatable, Hashable {
    public let kind: String
    public let target: Int
    public let scoreMilli: Int?
    public let maneuver: String?
    public let scope: String?
    public let boardClass: String?
    public let minBreakTier: Int?
}

public struct DailyGoal: Decodable, Equatable {
    public let id: String
    public let label: String
    public let goal: Goal

    enum Keys: String, CodingKey { case id, label }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        goal = try Goal(from: decoder)
    }
}

public struct DailyGoalRules: Decodable, Equatable {
    public let count: Int
    public let xpEach: Int
    public let coinsEach: Int
    public let pool: [DailyGoal]
}

/// One reward on the level track or a Career prize.
public struct TrackReward: Decodable, Equatable {
    /// cosmetic, pack, styleTrial, board, title, milestone
    public let kind: String
    public let rarity: Rarity?
    /// For cosmetics: the first of these the player does not own yet.
    public let choose: [String]?
    public let pack: String?
    public let count: Int?
    public let style: String?
    public let sessions: Int?
    public let design: BoardDesign?
    public let id: String?
    public let label: String?
}

public struct LevelTrack: Decodable, Equatable {
    /// Coins paid instead of a cosmetic the player already owns, by rarity.
    public let fallbackCoins: [String: Int]
    /// Level (as a string key) to its rewards.
    public let levels: [String: [TrackReward]]

    public func rewards(at level: Int) -> [TrackReward] { levels[String(level)] ?? [] }
}

/// A signature perk a stat rank switches on (owner 2026-12-08: rank 5 and rank 10).
public struct Perk: Decodable, Equatable {
    public let stat: String
    public let rank: Int
    public let id: String
    public let label: String
    public let blurb: String
}

public struct MasteryRules: Decodable, Equatable {
    public let fromLevel: Int
    public let wavesPerRank: Int
    public let classRanks: Int
    public let styleRanks: Int
    /// Completed waves needed for each rank in turn (rank 1 first), so later ranks take longer and mastery keeps
    /// paying through the late game (2026-12-10 pacing pass). When set, it replaces `wavesPerRank` and its count caps
    /// both tracks unless `classRanks`/`styleRanks` are lower.
    public let rankWaves: [Int]?
    /// Coins paid with each new rank.
    public let coinsPerRank: Int?

    /// The rank `waves` completed waves earn on a track capped at `most` ranks.
    public func rank(waves: Int, most: Int) -> Int {
        guard let steps = rankWaves, !steps.isEmpty else { return min(most, waves / max(1, wavesPerRank)) }
        return min(most, steps.filter { waves >= $0 }.count)
    }
}
