// Saved state for the collection, packs, store, riding styles and outfits. One optional field on the profile
// (`economy`), decoded leniently so a save from any earlier version, or one missing a newer key, still loads.
import Foundation

public struct EconomyState: Codable, Equatable {
    /// One coin movement this module made (spends, refunds, set rewards, purchases). Ride earnings are not logged
    /// here. The log keeps the last `ledgerLimit` entries; the totals cover everything.
    public struct CoinEntry: Codable, Equatable {
        public let at: Date
        /// Positive = coins in, negative = coins out.
        public let coins: Int
        public let reason: String
        public init(at: Date, coins: Int, reason: String) { self.at = at; self.coins = coins; self.reason = reason }
    }

    /// Collection log by design or wearable id.
    public var designs: [String: DesignRecord] = [:]
    public var claimedSets: [String] = []
    /// Legacy: set-reward titles now go to `prog.titles` with the Career titles.
    public var titles: [String] = []
    /// Riding styles owned (bought or granted). The default style is always owned and not listed.
    public var ownedStyles: [String] = []
    public var equippedStyle: String?
    public var styleTrial: StyleTrial?
    public var store = StoreState()
    /// A pack bought but not yet fully shown. Its contents are already in the inventory: the reveal can resume
    /// after the app is closed mid-opening, and nothing is charged or granted twice.
    public var pendingReveal: PackReveal?
    public var earnedPackChancePermille = 0
    public var outfit = Outfit()
    /// Mode passes owned (e.g. Free Surf access to breaks). Never unlocks Career.
    public var passes: [String] = []
    public var ledger: [CoinEntry] = []
    public var coinsSpent = 0
    public var coinsRefunded = 0
    /// Coins bought with real money. Always 0 in the beta (earned-only).
    public var coinsPurchased = 0
    /// Riding styles opened by beta access (product scope 2026-12-11), so they can be taken back without touching a
    /// style the player bought or earned. Items opened by beta access carry `source == "beta"` instead.
    public var betaStyles: [String] = []

    public static let ledgerLimit = 200

    public init() {}

    mutating func record(_ e: CoinEntry) {
        if e.coins < 0 { coinsSpent += -e.coins }
        else if e.reason.hasPrefix("duplicate") || e.reason.hasPrefix("refund") { coinsRefunded += e.coins }
        ledger.append(e)
        if ledger.count > Self.ledgerLimit { ledger.removeFirst(ledger.count - Self.ledgerLimit) }
    }

    enum CodingKeys: String, CodingKey {
        case designs, claimedSets, titles, ownedStyles, equippedStyle, styleTrial, store, pendingReveal
        case earnedPackChancePermille, outfit, passes, ledger, coinsSpent, coinsRefunded, coinsPurchased, betaStyles
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        designs = try c.decodeIfPresent([String: DesignRecord].self, forKey: .designs) ?? [:]
        claimedSets = try c.decodeIfPresent([String].self, forKey: .claimedSets) ?? []
        titles = try c.decodeIfPresent([String].self, forKey: .titles) ?? []
        ownedStyles = try c.decodeIfPresent([String].self, forKey: .ownedStyles) ?? []
        equippedStyle = try c.decodeIfPresent(String.self, forKey: .equippedStyle)
        styleTrial = try c.decodeIfPresent(StyleTrial.self, forKey: .styleTrial)
        store = try c.decodeIfPresent(StoreState.self, forKey: .store) ?? StoreState()
        pendingReveal = try c.decodeIfPresent(PackReveal.self, forKey: .pendingReveal)
        earnedPackChancePermille = try c.decodeIfPresent(Int.self, forKey: .earnedPackChancePermille) ?? 0
        outfit = try c.decodeIfPresent(Outfit.self, forKey: .outfit) ?? Outfit()
        passes = try c.decodeIfPresent([String].self, forKey: .passes) ?? []
        ledger = try c.decodeIfPresent([CoinEntry].self, forKey: .ledger) ?? []
        coinsSpent = try c.decodeIfPresent(Int.self, forKey: .coinsSpent) ?? 0
        coinsRefunded = try c.decodeIfPresent(Int.self, forKey: .coinsRefunded) ?? 0
        coinsPurchased = try c.decodeIfPresent(Int.self, forKey: .coinsPurchased) ?? 0
        betaStyles = try c.decodeIfPresent([String].self, forKey: .betaStyles) ?? []
    }
}

