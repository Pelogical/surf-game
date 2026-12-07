// Packs: bought with coins, three items (or one board), rarity by published odds, guaranteed drops after a run of
// bad luck, and coins back for duplicates. Numbers in data/packs.json, all provisional. Deterministic from the
// profile's own seed, so a pack can be tested and replayed.
import Foundation

public struct PackRules: Decodable, Equatable {
    public struct Pack: Decodable, Equatable {
        public let id: String
        public let label: String
        public let priceCoins: Int
        public let items: Int
        /// Chance per pack (1000 = always) that the first item is a board.
        public let boardPermille: Int
    }
    public struct Pity: Decodable, Equatable {
        public let epicOrBetterWithin: Int
        public let legendaryWithin: Int
        public let boardWithin: Int
    }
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
    }

    public let rarityPermille: [String: Int]
    public let packs: [Pack]
    public let pity: Pity
    public let duplicateRefundCoins: [String: Int]
    public let fixedBoards: [FixedBoard]
    public let generated: Generated
    public let cosmetics: [Cosmetic]

    public static func load(_ url: URL) throws -> PackRules {
        try JSONDecoder().decode(PackRules.self, from: Data(contentsOf: url))
    }

    public func pack(_ id: String) -> Pack? { packs.first { $0.id == id } }

    func refund(_ r: Rarity) -> Int { duplicateRefundCoins[r.rawValue] ?? 0 }

    /// The odds shown before buying (Apple guideline 3.1.1): rarity chances, and the board chance, in permille.
    public func oddsLines(_ packId: String) -> [String] {
        guard let p = pack(packId) else { return [] }
        let total = Rarity.allCases.reduce(0) { $0 + (rarityPermille[$1.rawValue] ?? 0) }
        func pct(_ permille: Int, of whole: Int) -> String {
            let tenths = whole == 0 ? 0 : (permille * 1000 + whole / 2) / whole
            return "\(tenths / 10).\(tenths % 10)%"
        }
        var lines = Rarity.allCases.map { "\($0.rawValue.uppercased())  \(pct(rarityPermille[$0.rawValue] ?? 0, of: total))" }
        if p.boardPermille < 1000 { lines.append("BOARD IN PACK  \(pct(p.boardPermille, of: 1000))") }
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

public enum PackError: Error, Equatable { case unknownPack, notEnoughCoins }

extension PlayerProfile {
    public var packState: PackState {
        get { packs ?? PackState(seed: 0x5EED_5EED) }
        set { packs = newValue }
    }

    /// Buys and opens a pack.
    public mutating func openPack(_ id: String, rules: PackRules, now: Date = Date(), makeID: () -> String = { UUID().uuidString }) throws -> [PackDrop] {
        guard let pack = rules.pack(id) else { throw PackError.unknownPack }
        guard coins >= pack.priceCoins else { throw PackError.notEnoughCoins }
        coins -= pack.priceCoins
        var st = packState
        var drops: [PackDrop] = []
        var gotEpic = false, gotLegendary = false, gotBoard = false
        for slot in 0..<max(1, pack.items) {
            let first = slot == 0
            let board = first && (pack.boardPermille >= 1000 || st.below(1000) < pack.boardPermille || st.sinceBoard + 1 >= rules.pity.boardWithin)
            var rarity = Self.roll(&st, rules)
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
        return drops
    }

    static func epicOrBetter(_ r: Rarity) -> Bool { r == .epic || r == .legendary }

    static func roll(_ st: inout PackState, _ rules: PackRules) -> Rarity {
        let weights = Rarity.allCases.map { max(0, rules.rarityPermille[$0.rawValue] ?? 0) }
        var k = st.below(max(1, weights.reduce(0, +)))
        for (r, w) in zip(Rarity.allCases, weights) {
            if k < w { return r }
            k -= w
        }
        return .common
    }

    private func ownsBoard(_ d: BoardDesign) -> Bool { inventory.contains { $0.board == d } }

    private mutating func drawBoard(_ rarity: Rarity, _ st: inout PackState, _ rules: PackRules, _ now: Date, _ makeID: () -> String) -> PackDrop {
        let G = rules.generated
        if let graphics = G.graphics[rarity.rawValue], !graphics.isEmpty {
            // Generated (Epic, Legendary): a random combination, never one the player already owns.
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
        let pool = rules.fixedBoards.filter { $0.rarity == rarity }
        guard !pool.isEmpty else { coins += rules.refund(rarity); return .coins(rarity, coins: rules.refund(rarity)) }
        let pick = pool[st.below(pool.count)].board
        // A fixed design already owned (in any colour) is a duplicate.
        let owned = inventory.contains { b in
            guard let o = b.board else { return false }
            return o.cls == pick.cls && o.nose == pick.nose && o.tail == pick.tail && o.graphic == pick.graphic
        }
        if owned { coins += rules.refund(rarity); return .duplicate(rarity, coins: rules.refund(rarity)) }
        return .item(add(board: pick, rarity: rarity, source: "pack", now: now, id: makeID()))
    }

    private mutating func drawCosmetic(_ rarity: Rarity, _ st: inout PackState, _ rules: PackRules, _ now: Date, _ makeID: () -> String) -> PackDrop {
        let pool = rules.cosmetics.filter { $0.rarity == rarity }
        guard !pool.isEmpty else { coins += rules.refund(rarity); return .coins(rarity, coins: rules.refund(rarity)) }
        let pick = pool[st.below(pool.count)]
        if ownsCosmetic(pick.id) { coins += rules.refund(rarity); return .duplicate(rarity, coins: rules.refund(rarity)) }
        return .item(add(cosmetic: pick.id, rarity: rarity, source: "pack", now: now, id: makeID()))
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
