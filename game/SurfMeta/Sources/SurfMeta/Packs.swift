// Packs: bought with coins (or granted by the level track, Legend levels and the earned pack chance), a few items
// (or one board), rarity by published odds, guaranteed drops after a run of bad luck, and coins back for duplicates.
// Numbers in data/packs.json, contents in data/collection.json, all provisional. Deterministic from the profile's
// own seed, so a pack can be tested and replayed.
//
// Interruption-safe: buying a pack charges, grants and records the reveal in one change to the profile, which the
// app saves atomically. If the app closes mid-opening the items are already owned and `pendingReveal` lets the
// opening resume; a retried request with the same id returns the same pack without charging again.
import Foundation

public struct PackRules: Decodable, Equatable {
    public struct Pack: Decodable, Equatable {
        public let id: String
        public let label: String
        public let priceCoins: Int
        public let items: Int
        /// Chance per pack (1000 = always) that the first item is a board.
        public let boardPermille: Int
        /// This pack's own rarity table, where it differs from the standard one.
        public let rarityPermille: [String: Int]?
        /// False for packs that are only ever granted (Legend levels), never sold.
        public let purchasable: Bool?
        public let minLevel: Int?

        public var forSale: Bool { purchasable ?? true }
    }
    public struct Pity: Decodable, Equatable {
        public let epicOrBetterWithin: Int
        public let legendaryWithin: Int
        public let boardWithin: Int
    }
    /// The chance of a free pack that builds as the player rides (decisions brief s10, like Rainbow Six Siege).
    public struct EarnedChance: Decodable, Equatable {
        public let packId: String
        public let startPermille: Int
        public let perRidePermille: Int
        public let maxPermille: Int
        /// A ride must score at least this much to count.
        public let minScoreMilli: Int
    }
    // Before data/collection.json: boards and wearables were listed here. Still read when no catalog is present.
    public struct FixedBoard: Decodable, Equatable {
        public let rarity: Rarity
        public let board: BoardDesign
    }
    public struct Generated: Decodable, Equatable {
        public let graphics: [String: [String]]
        public let noses: [String]
        public let tails: [String]
        public let schemes: Int
    }
    public struct Cosmetic: Decodable, Equatable {
        public let id: String
        public let category: String
        public let rarity: Rarity
        public init(id: String, category: String, rarity: Rarity) { self.id = id; self.category = category; self.rarity = rarity }
    }

    public let rarityPermille: [String: Int]
    public let packs: [Pack]
    public let pity: Pity
    public let duplicateRefundCoins: [String: Int]
    public let earnedChance: EarnedChance?
    public let fixedBoards: [FixedBoard]?
    public let generated: Generated?
    /// Every wearable (id, category, rarity). Filled from collection.json by `load` when packs.json has none.
    public var cosmetics: [Cosmetic]?
    /// What packs hold. `load` reads it from collection.json beside packs.json (the app bundle and /data both
    /// keep them side by side).
    public var catalog: CollectionCatalog?

    enum CodingKeys: String, CodingKey {
        case rarityPermille, packs, pity, duplicateRefundCoins, earnedChance, fixedBoards, generated, cosmetics
    }

    public static func load(_ url: URL) throws -> PackRules {
        var r = try JSONDecoder().decode(PackRules.self, from: Data(contentsOf: url))
        let sibling = url.deletingLastPathComponent().appendingPathComponent("collection.json")
        if FileManager.default.fileExists(atPath: sibling.path) {
            let c = try CollectionCatalog.load(sibling)
            r.catalog = c
            if r.cosmetics == nil { r.cosmetics = c.cosmetics.map { Cosmetic(id: $0.id, category: $0.category, rarity: $0.rarity) } }
        }
        return r
    }

    public func pack(_ id: String) -> Pack? { packs.first { $0.id == id } }

    func refund(_ r: Rarity) -> Int { duplicateRefundCoins[r.rawValue] ?? 0 }

    func table(_ p: Pack?) -> [String: Int] { p?.rarityPermille ?? rarityPermille }

    /// The odds shown before buying (Apple guideline 3.1.1): rarity chances, and the board chance, in permille.
    public func oddsLines(_ packId: String) -> [String] {
        guard let p = pack(packId) else { return [] }
        let t = table(p)
        let total = Rarity.allCases.reduce(0) { $0 + (t[$1.rawValue] ?? 0) }
        var lines = Rarity.allCases.map { "\($0.rawValue.uppercased())  \(Self.pct(t[$0.rawValue] ?? 0, of: total))" }
        if p.boardPermille < 1000 { lines.append("BOARD IN PACK  \(Self.pct(p.boardPermille, of: 1000))") }
        return lines
    }

