// Surf Style collection (owner brief 2026-12-10): the animations a player has earned, the one equipped in each slot,
// and the achievements that unlock the rest. Data: data/surf_style.json (shared with SurfRide, which plays the moves).
//
// Rules this file keeps:
// - Moves are earned through play, never sold (owner decision: moves are earned-only) and never in packs.
// - Every slot's standard move is owned from the first launch, so the starting surfer is never a worse surfer, and a
//   few expressive moves unlock within the first handful of waves.
// - A move is cosmetic: nothing here reaches the rules or the score.
// - Unlocks are achievements, not grinds: counts are small and feats reward variety (a barrel, an air, a longboard
//   wave, a high score) rather than repetition.
import Foundation

public struct StyleUnlockRule: Codable, Equatable {
    public var type: String           // start | count | feat
    public var metric: String?
    public var count: Int?
    public var atLeast: Int?
    public var label: String?
}

public struct StyleCatalogMove: Codable, Equatable {
    public let id: String, slot: String, name: String, rarity: String
    public var blurb: String?
    public var status: String
    public var boards: [String]?
    public var unlock: StyleUnlockRule
}

public struct StyleCatalog: Codable {
    public struct Rarity: Codable, Equatable { public let id: String, name: String, color: String }
    public struct Slot: Codable, Equatable { public let id: String, name: String, blurb: String, status: String }
    public let version: Int
    public let rarities: [Rarity]
    public let slots: [Slot]
    public let moves: [StyleCatalogMove]

    public static func load(_ url: URL) throws -> StyleCatalog { try JSONDecoder().decode(StyleCatalog.self, from: Data(contentsOf: url)) }
    public func move(_ id: String) -> StyleCatalogMove? { moves.first { $0.id == id } }
    public func moves(in slot: String) -> [StyleCatalogMove] { moves.filter { $0.slot == slot } }
    public func standard(_ slot: String) -> StyleCatalogMove? { moves.first { $0.slot == slot && $0.unlock.type == "start" && $0.rarity == "common" && $0.id.hasSuffix("_standard") } }
    public func rarityRank(_ id: String) -> Int { rarities.firstIndex { $0.id == id } ?? 0 }
}

/// What a finished ride tells the collection. The app builds it from RideReport plus the streak and session counts.
public struct StyleRideFacts: Equatable {
    public var outcome: String
    public var scoreMilli: Int
    public var maneuvers: [String: Int]
    public var barrels: Int
    public var boardClass: String
    public var streakStep: Int
    public var wipeoutsThisSession: Int
    public init(outcome: String, scoreMilli: Int, maneuvers: [String: Int] = [:], barrels: Int = 0, boardClass: String = "shortboard",
                streakStep: Int = 0, wipeoutsThisSession: Int = 0) {
        self.outcome = outcome; self.scoreMilli = scoreMilli; self.maneuvers = maneuvers; self.barrels = barrels
        self.boardClass = boardClass; self.streakStep = streakStep; self.wipeoutsThisSession = wipeoutsThisSession
    }
    public init(_ r: RideReport, streakStep: Int = 0, wipeoutsThisSession: Int = 0) {
        self.init(outcome: r.outcome, scoreMilli: r.scoreMilli, maneuvers: r.maneuvers, barrels: r.barrels, boardClass: r.boardClass,
                  streakStep: streakStep, wipeoutsThisSession: wipeoutsThisSession)
    }
    var fell: Bool { !["completed", "kick_out", "closeout"].contains(outcome) }
}

/// The player's Surf Style: owned moves, the equipped one per slot, lifetime counters and unlocks not yet revealed.
public struct SurfStyleState: Codable, Equatable {
    public var owned: [String] = []
    public var equipped: [String: String] = [:]
    public var counters: [String: Int] = [:]
    /// Unlocked but not yet shown (the unlock reveal plays these, oldest first).
    public var toReveal: [String] = []
    /// Moves the player has looked at in the collection (for the "new" dot).
    public var seen: [String] = []
    public init() {}

