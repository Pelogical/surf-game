// The Shop: a weekly drop (the most prominent offer), weekly and daily rotations of wearables and boards, a Legend
// vault for endgame coins, riding-style packages and mode passes. Numbers in data/store.json; contents from
// data/collection.json. Coins only: real money is dormant (Monetization.swift).
//
// Rotations are made once per period from the player's own seed, skipping what they own, and kept in the save, so
// a shelf does not reshuffle mid-week when a pack hands out one of its items. Periods count in UTC from the
// epoch in store.json. A clock moved backwards never brings back an earlier shelf or rerolls the current one.
import Foundation

public struct StoreRules: Decodable, Equatable {
    public struct Prices: Decodable, Equatable {
        public let cosmetic: [String: Int]
        public let board: [String: Int]
    }
    public struct Rotation: Decodable, Equatable {
        public let slots: Int
        public let rarityPermille: [String: Int]
        public let boardSlots: Int
        public let featured: Featured?
    }
    public struct Featured: Decodable, Equatable {
        public let boardRarity: Rarity
        public let cosmeticRarities: [Rarity]
    }
    public struct Vault: Decodable, Equatable {
        public let minLevel: Int
        public let slots: Int
        public let rarity: Rarity
        public let pricePermille: Int
    }
    public struct StylePackage: Decodable, Equatable {
        public let id: String
        public let styleRank: Int
        public let coins: Int
    }
    public struct Styles: Decodable, Equatable {
        public let `default`: String
        public let packages: [StylePackage]
    }
    public struct Pass: Decodable, Equatable {
        public let id: String
        public let label: String
        public let coins: Int
        /// The mode it opens breaks for. Never "career".
        public let scope: String
        public let available: Bool
    }

    public let version: Int
    public let epochUTC: Int
    public let prices: Prices
    public let weekly: Rotation
    public let daily: Rotation
    public let vault: Vault
    public let ridingStyles: Styles
    public let passes: [Pass]

    public static func load(_ url: URL) throws -> StoreRules {
        try JSONDecoder().decode(StoreRules.self, from: Data(contentsOf: url))
    }

    public func day(_ now: Date) -> Int { (Int(now.timeIntervalSince1970.rounded(.down)) - epochUTC).floorDiv(86_400) }
    public func week(_ now: Date) -> Int { day(now).floorDiv(7) }
    public func dayEnds(_ day: Int) -> Date { Date(timeIntervalSince1970: Double(epochUTC + (day + 1) * 86_400)) }
    public func weekEnds(_ week: Int) -> Date { Date(timeIntervalSince1970: Double(epochUTC + (week + 1) * 7 * 86_400)) }

    func price(_ kind: OwnedItem.Kind, _ r: Rarity) -> Int? {
        (kind == .board ? prices.board : prices.cosmetic)[r.rawValue]
    }

    public func stylePackage(_ id: String) -> StylePackage? { ridingStyles.packages.first { $0.id == id } }
}

extension Int {
    /// Division rounding toward minus infinity (days before the epoch stay distinct).
    func floorDiv(_ d: Int) -> Int { self >= 0 ? self / d : -((-self + d - 1) / d) }
}

/// One thing on a shelf.
public struct StoreOffer: Codable, Equatable {
    public enum Section: String, Codable { case featured, weekly, daily, vault }
    /// Unique per shelf and period ("w3.featured.0"), and the key its purchase is recorded under.
    public let key: String
    public let section: Section
    public let kind: OwnedItem.Kind
    /// Wearable id, fixed board id, or generated board id.
    public let itemId: String
    public let board: BoardDesign?
    public let rarity: Rarity
    public let price: Int
    public let endsAt: Date
}

public struct StoreState: Codable, Equatable {
    public var seed: UInt64?
    /// The newest day and week seen. The shelves never go back to an earlier one.
    public var day = Int.min
    public var week = Int.min
    public var daily: [StoreOffer] = []
    public var weekly: [StoreOffer] = []
    /// Offer keys bought in the current periods.
    public var bought: [String] = []

    public init() {}

    enum CodingKeys: String, CodingKey { case seed, day, week, daily, weekly, bought }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed)
        day = try c.decodeIfPresent(Int.self, forKey: .day) ?? Int.min
        week = try c.decodeIfPresent(Int.self, forKey: .week) ?? Int.min
        daily = try c.decodeIfPresent([StoreOffer].self, forKey: .daily) ?? []
        weekly = try c.decodeIfPresent([StoreOffer].self, forKey: .weekly) ?? []
        bought = try c.decodeIfPresent([String].self, forKey: .bought) ?? []
    }
}