    static func pct(_ permille: Int, of whole: Int) -> String {
        let tenths = whole == 0 ? 0 : (permille * 1000 + whole / 2) / whole
        return "\(tenths / 10).\(tenths % 10)%"
    }

    /// The full disclosure for a pack's odds page: what each item can be, the guarantees, and (for a player) how
    /// close the next guarantee is. Every line is true of the code below.
    public func disclosure(_ packId: String, for player: PlayerProfile? = nil) -> [String] {
        guard let p = pack(packId) else { return [] }
        var lines = ["ODDS PER ITEM"] + oddsLines(packId)
        if p.boardPermille >= 1000 { lines.append("EVERY ITEM IS A BOARD") }
        else if p.items > 1 { lines.append("ITEMS 2-\(p.items) ARE WEARABLES") }
        lines.append("GUARANTEED: EPIC OR BETTER AT LEAST ONCE IN \(pity.epicOrBetterWithin) PACKS")
        lines.append("GUARANTEED: LEGENDARY AT LEAST ONCE IN \(pity.legendaryWithin) PACKS")
        if p.boardPermille < 1000 { lines.append("GUARANTEED: A BOARD AT LEAST ONCE IN \(pity.boardWithin) PACKS") }
        lines.append("EPIC AND LEGENDARY ITEMS NEVER REPEAT WHILE NEW ONES REMAIN")
        lines.append("DUPLICATES PAY BACK COINS")
        if let st = player?.packState {
            lines.append("NEXT EPIC+ GUARANTEE IN \(max(1, pity.epicOrBetterWithin - st.sinceEpicOrBetter)) PACKS")
            lines.append("NEXT LEGENDARY GUARANTEE IN \(max(1, pity.legendaryWithin - st.sinceLegendary)) PACKS")
        }
        return lines
    }
}

/// Counters that make packs fair over time. Kept in the profile.
public struct PackState: Codable, Equatable {
    public var seed: UInt64
    public var opened = 0
    public var sinceEpicOrBetter = 0
    public var sinceLegendary = 0
    public var sinceBoard = 0

    public init(seed: UInt64) { self.seed = seed }

    /// SplitMix64.
    mutating func next() -> UInt64 {
        seed &+= 0x9E37_79B9_7F4A_7C15
        var z = seed
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func below(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }
}

/// One thing out of a pack.
public enum PackDrop: Equatable {
    /// A new item, now in the inventory.
    case item(OwnedItem)
    /// Already owned: paid back in coins.
    case duplicate(Rarity, coins: Int)
    /// No item of this rarity exists yet (its art is not drawn): coins instead.
    case coins(Rarity, coins: Int)
}

/// A pack's contents as saved, for showing (and resuming) the opening.
public struct PackReveal: Codable, Equatable {
    public struct Drop: Codable, Equatable {
        /// "item", "duplicate" or "coins".
        public let kind: String
        public let rarity: Rarity
        public let itemId: String?
        public let designId: String?
        public let coins: Int
    }
    public let requestId: String
    public let packId: String
    public let at: Date
    public let drops: [Drop]
    /// How many drops the player has seen.
    public var shown: Int
    public var done: Bool { shown >= drops.count }
}

public enum PackError: Error, Equatable { case unknownPack, notEnoughCoins, notForSale, levelTooLow, noCredit }

extension PlayerProfile {
    public var packState: PackState {
        get { packs ?? PackState(seed: 0x5EED_5EED) }
        set { packs = newValue }
    }

    /// Buys and opens a pack.
    public mutating func openPack(_ id: String, rules: PackRules, now: Date = Date(), makeID: () -> String = { UUID().uuidString }) throws -> [PackDrop] {
        guard let pack = rules.pack(id) else { throw PackError.unknownPack }
        guard pack.forSale else { throw PackError.notForSale }
        if let min = pack.minLevel, level < min { throw PackError.levelTooLow }
        guard coins >= pack.priceCoins else { throw PackError.notEnoughCoins }
        coins -= pack.priceCoins
        var e = econ
        e.record(.init(at: now, coins: -pack.priceCoins, reason: "pack:\(id)"))
        economy = e
        return draw(pack, rules: rules, now: now, makeID: makeID, requestId: "\(id)#\(packState.opened + 1)")
    }

