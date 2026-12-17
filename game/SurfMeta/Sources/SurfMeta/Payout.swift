// What a wave, a contest, a goal or a level pays (owner decisions 2026-12-08): XP and coins from the score, raised by
// the streak and Style (additive, capped at +80% XP and 2.0x coins), scaled by the break's tier, at most 30 coins a
// wave. Level-ups give a token and the level track's items; past the cap XP fills Legend levels. Numbers in
// data/progression.json.
import Foundation

/// One finished ride, as the gameplay rules report it. Only `outcome` and `scoreMilli` are required.
public struct RideReport: Equatable {
    /// The rules' outcome id (completed, closeout, wipeout, fall_lip, foam, ...) or kick_out for an intentional exit.
    public var outcome: String
    /// The ride's score, 0...10 000 (a 10.0 is 10 000).
    public var scoreMilli: Int
    /// Maneuvers landed on this ride, by family (turn, air, barrel, ...). Feeds goals and challenges.
    public var maneuvers: [String: Int]
    public var barrels: Int
    public var boardClass: String
    /// The riding style package worn, for mastery. Nil when none.
    public var ridingStyle: String?
    public var setWave: Bool

    public init(outcome: String, scoreMilli: Int, maneuvers: [String: Int] = [:], barrels: Int = 0,
                boardClass: String = "shortboard", ridingStyle: String? = nil, setWave: Bool = false) {
        self.outcome = outcome; self.scoreMilli = scoreMilli; self.maneuvers = maneuvers; self.barrels = barrels
        self.boardClass = boardClass; self.ridingStyle = ridingStyle; self.setWave = setWave
    }
}

public enum PlayMode: String, Codable {
    /// Free Surf: streaks, goals and challenges count.
    case free
    /// A Career heat: no streak; goals count.
    case contest
    /// Practice: no streak, no goals, no challenges, reduced pay.
    case practice
}

public struct PayContext: Equatable {
    public var mode: PlayMode
    /// The break's Career tier, 1...4 (a break opened only by a pass pays at the highest cleared tier).
    public var breakTier: Int
    /// The streak step the wave was ridden at (0 = x1). Ignored outside Free Surf.
    public var streakStep: Int

    public init(mode: PlayMode, breakTier: Int, streakStep: Int = 0) {
        self.mode = mode; self.breakTier = breakTier; self.streakStep = streakStep
    }
}

/// Something the player was given, for the reward overlays. Coins and XP are also in the totals.
public enum Grant: Equatable {
    case level(Int)
    case legendLevel(Int)
    case badge(Int)
    case coins(Int, reason: String)
    case xp(Int, reason: String)
    case cosmetic(String, Rarity)
    case board(itemId: String, label: String)
    case packCredit(String, count: Int)
    case styleTrial(String, sessions: Int)
    case title(String)
    case milestone(String)
    case mastery(track: String, rank: Int)
    case dailyGoal(String)
    case challenge(String)
    case contestClear(breakId: String, place: Int)
    case contestPrize(String)
    case perfect10(String)
    case breakOpened(String)
}

public struct Payout: Equatable {
    public var xp = 0
    public var coins = 0
    public var levelsGained = 0
    public var newLevel = 1
    public var grants: [Grant] = []

    public init(xp: Int = 0, coins: Int = 0, levelsGained: Int = 0, newLevel: Int = 1, grants: [Grant] = []) {
        self.xp = xp; self.coins = coins; self.levelsGained = levelsGained; self.newLevel = newLevel; self.grants = grants
    }
}

/// Everything Career and the Free Surf loop keep in the save. New fields must be optional so older saves load.
public struct ProgressState: Codable, Equatable {
    public var legendLevel = 0
    /// XP toward the next Legend level.
    public var legendXp = 0
    /// Packs earned (level track, Legend levels, Perfect 10s) and not opened yet, by pack id. The pack flow opens them.
    public var packCredits: [String: Int] = [:]
    /// Free sessions of a riding style left, by style id.
    public var styleTrials: [String: Int] = [:]
    public var titles: [String] = []
    public var badges: [Int] = []
    /// Completed waves per mastery track ("class:fish", "style:drift").
    public var masteryWaves: [String: Int] = [:]
    /// Best streak step per break.
    public var bestStreak: [String: Int] = [:]
    public var bestSessionScoreMilli: [String: Int] = [:]
    public var career = CareerState()
    public var daily: DailyState?

    public init() {}
}

