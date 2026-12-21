// Which parts of the game the player sees (owner, 2026-12-11: "Simplified product direction: Lower Trestles").
//
// The immediate game is free surfing at one break: Play Now, My Quiver, My Surfer, Settings. Career, contests, XP,
// skills, coins, packs, the shop, progression unlocks and extra breaks are paused, not deleted: their code, data and
// the player's saved progress stay as they are, and each comes back by flipping its switch in data/product_scope.json.
// A missing or unreadable file means the full game (every switch on), so old builds and tests keep working.
import Foundation

public struct ProductScope: Equatable, Codable {
    /// The paused systems. `true` = the player sees and uses it.
    public struct Systems: Equatable, Codable {
        public var career: Bool
        public var contests: Bool
        public var xp: Bool
        /// Skill tokens, stat ranks and the SKILLS tab. Off: every ride uses the rank-0 surfer stats.
        public var attributes: Bool
        public var currency: Bool
        public var packs: Bool
        public var shop: Bool
        /// Animations, turns and styles that ranks or levels open. Off: everything is open.
        public var progressionUnlocks: Bool
        public var dailyGoals: Bool
        /// Breaks other than `playBreak` in the break picker.
        public var extraBreaks: Bool

        public init(career: Bool, contests: Bool, xp: Bool, attributes: Bool, currency: Bool, packs: Bool, shop: Bool,
                    progressionUnlocks: Bool, dailyGoals: Bool, extraBreaks: Bool) {
            self.career = career; self.contests = contests; self.xp = xp; self.attributes = attributes; self.currency = currency
            self.packs = packs; self.shop = shop; self.progressionUnlocks = progressionUnlocks; self.dailyGoals = dailyGoals
            self.extraBreaks = extraBreaks
        }

        public static let all = Systems(career: true, contests: true, xp: true, attributes: true, currency: true, packs: true,
                                        shop: true, progressionUnlocks: true, dailyGoals: true, extraBreaks: true)
        public static let none = Systems(career: false, contests: false, xp: false, attributes: false, currency: false, packs: false,
                                         shop: false, progressionUnlocks: false, dailyGoals: false, extraBreaks: false)
    }

    public var id: String
    public var systems: Systems
    /// Every board class, board design, wearable and riding style is the player's to use (development and beta).
    public var allContentFree: Bool
    /// The break Play Now surfs.
    public var playBreak: String
    public var playBreakName: String
    /// Surfed instead while `playBreak` has no wave data in this build (shown under its own name, never renamed).
    public var fallbackBreak: String
    /// Kept for regression tests and later, never offered to the player.
    public var hiddenBreaks: [String]

    public init(id: String, systems: Systems, allContentFree: Bool, playBreak: String, playBreakName: String,
                fallbackBreak: String, hiddenBreaks: [String]) {
        self.id = id; self.systems = systems; self.allContentFree = allContentFree; self.playBreak = playBreak
        self.playBreakName = playBreakName; self.fallbackBreak = fallbackBreak; self.hiddenBreaks = hiddenBreaks
    }

    /// The full game as built before 2026-12-11 (every system on, Newport). Used when the scope file is missing.
    public static let fullGame = ProductScope(id: "full_game", systems: .all, allContentFree: false, playBreak: "newport",
                                              playBreakName: "Newport", fallbackBreak: "newport", hiddenBreaks: [])

    /// Free surfing at the one play break with everything free (the 2026-12-11 direction; shown as "The Point", owner
    /// 2026-12-20: no real spot name on screen). Matches data/product_scope.json.
    public static let freeSurfBeta = ProductScope(id: "free_surf_beta", systems: .none, allContentFree: true,
                                                  playBreak: "lower_trestles", playBreakName: "The Point",
                                                  fallbackBreak: "newport", hiddenBreaks: ["newport"])

    /// The free-surf product: one break, no meta screens. True when Career and the shop are both paused.
    public var isFreeSurfOnly: Bool { !systems.career && !systems.shop }

    /// Anything that pays or shows XP, levels or coins.
    public var showsProgression: Bool { systems.xp || systems.currency }

    /// The break to surf, given the breaks with wave data in this build.
    public func surfBreak(playable: Set<String>) -> String {
        playable.contains(playBreak) || playable.isEmpty ? playBreak : fallbackBreak
    }

    /// Reads data/product_scope.json. Nil data or a file that does not parse: the full game.
    public static func load(_ data: Data?) -> ProductScope {
        guard let d = data, let s = try? JSONDecoder().decode(File.self, from: d) else { return .fullGame }
        return s.scope
    }

    /// The JSON file: the scope plus notes for people.
    struct File: Decodable {
        let scope: ProductScope
        enum CodingKeys: String, CodingKey { case id, systems, allContentFree, playBreak, playBreakName, fallbackBreak, hiddenBreaks }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            scope = ProductScope(id: try c.decode(String.self, forKey: .id), systems: try c.decode(Systems.self, forKey: .systems),
                                 allContentFree: try c.decode(Bool.self, forKey: .allContentFree),
                                 playBreak: try c.decode(String.self, forKey: .playBreak),
                                 playBreakName: try c.decode(String.self, forKey: .playBreakName),
                                 fallbackBreak: try c.decode(String.self, forKey: .fallbackBreak),
                                 hiddenBreaks: try c.decode([String].self, forKey: .hiddenBreaks))
        }
    }

    /// The tabs My Surfer shows.
    public var surferTabs: [SurferTab] { SurferTab.allCases.filter { $0 != .attributes || systems.attributes } }
}

/// One personal record and whether this session just set it.
public struct PersonalBest: Equatable {
    public let label: String
    public let value: String
    public let isNew: Bool
    public init(label: String, value: String, isNew: Bool) { self.label = label; self.value = value; self.isNew = isNew }
}

/// The player's records at the play break, as the game saved them before this session, and what the session did.
public struct PersonalBests: Equatable, Codable {
    public var bestWaveMilli: Int
    public var bestSessionMilli: Int
    public var mostWaves: Int
    public var bestStreak: Int
    public init(bestWaveMilli: Int = 0, bestSessionMilli: Int = 0, mostWaves: Int = 0, bestStreak: Int = 0) {
        self.bestWaveMilli = bestWaveMilli; self.bestSessionMilli = bestSessionMilli; self.mostWaves = mostWaves; self.bestStreak = bestStreak
    }

    /// The records after `ledger`, compared with `self` (the records before it). A record only counts as new when the
    /// session beat a record that existed (the first session sets every record and says so once, on the best wave).
    public func lines(after l: SessionLedger) -> [PersonalBest] {
        let wave = max(bestWaveMilli, l.bestWaveMilli), session = max(bestSessionMilli, l.sessionScoreMilli)
        let waves = max(mostWaves, l.count), streak = max(bestStreak, l.longestStreak)
        return [
            PersonalBest(label: "BEST WAVE", value: Format.score(wave), isNew: l.bestWaveMilli > bestWaveMilli && l.bestWaveMilli > 0),
            PersonalBest(label: "BEST SESSION", value: Format.points(session),
                         isNew: bestSessionMilli > 0 && l.sessionScoreMilli > bestSessionMilli),
            PersonalBest(label: "MOST WAVES", value: "\(waves)", isNew: mostWaves > 0 && l.count > mostWaves),
            PersonalBest(label: "LONGEST STREAK", value: "\(streak)", isNew: bestStreak > 0 && l.longestStreak > bestStreak),
        ]
    }
}