    /// Opens a pack the player was given (level track, Legend levels, earned chance): no charge, never needs to be
    /// for sale.
    public mutating func grantPack(_ id: String, rules: PackRules, now: Date = Date(), makeID: () -> String = { UUID().uuidString }) throws -> [PackDrop] {
        guard let pack = rules.pack(id) else { throw PackError.unknownPack }
        return draw(pack, rules: rules, now: now, makeID: makeID, requestId: "grant:\(id)#\(packState.opened + 1)")
    }

    /// Buys a pack once per `requestId`: a repeat of a request already handled (a double tap, or a retry after the
    /// app closed) returns that pack's reveal and charges nothing.
    public mutating func buyPack(_ id: String, requestId: String, rules: PackRules, now: Date = Date(),
                                 makeID: () -> String = { UUID().uuidString }) throws -> PackReveal {
        if let r = econ.pendingReveal, r.requestId == requestId { return r }
        guard let pack = rules.pack(id) else { throw PackError.unknownPack }
        guard pack.forSale else { throw PackError.notForSale }
        if let min = pack.minLevel, level < min { throw PackError.levelTooLow }
        guard coins >= pack.priceCoins else { throw PackError.notEnoughCoins }
        coins -= pack.priceCoins
        var e = econ
        e.record(.init(at: now, coins: -pack.priceCoins, reason: "pack:\(id)"))
        economy = e
        _ = draw(pack, rules: rules, now: now, makeID: makeID, requestId: requestId)
        return econ.pendingReveal!
    }

    /// Unopened packs the player has earned (level track, Legend levels, Perfect 10s), by pack id.
    public var packCredits: [String: Int] { prog.packCredits.filter { $0.value > 0 } }

    /// Opens one earned pack. Once per `requestId`, like `buyPack`: a repeat returns the same reveal and uses no
    /// second credit.
    public mutating func openCredit(_ id: String, requestId: String, rules: PackRules, now: Date = Date(),
                                    makeID: () -> String = { UUID().uuidString }) throws -> PackReveal {
        if let r = econ.pendingReveal, r.requestId == requestId { return r }
        guard let pack = rules.pack(id) else { throw PackError.unknownPack }
        guard (prog.packCredits[id] ?? 0) > 0 else { throw PackError.noCredit }
        var p = prog
        let left = (p.packCredits[id] ?? 0) - 1
        p.packCredits[id] = left > 0 ? left : nil
        progress = p
        _ = draw(pack, rules: rules, now: now, makeID: makeID, requestId: requestId)
        return econ.pendingReveal!
    }

    /// Marks the next drop of the pending reveal as seen. Clears the reveal once every drop has been seen.
    public mutating func advanceReveal() {
        var e = econ
        guard var r = e.pendingReveal else { return }
        r.shown += 1
        e.pendingReveal = r.done ? nil : r
        economy = e
    }

    /// Skips to the end of the pending reveal.
    public mutating func finishReveal() {
        var e = econ
        e.pendingReveal = nil
        economy = e
    }

    /// After a ride: raises the free-pack chance and rolls it. Returns the pack id to grant on a hit (then the chance
    /// starts over), or nil.
    public mutating func rollEarnedPack(scoreMilli: Int, rules: PackRules) -> String? {
        guard let c = rules.earnedChance, scoreMilli >= c.minScoreMilli else { return nil }
        var e = econ
        let chance = min(c.maxPermille, max(c.startPermille, e.earnedPackChancePermille) + c.perRidePermille)
        var st = packState
        let hit = st.below(1000) < chance
        packState = st
        e.earnedPackChancePermille = hit ? c.startPermille : chance
        economy = e
        return hit ? c.packId : nil
    }