/// What the surfer wears: one wearable per slot, plus the free appearance. The water fit shows on the gameplay
/// sprite; the menu avatar shows the land fit (or the water fit when `menuShowsWater`), with accessories on both.
public struct Outfit: Codable, Equatable {
    public var slots: [String: String] = [:]
    public var hair: String?
    public var hairColour: String?
    public var skin: String?
    public var menuShowsWater = false

    public init() {}

    enum CodingKeys: String, CodingKey { case slots, hair, hairColour, skin, menuShowsWater }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        slots = try c.decodeIfPresent([String: String].self, forKey: .slots) ?? [:]
        hair = try c.decodeIfPresent(String.self, forKey: .hair)
        hairColour = try c.decodeIfPresent(String.self, forKey: .hairColour)
        skin = try c.decodeIfPresent(String.self, forKey: .skin)
        menuShowsWater = try c.decodeIfPresent(Bool.self, forKey: .menuShowsWater) ?? false
    }
}

public enum OutfitError: Error, Equatable { case unknownItem, notOwned, unknownAppearance }

extension PlayerProfile {
    /// Wears an owned wearable in its slot. A wetsuit clears boardshorts and a top; boardshorts or a top clear a wetsuit.
    public mutating func wear(_ id: String, catalog: CollectionCatalog) throws {
        guard let c = catalog.cosmetic(id), let slot = catalog.slots[c.slot] else { throw OutfitError.unknownItem }
        guard ownsCosmetic(id) || c.sources.contains("starter") else { throw OutfitError.notOwned }
        var e = econ
        for r in slot.replaces ?? [] { e.outfit.slots[r] = nil }
        for (other, s) in catalog.slots where (s.replaces ?? []).contains(c.slot) { e.outfit.slots[other] = nil }
        e.outfit.slots[c.slot] = id
        economy = e
    }

    public mutating func takeOff(slot: String) {
        var e = econ
        e.outfit.slots[slot] = nil
        economy = e
    }

    /// Free appearance (decided: every hairstyle, hair colour and skin tone is free).
    public mutating func setAppearance(hair: String? = nil, hairColour: String? = nil, skin: String? = nil,
                                       catalog: CollectionCatalog) throws {
        let a = catalog.appearance
        if let h = hair, !a.hair.contains(h) { throw OutfitError.unknownAppearance }
        if let h = hairColour, !a.hairColours.contains(h) { throw OutfitError.unknownAppearance }
        if let s = skin, !a.skins.contains(s) { throw OutfitError.unknownAppearance }
        var e = econ
        if let h = hair { e.outfit.hair = h }
        if let h = hairColour { e.outfit.hairColour = h }
        if let s = skin { e.outfit.skin = s }
        economy = e
    }

    /// The wearable ids to draw on a surface ("ride" or "menu"), one per visible slot, sorted by slot name.
    public func wornItems(on surface: String, catalog: CollectionCatalog) -> [String] {
        let o = econ.outfit
        let anyLand = o.slots.keys.contains { catalog.slots[$0]?.fit == "land" }
        let menuWater = surface == "menu" && (o.menuShowsWater || !anyLand)
        return o.slots.sorted { $0.key < $1.key }.compactMap { slot, id in
            guard let s = catalog.slots[slot], s.surfaces.contains(surface) else { return nil }
            if surface == "menu" {
                if s.fit == "water" && !menuWater { return nil }
                if s.fit == "land" && menuWater { return nil }
            }
            return id
        }
    }
}