public enum StoreError: Error, Equatable {
    case unknownOffer, alreadyBought, alreadyOwned, notEnoughCoins, locked(needRank: Int), levelTooLow, notAvailable, unknown
}

/// Where a riding-style package stands for this player.
public enum StyleStatus: Equatable {
    case equipped, owned, trial(sessionsLeft: Int), buyable(coins: Int), locked(needRank: Int), unknown
}

/// A temporary riding style (the level track's "trial for 1 session").
public struct StyleTrial: Codable, Equatable {
    public let style: String
    public var sessionsLeft: Int
    public let previous: String?
}

extension PlayerProfile {
    // MARK: shelves

    /// Brings the shelves up to `now` (new day or week: a new rotation) and returns everything on sale.
    @discardableResult
    public mutating func refreshStore(_ rules: StoreRules, catalog: CollectionCatalog, now: Date = Date()) -> [StoreOffer] {
        var e = econ
        if e.store.seed == nil { var st = packState; e.store.seed = st.next(); packState = st }
        let day = rules.day(now), week = rules.week(now)
        if week > e.store.week {
            e.store.week = week
            e.store.weekly = makeWeekly(rules, catalog, week: week, seed: e.store.seed!)
            e.store.bought.removeAll { $0.hasPrefix("w") }
        }
        if day > e.store.day {
            e.store.day = day
            var taken = Set(e.store.weekly.map(\.itemId))
            e.store.daily = makeDaily(rules, catalog, day: day, seed: e.store.seed!, taken: &taken)
            e.store.bought.removeAll { $0.hasPrefix("d") }
        }
        economy = e
        return storeOffers()
    }

    /// What is on sale now (as of the last refresh), featured first.
    public func storeOffers() -> [StoreOffer] {
        let s = econ.store
        let order: [StoreOffer.Section] = [.featured, .weekly, .daily, .vault]
        return (s.weekly + s.daily)
            .sorted { (order.firstIndex(of: $0.section)!, $0.key) < (order.firstIndex(of: $1.section)!, $1.key) }
    }

    public func bought(_ offer: StoreOffer) -> Bool { econ.store.bought.contains(offer.key) }

    /// Whether the player already owns what an offer sells (shown as OWNED).
    public func owns(_ offer: StoreOffer) -> Bool {
        switch offer.kind {
        case .cosmetic: return ownsCosmetic(offer.itemId)
        case .board:
            guard let d = offer.board else { return false }
            return offer.rarity.colourFree ? inventory.contains { $0.board?.shapeKey == d.shapeKey } : inventory.contains { $0.board == d }
        }
    }

    /// Buys an offer from the current shelves.
    @discardableResult
    public mutating func buy(_ key: String, rules: StoreRules, catalog: CollectionCatalog, now: Date = Date(),
                             id: String = UUID().uuidString) throws -> OwnedItem {
        refreshStore(rules, catalog: catalog, now: now)
        guard let offer = storeOffers().first(where: { $0.key == key }) else { throw StoreError.unknownOffer }
        guard !bought(offer) else { throw StoreError.alreadyBought }
        guard !owns(offer) else { throw StoreError.alreadyOwned }
        if offer.section == .vault && level < rules.vault.minLevel { throw StoreError.levelTooLow }
        guard coins >= offer.price else { throw StoreError.notEnoughCoins }
        coins -= offer.price
        let item: OwnedItem
        switch offer.kind {
        case .cosmetic: item = add(cosmetic: offer.itemId, rarity: offer.rarity, source: "store", now: now, id: id)
        case .board: item = add(board: offer.board!, rarity: offer.rarity, source: "store", now: now, id: id)
        }
        logDesign(offer.itemId, rarity: offer.rarity, kind: offer.kind, now: now)
        var e = econ
        e.store.bought.append(offer.key)
        e.record(.init(at: now, coins: -offer.price, reason: "store:\(offer.itemId)"))
        economy = e
        return item
    }

    private func rng(_ seed: UInt64, _ salt: UInt64) -> PackState { PackState(seed: seed ^ (salt &* 0x9E37_79B9_7F4A_7C15)) }

