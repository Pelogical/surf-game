// The numbers for progression, read from data/progression.json. All provisional; see that file's notes.
import Foundation

/// A board as a design: its class (which decides how it rides) and the parts that are looks only.
/// Part names are the ids in art/boards/index.json with spaces as underscores.
public struct BoardDesign: Codable, Hashable {
    public let cls: String
    public let nose: String
    public let tail: String
    public let graphic: String
    /// Index into art/boards/index.json `schemes`. Free to change on Common, Uncommon and Rare boards only.
    public var scheme: Int

    public init(cls: String, nose: String, tail: String, graphic: String, scheme: Int) {
        self.cls = cls; self.nose = nose; self.tail = tail; self.graphic = graphic; self.scheme = scheme
    }
}

public enum Rarity: String, Codable, CaseIterable {
    case common, uncommon, rare, epic, legendary
    /// Decided: colour switching is free on Common, Uncommon and Rare; Epic and Legendary keep one scheme.
    public var colourFree: Bool { self == .common || self == .uncommon || self == .rare }
}

public struct ProgressionRules: Decodable, Equatable {
    public struct Stat: Decodable, Equatable {
        public let id: String
        public let label: String
        /// The rules stat this rank feeds: skill, speed or style (data/free.json `surfer`).
        public let simStat: String
        public let blurb: String
    }
    public struct Ride: Decodable, Equatable {
        public let xpBase: [String: Int]
        public let xpPerScorePoint: Int
        public let coinsBase: [String: Int]
        public let coinsPerScorePoint: Int
        public let scoreCapPoints: Int
        /// The most coins one wave can pay, whatever the multipliers (owner 2026-12-08: 30).
        public let coinsPerWaveCap: Int?
        /// Practice pays this share (permille).
        public let practicePayPermille: Int?
        /// A clean finish only pays its clean base (and counts as a clean finish) when the wave score reaches this
        /// (milli). Below it the ride pays the default base: the assistance carried the board, the player did not
        /// surf it (Operation One More Wave 1.15). Absent: every clean finish pays the clean base.
        public let earnedMinScoreMilli: Int?
        /// Outcomes that pay the unearned base below earnedMinScoreMilli. Absent: the clean finishes only. "foam" belongs
        /// here once a lifted thumb is released under the pocket drive: a hands-off board then falls behind into the foam.
        public let unearnedOutcomes: [String]?
        /// The outcome a ride is paid as: a clean finish (or a drift into the foam) nobody surfed pays as "unearned".
        public func paidOutcome(_ outcome: String, scoreMilli: Int) -> String {
            let gated = unearnedOutcomes ?? ["completed", "closeout", "kick_out"]
            guard let min = earnedMinScoreMilli, scoreMilli < min, gated.contains(outcome) else { return outcome }
            return xpBase["unearned"] != nil ? "unearned" : "default"
        }
        /// Maps the gameplay rules' raw ride points onto the 0-10 wave score every meta system and the HUD use
        /// (piecewise linear `[raw, wave]` milli pairs). Absent: raw points are already the wave score.
        public let waveScale: [[Int]]?

        /// The 0-10 wave score (milli) for a ride's raw points (milli). Monotonic; capped at the last key.
        public func waveMilli(_ rawMilli: Int) -> Int {
            guard let keys = waveScale, let first = keys.first, keys.allSatisfy({ $0.count == 2 }) else { return max(0, rawMilli) }
            let raw = max(0, rawMilli)
            if raw <= first[0] { return first[1] }
            for i in 1..<keys.count where raw <= keys[i][0] {
                let (x0, y0, x1, y1) = (keys[i - 1][0], keys[i - 1][1], keys[i][0], keys[i][1])
                return x1 == x0 ? y1 : y0 + (raw - x0) * (y1 - y0) / (x1 - x0)
            }
            return keys[keys.count - 1][1]
        }
    }

    public let levelCap: Int
    /// XP needed to go from level i+1 to i+2.
    public let xpToNext: [Int]
    public let stats: [Stat]
    public let maxRank: Int
    /// The rules value (1...10) for each rank 0...maxRank.
    public let rankToSim: [Int]
    public let styleBonusPermillePerRank: Int
    public let resetFreeBelowLevel: Int
    public let resetCostCoins: Int
    public let ride: Ride
    public let starterBoards: [BoardDesign]
    /// Every board class, in picker order (owner 2026-12-08: shortboard, fish, longboard free; midlength, gun earned).
    public let boardClasses: [String]
    /// Board classes earned by playing, never from packs.
    public let earnedBoards: [EarnedBoard]
    public let legend: LegendRules
    public let breakTierPayPermille: TierPay
    public let streak: StreakRules
    public let bonusCaps: BonusCaps
    public let dailyGoals: DailyGoalRules
    public let levelTrack: LevelTrack
    public let perks: [Perk]
    public let mastery: MasteryRules
    /// Outfits every player owns from the start.
    public let starterCosmetics: [String]?
    /// Better animations a stat rank unlocks for a speed tier (owner 2026-12-07: Style unlocks better animations).
    public let animationUnlocks: [AnimationUnlock]?

    public struct AnimationUnlock: Decodable, Equatable {
        public let animation: String
        public let stat: String
        public let rank: Int
        /// Speed tier it can be equipped in (0 small, 1 solid, 2 max).
        public let tier: Int
    }

    public static func load(_ url: URL) throws -> ProgressionRules {
        try JSONDecoder().decode(ProgressionRules.self, from: Data(contentsOf: url))
    }

    func xpNeeded(atLevel level: Int) -> Int? {
        level >= 1 && level < levelCap ? xpToNext[level - 1] : nil
    }
}