    private mutating func draw(_ pack: PackRules.Pack, rules: PackRules, now: Date, makeID: () -> String, requestId: String) -> [PackDrop] {
        var st = packState
        var drops: [PackDrop] = []
        var gotEpic = false, gotLegendary = false, gotBoard = false
        let table = rules.table(pack)
        for slot in 0..<max(1, pack.items) {
            let first = slot == 0
            let board = first && (pack.boardPermille >= 1000 || st.below(1000) < pack.boardPermille || st.sinceBoard + 1 >= rules.pity.boardWithin)
            var rarity = Self.roll(&st, table)
            if first && st.sinceLegendary + 1 >= rules.pity.legendaryWithin { rarity = .legendary }
            else if first && st.sinceEpicOrBetter + 1 >= rules.pity.epicOrBetterWithin && !Self.epicOrBetter(rarity) { rarity = .epic }
            gotEpic = gotEpic || Self.epicOrBetter(rarity)
            gotLegendary = gotLegendary || rarity == .legendary
            gotBoard = gotBoard || board
            drops.append(board ? drawBoard(rarity, &st, rules, now, makeID) : drawCosmetic(rarity, &st, rules, now, makeID))
        }
        st.opened += 1
        st.sinceEpicOrBetter = gotEpic ? 0 : st.sinceEpicOrBetter + 1
        st.sinceLegendary = gotLegendary ? 0 : st.sinceLegendary + 1
        st.sinceBoard = gotBoard ? 0 : st.sinceBoard + 1
        packState = st
        var e = econ
        e.pendingReveal = PackReveal(requestId: requestId, packId: pack.id, at: now, drops: drops.map { Self.revealDrop($0, rules.catalog) }, shown: 0)
        for d in drops {
            switch d {
            case .duplicate(let r, let c): e.record(.init(at: now, coins: c, reason: "duplicate:\(r.rawValue)"))
            case .coins(let r, let c): e.record(.init(at: now, coins: c, reason: "refund:\(r.rawValue)"))
            case .item: break
            }
        }
        economy = e
        return drops
    }

    static func revealDrop(_ d: PackDrop, _ catalog: CollectionCatalog?) -> PackReveal.Drop {
        switch d {
        case .item(let i):
            let design = i.board.map { catalog?.designId($0, rarity: i.rarity) ?? BoardDesign.generatedId($0, rarity: i.rarity) } ?? i.cosmeticId
            return .init(kind: "item", rarity: i.rarity, itemId: i.id, designId: design, coins: 0)
        case .duplicate(let r, let c): return .init(kind: "duplicate", rarity: r, itemId: nil, designId: nil, coins: c)
        case .coins(let r, let c): return .init(kind: "coins", rarity: r, itemId: nil, designId: nil, coins: c)
        }
    }

    static func epicOrBetter(_ r: Rarity) -> Bool { r == .epic || r == .legendary }

    static func roll(_ st: inout PackState, _ rules: PackRules) -> Rarity { roll(&st, rules.rarityPermille) }

    static func roll(_ st: inout PackState, _ table: [String: Int]) -> Rarity {
        let weights = Rarity.allCases.map { max(0, table[$0.rawValue] ?? 0) }
        var k = st.below(max(1, weights.reduce(0, +)))
        for (r, w) in zip(Rarity.allCases, weights) {
            if k < w { return r }
            k -= w
        }
        return .common
    }

    private func ownsBoard(_ d: BoardDesign) -> Bool { inventory.contains { $0.board == d } }

    private func ownsShape(_ d: BoardDesign) -> Bool { inventory.contains { $0.board?.shapeKey == d.shapeKey } }

    private mutating func duplicate(_ rarity: Rarity, _ rules: PackRules, id: String?, now: Date, kind: OwnedItem.Kind) -> PackDrop {
        coins += rules.refund(rarity)
        if let id { logDesign(id, rarity: rarity, kind: kind, now: now) }
        return .duplicate(rarity, coins: rules.refund(rarity))
    }

    private mutating func drawBoard(_ rarity: Rarity, _ st: inout PackState, _ rules: PackRules, _ now: Date, _ makeID: () -> String) -> PackDrop {
        guard let catalog = rules.catalog else { return drawLegacyBoard(rarity, &st, rules, now, makeID) }
        // Packs only hold boards of classes the player can already ride, so a pack never skips the Career or level
        // milestone that earns the midlength and the gun.
        let owned = ownedClasses(catalog)
        let classes = catalog.boards.classes.filter { owned.contains($0.id) }
        if let graphics = catalog.boards.generated.graphics[rarity.rawValue], !graphics.isEmpty, !classes.isEmpty {
            // Generated (Epic, Legendary): a random combination, never one the player already owns while any remain.
            var all: [BoardDesign] = []
            for c in classes { for n in c.noses { for t in c.tails { for g in graphics { for s in 0..<catalog.boards.generated.schemes {
                all.append(BoardDesign(cls: c.id, nose: n, tail: t, graphic: g, scheme: s))
            } } } } }
            let start = st.below(all.count)
            var pick = all[start]
            for k in 0..<all.count {
                let d = all[(start + k) % all.count]
                if !ownsBoard(d) { pick = d; break }
            }
            let id = BoardDesign.generatedId(pick, rarity: rarity)
            if ownsBoard(pick) { return duplicate(rarity, rules, id: id, now: now, kind: .board) }
            logDesign(id, rarity: rarity, kind: .board, now: now)
            return .item(add(board: pick, rarity: rarity, source: "pack", now: now, id: makeID()))
        }
        let pool = catalog.fixedBoards(from: "pack", rarity: rarity).filter { owned.contains($0.board.cls) }
        guard !pool.isEmpty else { coins += rules.refund(rarity); return .coins(rarity, coins: rules.refund(rarity)) }
        let pick = pool[st.below(pool.count)]
        // A fixed design already owned (in any colour) is a duplicate.
        if ownsShape(pick.board) { return duplicate(rarity, rules, id: pick.id, now: now, kind: .board) }
        logDesign(pick.id, rarity: rarity, kind: .board, now: now)
        return .item(add(board: pick.board, rarity: rarity, source: "pack", now: now, id: makeID()))
    }

