// The player's saved progress. Earned by playing only: stats are never sold and never in packs.
import Foundation

/// One owned item. `id` is a stable instance id, never reused, so an item's acquisition date and history survive
/// trades, serial numbers or discovery records added later. Nothing here claims global uniqueness: that needs a backend.
public struct OwnedItem: Codable, Equatable {
    public enum Kind: String, Codable { case board, cosmetic }
    public struct Event: Codable, Equatable {
        public let at: Date
        public let what: String
        public init(at: Date, what: String) { self.at = at; self.what = what }
    }

    public let id: String
    public let kind: Kind
    public var board: BoardDesign?
    public let cosmeticId: String?
    public let rarity: Rarity
    public let acquiredAt: Date
    /// Where it came from: "starter", "pack", "store".
    public let source: String
    public var history: [Event]
    /// Reserved for serial numbers once a backend issues them. Always nil today.
    public var serial: Int?
}

/// What one ride paid out.
public struct RideAward: Equatable {
    public let xp: Int
    public let coins: Int
    public let levelsGained: Int
    public let newLevel: Int
}

public struct PlayerProfile: Codable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    public var level: Int
    /// XP toward the next level (0 at the cap).
    public var xp: Int
    public var unspentTokens: Int
    /// Rank per stat id, 0...maxRank.
    public var ranks: [String: Int]
    public var coins: Int
    public var inventory: [OwnedItem]
    /// Equipped board instance id per class.
    public var quiver: [String: String]
    /// The class the player rides next. Decided: they pick a class before surfing and ride its equipped design.
    public var rideClass: String
    public var rides: Int
    public var bestScoreMilli: Int
    /// Pack counters and seed (read through `packState`). Optional so saves from before packs still load.
    public var packs: PackState?
    /// Turn animation per speed tier, where the player changed the default. Optional so older saves load.
    public var turnLoadout: [String]?
    /// Breaks with a perfect 10 (read through `perfectBreaks`). Optional so older saves load.
    public var perfects: [String]?
    /// Career, Free Surf records, Legend levels, daily goals, mastery and earned credits (ProgressState). Optional so
    /// older saves load; read and write it through `prog`.
    public var progress: ProgressState?
    /// Collection log, store, riding styles, outfit and pack reveal (read through `econ`). Optional so older saves load.
    public var economy: EconomyState? = nil
    /// Surf Style animation collection (SurfStyle.swift). Optional so older saves load.
    public var surfStyle: SurfStyleState? = nil

    /// A new player: level 1, nothing spent, and one board in each starter class (shortboard, fish, longboard).
    public static func new(rules: ProgressionRules, now: Date = Date(), seed: UInt64 = UInt64.random(in: 0...UInt64.max),
                           makeID: () -> String = { UUID().uuidString }) -> PlayerProfile {
        var p = PlayerProfile(version: currentVersion, level: 1, xp: 0, unspentTokens: 0, ranks: [:], coins: 0,
                              inventory: [], quiver: [:], rideClass: rules.boardClasses.first ?? "shortboard",
                              rides: 0, bestScoreMilli: 0, packs: PackState(seed: seed), turnLoadout: nil, perfects: nil)
        for d in rules.starterBoards {
            let item = p.add(board: d, rarity: .common, source: "starter", now: now, id: makeID())
            p.quiver[d.cls] = item.id
        }
        for c in rules.starterCosmetics ?? [] { p.add(cosmetic: c, rarity: .common, source: "starter", now: now, id: makeID()) }
        return p
    }

    // MARK: stats

    public func rank(_ stat: String) -> Int { ranks[stat] ?? 0 }

    /// The rules' surfer stats (1...10) for this player's ranks.
    public func surferStats(_ rules: ProgressionRules) -> (skill: Int, speed: Int, style: Int) {
        func sim(_ s: String) -> Int {
            guard let stat = rules.stats.first(where: { $0.simStat == s }) else { return rules.rankToSim[0] }
            return rules.rankToSim[min(rules.maxRank, max(0, rank(stat.id)))]
        }
        return (sim("skill"), sim("speed"), sim("style"))
    }

    /// Spends a token on `stat`. False if there is no token, the stat is unknown, or it is maxed.
    @discardableResult
    public mutating func spendToken(on stat: String, rules: ProgressionRules) -> Bool {
        guard unspentTokens > 0, rules.stats.contains(where: { $0.id == stat }), rank(stat) < rules.maxRank else { return false }
        ranks[stat] = rank(stat) + 1
        unspentTokens -= 1
        return true
    }

    /// What a reset costs now: free early, coins later.
    public func resetCost(_ rules: ProgressionRules) -> Int { level < rules.resetFreeBelowLevel ? 0 : rules.resetCostCoins }

    /// Takes every spent token back. False if the player cannot pay or has nothing spent.
    @discardableResult
    public mutating func resetTokens(rules: ProgressionRules) -> Bool {
        let spent = ranks.values.reduce(0, +)
        let cost = resetCost(rules)
        guard spent > 0, coins >= cost else { return false }
        coins -= cost
        ranks = [:]
        unspentTokens += spent
        return true
    }

    // MARK: animations

    /// Animations the player's ranks have unlocked for `tier`, in unlock order.
    public func unlockedAnimations(tier: Int, rules: ProgressionRules) -> [String] {
        (rules.animationUnlocks ?? []).filter { $0.tier == tier && rank($0.stat) >= $0.rank }.map(\.animation)
    }

    /// The turn animations a ride uses: the player's choices over `defaults` (data/free.json loadout.turn).
    public func turns(defaults: [String]) -> [String] {
        guard let mine = turnLoadout, mine.count == defaults.count else { return defaults }
        return mine
    }

    /// The animations that can go in `tier`: the default, then whatever ranks have unlocked.
    public func choices(tier: Int, defaults: [String], rules: ProgressionRules) -> [String] {
        guard tier >= 0, tier < defaults.count else { return [] }
        return [defaults[tier]] + unlockedAnimations(tier: tier, rules: rules)
    }

    /// Equips the next animation available for `tier`.
    public mutating func nextTurn(tier: Int, defaults: [String], rules: ProgressionRules) {
        let options = choices(tier: tier, defaults: defaults, rules: rules)
        guard options.count > 1 else { return }
        var current = turns(defaults: defaults)
        let i = options.firstIndex(of: current[tier]) ?? 0
        current[tier] = options[(i + 1) % options.count]
        turnLoadout = current == defaults ? nil : current
    }

    /// Drops any equipped animation the ranks no longer unlock (after a token reset).
    public mutating func dropLockedTurns(defaults: [String], rules: ProgressionRules) {
        guard var current = turnLoadout, current.count == defaults.count else { turnLoadout = nil; return }
        for t in 0..<current.count where !choices(tier: t, defaults: defaults, rules: rules).contains(current[t]) { current[t] = defaults[t] }
        turnLoadout = current == defaults ? nil : current
    }

    // MARK: rides

    /// Pays out a finished ride as a Free Surf wave at a tier 1 break with no streak. Kept for the current results
    /// screen; the Free Surf loop uses `FreeSurfSession.finish`, contests `pay(_:context:rules:)` with mode .contest.
    @discardableResult
    public mutating func award(outcome: String, scoreMilli: Int, rules: ProgressionRules) -> RideAward {
        let p = pay(RideReport(outcome: outcome, scoreMilli: scoreMilli, boardClass: rideClass),
                    context: PayContext(mode: .free, breakTier: 1, streakStep: 0), rules: rules)
        return RideAward(xp: p.xp, coins: p.coins, levelsGained: p.levelsGained, newLevel: p.newLevel)
    }

    /// Progress to the next level, 0...1 (1 at the cap).
    public func levelProgress(_ rules: ProgressionRules) -> Double {
        guard let need = rules.xpNeeded(atLevel: level) else { return 1 }
        return Double(xp) / Double(need)
    }

    public func xpToNextLevel(_ rules: ProgressionRules) -> Int? { rules.xpNeeded(atLevel: level) }

    // MARK: inventory and quiver

    public func item(_ id: String) -> OwnedItem? { inventory.first { $0.id == id } }

    /// The design equipped for `cls`.
    public func equippedBoard(_ cls: String) -> OwnedItem? { quiver[cls].flatMap(item) }

    public func boards(of cls: String) -> [OwnedItem] { inventory.filter { $0.kind == .board && $0.board?.cls == cls } }

    /// Adds a board the player now owns.
    @discardableResult
    public mutating func add(board: BoardDesign, rarity: Rarity, source: String, now: Date = Date(), id: String = UUID().uuidString) -> OwnedItem {
        let item = OwnedItem(id: id, kind: .board, board: board, cosmeticId: nil, rarity: rarity, acquiredAt: now,
                             source: source, history: [OwnedItem.Event(at: now, what: "acquired:\(source)")], serial: nil)
        inventory.append(item)
        return item
    }

    /// Equips an owned board in its class's slot.
    @discardableResult
    public mutating func equip(_ id: String) -> Bool {
        guard let it = item(id), it.kind == .board, let cls = it.board?.cls else { return false }
        quiver[cls] = id
        return true
    }

    /// Changes a board's colour scheme, where its rarity allows it.
    @discardableResult
    public mutating func recolour(_ id: String, scheme: Int, schemes: Int) -> Bool {
        guard let i = inventory.firstIndex(where: { $0.id == id }), inventory[i].rarity.colourFree,
              scheme >= 0, scheme < schemes, inventory[i].board != nil else { return false }
        inventory[i].board!.scheme = scheme
        return true
    }

    /// The classes the player can ride: those with a board equipped, in picker order.
    public func ridableClasses(_ rules: ProgressionRules) -> [String] { rules.boardClasses.filter { equippedBoard($0) != nil } }

    /// Steps the class ridden next through the classes the player owns a board in.
    public mutating func nextRideClass(_ rules: ProgressionRules) {
        let all = ridableClasses(rules)
        guard !all.isEmpty else { return }
        let i = all.firstIndex(of: rideClass) ?? -1
        rideClass = all[(i + 1) % all.count]
    }
}