    /// A first launch: every standard move owned and equipped.
    public static func starting(_ cat: StyleCatalog) -> SurfStyleState {
        var s = SurfStyleState()
        for m in cat.moves where m.unlock.type == "start" { s.owned.append(m.id) }
        for slot in cat.slots { if let m = cat.standard(slot.id) { s.equipped[slot.id] = m.id } }
        s.seen = s.owned
        return s
    }

    public func owns(_ id: String) -> Bool { owned.contains(id) }

    /// Progress toward a move: (have, need). Feats report the best single-ride value seen so far.
    public func progress(_ m: StyleCatalogMove) -> (have: Int, need: Int) {
        switch m.unlock.type {
        case "start": return (1, 1)
        case "count": let need = m.unlock.count ?? 1; return (min(need, counters[m.unlock.metric ?? ""] ?? 0), need)
        default: let need = m.unlock.atLeast ?? 1; return (min(need, counters["best." + (m.unlock.metric ?? "")] ?? 0), need)
        }
    }

    /// Counts a finished ride and returns the moves it unlocked (also queued in `toReveal`).
    @discardableResult
    public mutating func record(_ r: StyleRideFacts, catalog cat: StyleCatalog) -> [StyleCatalogMove] {
        func add(_ k: String, _ n: Int = 1) { if n > 0 { counters[k, default: 0] += n } }
        func best(_ k: String, _ v: Int) { counters["best." + k] = max(counters["best." + k] ?? 0, v) }
        add("rides"); add("board." + r.boardClass)
        if r.outcome == "kick_out" { add("kickouts") }
        if r.fell { add("wipeouts") } else { add("completed") }
        for (fam, n) in r.maneuvers { add("maneuvers." + fam, n) }
        add("barrels", r.barrels)
        let landed = r.maneuvers.values.reduce(0, +)
        best("score", r.scoreMilli); best("maneuversInRide", landed); best("barrelsInRide", r.barrels)
        best("streak", r.streakStep); best("wipeoutsInSession", r.wipeoutsThisSession)
        if r.boardClass == "longboard" { best("longboardScore", r.scoreMilli) }
        for (fam, n) in r.maneuvers where n > 0 { best("maneuverScore." + fam, r.scoreMilli) }

        var fresh: [StyleCatalogMove] = []
        for m in cat.moves where !owns(m.id) {
            let p = progress(m)
            if p.have >= p.need { owned.append(m.id); toReveal.append(m.id); fresh.append(m) }
        }
        return fresh
    }

    public enum EquipError: Error, Equatable { case notOwned, unknown }

    public mutating func equip(_ id: String, catalog cat: StyleCatalog) throws {
        guard let m = cat.move(id) else { throw EquipError.unknown }
        guard owns(id) else { throw EquipError.notOwned }
        equipped[m.slot] = id
        if !seen.contains(id) { seen.append(id) }
    }

    /// Takes the next unlock to show, if any.
    public mutating func nextReveal() -> String? { toReveal.isEmpty ? nil : toReveal.removeFirst() }

    /// The equipped move ids the ride should play for a board class: a longboard-only move stays equipped but rides
    /// as its slot's standard on other boards.
    public func ridingLoadout(boardClass: String, catalog cat: StyleCatalog) -> [String: String] {
        var out: [String: String] = [:]
        for (slot, id) in equipped {
            if let m = cat.move(id), let b = m.boards, !b.contains(boardClass) { out[slot] = cat.standard(slot)?.id; continue }
            out[slot] = id
        }
        return out
    }
}

extension PlayerProfile {
    /// The Surf Style collection, starting from the standards for a profile that has none yet.
    public func surfStyleState(_ cat: StyleCatalog) -> SurfStyleState { surfStyle ?? .starting(cat) }
}