    private mutating func drawCosmetic(_ rarity: Rarity, _ st: inout PackState, _ rules: PackRules, _ now: Date, _ makeID: () -> String) -> PackDrop {
        let pool: [(id: String, rarity: Rarity)] = rules.catalog.map { $0.cosmetics(from: "pack", rarity: rarity).map { ($0.id, $0.rarity) } }
            ?? (rules.cosmetics ?? []).filter { $0.rarity == rarity }.map { ($0.id, $0.rarity) }
        guard !pool.isEmpty else { coins += rules.refund(rarity); return .coins(rarity, coins: rules.refund(rarity)) }
        var pick = pool[st.below(pool.count)]
        // The best items never repeat while new ones remain.
        if Self.epicOrBetter(rarity), ownsCosmetic(pick.id) {
            let unowned = pool.filter { !ownsCosmetic($0.id) }
            if !unowned.isEmpty { pick = unowned[st.below(unowned.count)] }
        }
        if ownsCosmetic(pick.id) { return duplicate(rarity, rules, id: pick.id, now: now, kind: .cosmetic) }
        logDesign(pick.id, rarity: rarity, kind: .cosmetic, now: now)
        return .item(add(cosmetic: pick.id, rarity: rarity, source: "pack", now: now, id: makeID()))
    }

    /// Packs from a data/packs.json that still lists its own boards (before data/collection.json).
    private mutating func drawLegacyBoard(_ rarity: Rarity, _ st: inout PackState, _ rules: PackRules, _ now: Date, _ makeID: () -> String) -> PackDrop {
        if let G = rules.generated, let graphics = G.graphics[rarity.rawValue], !graphics.isEmpty {
            let classes = ["shortboard", "midlength", "gun", "longboard"]
            var design = BoardDesign(cls: "shortboard", nose: "pointed", tail: "squash", graphic: graphics[0], scheme: 0)
            for _ in 0..<32 {
                design = BoardDesign(cls: classes[st.below(classes.count)], nose: G.noses[st.below(G.noses.count)],
                                     tail: G.tails[st.below(G.tails.count)], graphic: graphics[st.below(graphics.count)],
                                     scheme: st.below(G.schemes))
                if !ownsBoard(design) { break }
            }
            if ownsBoard(design) { coins += rules.refund(rarity); return .duplicate(rarity, coins: rules.refund(rarity)) }
            return .item(add(board: design, rarity: rarity, source: "pack", now: now, id: makeID()))
        }
        let pool = (rules.fixedBoards ?? []).filter { $0.rarity == rarity }
        guard !pool.isEmpty else { coins += rules.refund(rarity); return .coins(rarity, coins: rules.refund(rarity)) }
        let pick = pool[st.below(pool.count)].board
        if ownsShape(pick) { coins += rules.refund(rarity); return .duplicate(rarity, coins: rules.refund(rarity)) }
        return .item(add(board: pick, rarity: rarity, source: "pack", now: now, id: makeID()))
    }

    public func ownsCosmetic(_ id: String) -> Bool { inventory.contains { $0.cosmeticId == id } }

    /// Adds a cosmetic the player now owns.
    @discardableResult
    public mutating func add(cosmetic: String, rarity: Rarity, source: String, now: Date = Date(), id: String = UUID().uuidString) -> OwnedItem {
        let item = OwnedItem(id: id, kind: .cosmetic, board: nil, cosmeticId: cosmetic, rarity: rarity, acquiredAt: now,
                             source: source, history: [OwnedItem.Event(at: now, what: "acquired:\(source)")], serial: nil)
        inventory.append(item)
        return item
    }
}