    private func makeWeekly(_ rules: StoreRules, _ catalog: CollectionCatalog, week: Int, seed: UInt64) -> [StoreOffer] {
        var st = rng(seed, UInt64(bitPattern: Int64(week)) &+ 0x5717)
        let ends = rules.weekEnds(week)
        var out: [StoreOffer] = []
        var taken = Set<String>()
        // The weekly drop.
        if let f = rules.weekly.featured {
            if (week % 2 + 2) % 2 == 0, let d = generatedBoard(catalog, rarity: f.boardRarity, &st),
               let price = rules.price(.board, f.boardRarity) {
                let id = BoardDesign.generatedId(d, rarity: f.boardRarity)
                out.append(StoreOffer(key: "w\(week).featured.0", section: .featured, kind: .board, itemId: id, board: d,
                                      rarity: f.boardRarity, price: price, endsAt: ends))
                taken.insert(id)
            } else if let c = pickCosmetic(catalog, rarities: f.cosmeticRarities, taken: taken, &st),
                      let price = rules.price(.cosmetic, c.rarity) {
                out.append(StoreOffer(key: "w\(week).featured.0", section: .featured, kind: .cosmetic, itemId: c.id, board: nil,
                                      rarity: c.rarity, price: price, endsAt: ends))
                taken.insert(c.id)
            }
        }
        out += shelf(rules.weekly, rules, catalog, prefix: "w\(week).weekly", section: .weekly, ends: ends, taken: &taken, &st)
        // The Legend vault (shown to everyone, bought from level 25).
        let vaultPool = catalog.cosmetics.filter { $0.rarity == rules.vault.rarity && $0.sources.contains("store") && !ownsCosmetic($0.id) && !taken.contains($0.id) }
        var pool = vaultPool
        for i in 0..<min(rules.vault.slots, pool.count) {
            let c = pool.remove(at: st.below(pool.count))
            guard let base = rules.price(.cosmetic, c.rarity) else { continue }
            out.append(StoreOffer(key: "w\(week).vault.\(i)", section: .vault, kind: .cosmetic, itemId: c.id, board: nil,
                                  rarity: c.rarity, price: base * rules.vault.pricePermille / 1000, endsAt: ends))
        }
        return out
    }

    private func makeDaily(_ rules: StoreRules, _ catalog: CollectionCatalog, day: Int, seed: UInt64, taken: inout Set<String>) -> [StoreOffer] {
        var st = rng(seed, UInt64(bitPattern: Int64(day)) &+ 0xDA11)
        return shelf(rules.daily, rules, catalog, prefix: "d\(day).daily", section: .daily, ends: rules.dayEnds(day), taken: &taken, &st)
    }

    private func shelf(_ rot: StoreRules.Rotation, _ rules: StoreRules, _ catalog: CollectionCatalog, prefix: String,
                       section: StoreOffer.Section, ends: Date, taken: inout Set<String>, _ st: inout PackState) -> [StoreOffer] {
        var out: [StoreOffer] = []
        let classes = ownedClasses(catalog)
        let ownedShapes = Set(inventory.compactMap { $0.board?.shapeKey })
        for i in 0..<rot.slots {
            let rarity = Self.roll(&st, rot.rarityPermille)
            if i < rot.boardSlots {
                // Fixed Common-Rare designs of classes the player rides, not yet owned.
                let pool = catalog.boards.fixed.filter {
                    $0.sources.contains("store") && classes.contains($0.board.cls) && !ownedShapes.contains($0.board.shapeKey) && !taken.contains($0.id)
                }
                let near = pool.filter { $0.rarity == rarity }
                let from = near.isEmpty ? pool : near
                if !from.isEmpty {
                    let b = from[st.below(from.count)]
                    if let price = rules.price(.board, b.rarity) {
                        out.append(StoreOffer(key: "\(prefix).\(i)", section: section, kind: .board, itemId: b.id, board: b.board,
                                              rarity: b.rarity, price: price, endsAt: ends))
                        taken.insert(b.id)
                        continue
                    }
                }
            }
            if let c = pickCosmetic(catalog, rarities: [rarity], taken: taken, &st) ?? pickCosmetic(catalog, rarities: Rarity.allCases, taken: taken, &st),
               let price = rules.price(.cosmetic, c.rarity) {
                out.append(StoreOffer(key: "\(prefix).\(i)", section: section, kind: .cosmetic, itemId: c.id, board: nil,
                                      rarity: c.rarity, price: price, endsAt: ends))
                taken.insert(c.id)
            }
        }
        return out
    }

    private func pickCosmetic(_ catalog: CollectionCatalog, rarities: [Rarity], taken: Set<String>, _ st: inout PackState) -> CollectionCatalog.Cosmetic? {
        let pool = catalog.cosmetics.filter { rarities.contains($0.rarity) && $0.sources.contains("store") && !ownsCosmetic($0.id) && !taken.contains($0.id) }
        return pool.isEmpty ? nil : pool[st.below(pool.count)]
    }