public struct CareerState: Codable, Equatable {
    /// Breaks whose contest was finished 1st or 2nd.
    public var cleared: [String] = []
    /// Breaks whose contest was won (trophy on the break card).
    public var wins: [String] = []
    public var heatsSurfed = 0
    /// Best heat total per break.
    public var bestHeatMilli: [String: Int] = [:]
    public var challengeProgress: [String: Int] = [:]
    public var challengesDone: [String] = []
    /// Breaks whose Perfect 10 prestige rewards were paid.
    public var perfectRewarded: [String] = []
    /// Breaks announced as open, so each opening shows once.
    public var opened: [String] = []

    public init() {}
}

extension PlayerProfile {
    public var prog: ProgressState {
        get { progress ?? ProgressState() }
        set { progress = newValue }
    }

    // MARK: pay a ride

    /// The XP bonus and coin multiplier (permille) a wave gets: streak and Style added, then capped.
    public func bonuses(streakStep: Int, rules: ProgressionRules) -> (xpBonus: Int, coinMult: Int) {
        let s = rules.streak.clamp(streakStep)
        let style = rank("style") * rules.styleBonusPermillePerRank
        return (min(rules.bonusCaps.xpBonusMaxPermille, rules.streak.xpBonusPermille[s] + style),
                min(rules.bonusCaps.coinMultMaxPermille, rules.streak.coinMultPermille[s] + style))
    }

    /// Pays one ride. The streak only counts in Free Surf; a reset outcome pays its raw points (the caller passes 0).
    @discardableResult
    public mutating func pay(_ ride: RideReport, context: PayContext, rules: ProgressionRules) -> Payout {
        let r = rules.ride
        let capped = min(max(0, ride.scoreMilli), r.scoreCapPoints * 1000)
        let step = context.mode == .free ? context.streakStep : 0
        let (xpBonus, coinMult) = bonuses(streakStep: step, rules: rules)
        let tier = context.breakTier
        let paid = r.paidOutcome(ride.outcome, scoreMilli: ride.scoreMilli)
        // An unearned ride pays nothing at all: no base and no per-point pay, whatever the assist or multipliers.
        let score = paid == "unearned" ? 0 : capped
        let baseXp = (r.xpBase[paid] ?? r.xpBase["default"] ?? 0) * 1000 + score * r.xpPerScorePoint
        var xp = baseXp * (1000 + xpBonus) / 1000 * rules.breakTierPayPermille.xp(tier: tier) / 1000 / 1000
        let baseCoins = (r.coinsBase[paid] ?? r.coinsBase["default"] ?? 0) * 1000 + score * r.coinsPerScorePoint
        var coins = baseCoins * coinMult / 1000 * rules.breakTierPayPermille.coins(tier: tier) / 1000 / 1000
        if let cap = r.coinsPerWaveCap { coins = min(coins, cap) }
        if context.mode == .practice, let p = r.practicePayPermille { xp = xp * p / 1000; coins = coins * p / 1000 }

        rides += 1
        bestScoreMilli = max(bestScoreMilli, ride.scoreMilli)
        self.coins += coins
        var out = addXP(xp, rules: rules)
        out.coins += coins
        if context.mode != .practice {
            let ranks = countMastery(ride, rules: rules)
            out.grants += ranks
            if let c = rules.mastery.coinsPerRank, c > 0, !ranks.isEmpty { self.coins += c * ranks.count; out.coins += c * ranks.count }
        }
        return out
    }

    // MARK: XP, levels, Legend levels

    /// Adds XP from any source. Pays level-ups (token, track items, earned boards) and Legend levels past the cap.
    /// The returned coins are only those the levels paid.
    @discardableResult
    public mutating func addXP(_ amount: Int, rules: ProgressionRules) -> Payout {
        var out = Payout(xp: amount, coins: 0, levelsGained: 0, newLevel: level, grants: [])
        guard amount > 0 else { return out }
        var left = amount
        while left > 0, let need = rules.xpNeeded(atLevel: level) {
            let take = min(left, need - xp)
            xp += take; left -= take
            if xp >= need {
                xp = 0
                level += 1
                unspentTokens += 1
                out.levelsGained += 1
                out.grants.append(.level(level))
                out.grants += grantLevelTrack(level, rules: rules, coins: &out.coins)
                out.grants += grantEarnedBoards(rules: rules)
            }
        }
        if level >= rules.levelCap {
            xp = 0
            var p = prog
            p.legendXp += left
            let L = rules.legend
            while L.xpPerLevel > 0, p.legendXp >= L.xpPerLevel {
                p.legendXp -= L.xpPerLevel
                p.legendLevel += 1
                coins += L.coinsPerLevel
                out.coins += L.coinsPerLevel
                out.grants.append(.legendLevel(p.legendLevel))
                out.grants.append(.coins(L.coinsPerLevel, reason: "legend"))
                if L.packEvery > 0, p.legendLevel % L.packEvery == 0 {
                    p.packCredits[L.pack, default: 0] += 1
                    out.grants.append(.packCredit(L.pack, count: 1))
                }
                if L.badgesAt.contains(p.legendLevel) {
                    p.badges.append(p.legendLevel)
                    out.grants.append(.badge(p.legendLevel))
                }
            }
            progress = p
        }
        out.newLevel = level
        return out
    }