    private func generatedBoard(_ catalog: CollectionCatalog, rarity: Rarity, _ st: inout PackState) -> BoardDesign? {
        let owned = ownedClasses(catalog)
        let classes = catalog.boards.classes.filter { owned.contains($0.id) }
        guard let graphics = catalog.boards.generated.graphics[rarity.rawValue], !graphics.isEmpty, !classes.isEmpty else { return nil }
        for _ in 0..<64 {
            let c = classes[st.below(classes.count)]
            let d = BoardDesign(cls: c.id, nose: c.noses[st.below(c.noses.count)], tail: c.tails[st.below(c.tails.count)],
                                graphic: graphics[st.below(graphics.count)], scheme: st.below(catalog.boards.generated.schemes))
            if !inventory.contains(where: { $0.board == d }) { return d }
        }
        return nil
    }

    // MARK: riding styles

    /// The riding style used on the next ride: a running trial, else the equipped package, else the default.
    public func activeStyle(_ rules: StoreRules) -> String {
        econ.styleTrial?.style ?? econ.equippedStyle ?? rules.ridingStyles.default
    }

    public func ownsStyle(_ id: String, _ rules: StoreRules) -> Bool {
        id == rules.ridingStyles.default || econ.ownedStyles.contains(id)
    }

    public func styleStatus(_ id: String, rules: StoreRules) -> StyleStatus {
        if let t = econ.styleTrial, t.style == id { return .trial(sessionsLeft: t.sessionsLeft) }
        if activeStyle(rules) == id { return .equipped }
        if ownsStyle(id, rules) { return .owned }
        guard let p = rules.stylePackage(id) else { return .unknown }
        return rank("style") >= p.styleRank ? .buyable(coins: p.coins) : .locked(needRank: p.styleRank)
    }

    /// Buys a riding-style package (Style rank makes it available, coins buy it) and equips it.
    public mutating func buyStyle(_ id: String, rules: StoreRules, now: Date = Date()) throws {
        guard let p = rules.stylePackage(id) else { throw StoreError.unknown }
        guard !ownsStyle(id, rules) else { throw StoreError.alreadyOwned }
        guard rank("style") >= p.styleRank else { throw StoreError.locked(needRank: p.styleRank) }
        guard coins >= p.coins else { throw StoreError.notEnoughCoins }
        coins -= p.coins
        var e = econ
        e.ownedStyles.append(id)
        e.record(.init(at: now, coins: -p.coins, reason: "style:\(id)"))
        economy = e
        try equipStyle(id, rules: rules)
    }

    /// Gives a style for free (a reward). Owned styles are kept through a respec.
    public mutating func grantStyle(_ id: String, rules: StoreRules) {
        guard !ownsStyle(id, rules), rules.stylePackage(id) != nil else { return }
        var e = econ
        e.ownedStyles.append(id)
        economy = e
    }

    public mutating func equipStyle(_ id: String, rules: StoreRules) throws {
        guard ownsStyle(id, rules) else { throw StoreError.notAvailable }
        var e = econ
        e.equippedStyle = id == rules.ridingStyles.default ? nil : id
        if e.styleTrial != nil { e.styleTrial = nil }
        economy = e
    }

    /// Lends a style for a number of sessions (level track: "Groundswell for 1 session").
    public mutating func startStyleTrial(_ id: String, sessions: Int, rules: StoreRules) {
        guard sessions > 0, rules.stylePackage(id) != nil, !ownsStyle(id, rules) else { return }
        var e = econ
        e.styleTrial = StyleTrial(style: id, sessionsLeft: sessions, previous: e.equippedStyle)
        economy = e
    }

    /// Call when a surf session ends: counts down a trial and puts the previous style back when it runs out.
    public mutating func endSession() {
        var e = econ
        guard var t = e.styleTrial else { return }
        t.sessionsLeft -= 1
        e.styleTrial = t.sessionsLeft > 0 ? t : nil
        economy = e
    }

    // MARK: passes

    public func ownsPass(_ id: String) -> Bool { econ.passes.contains(id) }

    /// Buys a mode pass. Passes open breaks in their mode only; Career is never bypassed.
    public mutating func buyPass(_ id: String, rules: StoreRules, now: Date = Date()) throws {
        guard let p = rules.passes.first(where: { $0.id == id }) else { throw StoreError.unknown }
        guard p.available, p.scope != "career" else { throw StoreError.notAvailable }
        guard !ownsPass(id) else { throw StoreError.alreadyOwned }
        guard coins >= p.coins else { throw StoreError.notEnoughCoins }
        coins -= p.coins
        var e = econ
        e.passes.append(id)
        e.record(.init(at: now, coins: -p.coins, reason: "pass:\(id)"))
        economy = e
    }
}