    /// Progress to the next Legend level, 0...1 (0 below the cap).
    public func legendProgress(_ rules: ProgressionRules) -> Double {
        guard level >= rules.levelCap, rules.legend.xpPerLevel > 0 else { return 0 }
        return Double(prog.legendXp) / Double(rules.legend.xpPerLevel)
    }

    // MARK: rewards

    /// Gives one reward (level track, Career prize). Coins it pays are added to `coins` as well as the profile.
    mutating func give(_ r: TrackReward, rules: ProgressionRules, coins paid: inout Int, source: String,
                       now: Date = Date()) -> [Grant] {
        switch r.kind {
        case "cosmetic":
            let rarity = r.rarity ?? .common
            if let id = (r.choose ?? []).first(where: { !ownsCosmetic($0) }) {
                add(cosmetic: id, rarity: rarity, source: source, now: now)
                return [.cosmetic(id, rarity)]
            }
            let c = rules.levelTrack.fallbackCoins[rarity.rawValue] ?? 0
            self.coins += c; paid += c
            return [.coins(c, reason: "owned")]
        case "pack":
            let id = r.pack ?? "standard", n = r.count ?? 1
            var p = prog; p.packCredits[id, default: 0] += n; progress = p
            return [.packCredit(id, count: n)]
        case "styleTrial":
            let id = r.style ?? "", n = r.sessions ?? 1
            var p = prog; p.styleTrials[id, default: 0] += n; progress = p
            return [.styleTrial(id, sessions: n)]
        case "board":
            guard let d = r.design else { return [] }
            let item = add(board: d, rarity: r.rarity ?? .common, source: source, now: now)
            return [.board(itemId: item.id, label: "\((r.rarity ?? .common).rawValue) \(d.cls)")]
        case "title":
            let t = r.id ?? r.label ?? ""
            var p = prog
            if !p.titles.contains(t) { p.titles.append(t) }
            progress = p
            return [.title(t)]
        case "milestone":
            return [.milestone(r.label ?? "")]
        default:
            return []
        }
    }

    mutating func grantLevelTrack(_ level: Int, rules: ProgressionRules, coins: inout Int) -> [Grant] {
        rules.levelTrack.rewards(at: level).flatMap { give($0, rules: rules, coins: &coins, source: "track") }
    }

    /// Gives every earned board class whose condition is met and that the player has no board of yet.
    @discardableResult
    public mutating func grantEarnedBoards(rules: ProgressionRules, campaign: CampaignRules? = nil, now: Date = Date()) -> [Grant] {
        var out: [Grant] = []
        for e in rules.earnedBoards where boards(of: e.design.cls).isEmpty {
            var met = false
            if let l = e.when.level, level >= l { met = true }
            if let t = e.when.careerTierComplete, let c = campaign, isTierComplete(t, campaign: c) { met = true }
            guard met else { continue }
            let item = add(board: e.design, rarity: e.rarity, source: "earned", now: now)
            quiver[e.design.cls] = item.id
            out.append(.board(itemId: item.id, label: e.label))
        }
        return out
    }

    // MARK: perks and mastery

    /// The signature perks the player's ranks switch on.
    public func activePerks(_ rules: ProgressionRules) -> [Perk] { rules.perks.filter { rank($0.stat) >= $0.rank } }

    public func hasPerk(_ id: String, rules: ProgressionRules) -> Bool { activePerks(rules).contains { $0.id == id } }

    /// Mastery rank on a track ("class:fish", "style:drift").
    public func masteryRank(_ track: String, rules: ProgressionRules) -> Int {
        let m = rules.mastery
        let most = track.hasPrefix("class:") ? m.classRanks : m.styleRanks
        return m.rank(waves: prog.masteryWaves[track] ?? 0, most: most)
    }

    mutating func countMastery(_ ride: RideReport, rules: ProgressionRules) -> [Grant] {
        let m = rules.mastery
        guard level >= m.fromLevel, rules.streak.grow.contains(ride.outcome) || ride.outcome == "kick_out" else { return [] }
        var tracks = ["class:" + ride.boardClass]
        if let s = ride.ridingStyle { tracks.append("style:" + s) }
        var out: [Grant] = []
        for t in tracks {
            let before = masteryRank(t, rules: rules)
            var p = prog; p.masteryWaves[t, default: 0] += 1; progress = p
            let after = masteryRank(t, rules: rules)
            if after > before { out.append(.mastery(track: t, rank: after)) }
        }
        return out
    }
}
