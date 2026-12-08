// The front end's view of the meta game, over PlayerProgress (SurfMeta) and the bundled data.
//
// Provisional parts, each to be replaced by its owner's API without touching any screen:
//  - Shop shelves, prices and the weekly/daily rotation: a stand-in until WS04's store (PR 7, `refreshStore()`, `buy`).
//  - Worn outfit, riding style ownership and equip: kept in UserDefaults here until WS04's `wear` / `equipStyle`.
//  - Career: Newport from data/campaign.json with no challenges yet, until WS03's CareerRules.
//  - Board classes: the five decided ids; a class shows as unlocked when the player owns a board of it.
import Foundation
import SurfFrontEnd
import SurfMeta

final class MetaAdapter: GameDataPort {
    let progress: PlayerProgress
    private let defaults: UserDefaults
    private let stylesData: [StyleRecord]

    struct StyleRecord {
        let id: String, name: String, archetype: String, level: Int, coins: Int, skill: String?
    }

    init(progress: PlayerProgress, bundle: Bundle = .main, defaults: UserDefaults = .standard) {
        self.progress = progress
        self.defaults = defaults
        stylesData = Self.loadStyles(bundle)
    }

    private var profile: PlayerProfile { progress.profile }

    // MARK: player

    var player: PlayerSummary {
        PlayerSummary(level: profile.level, xp: profile.xp, xpForLevel: profile.xpToNextLevel(progress.rules), coins: profile.coins,
                      tokens: profile.unspentTokens, rides: profile.rides, bestWaveMilli: profile.bestScoreMilli)
    }

    // MARK: quiver

    /// The decided classes and ids (INTEGRATION.md), with plain-words descriptions (per class, never per design).
    static let classes: [(id: String, label: String, blurb: String, hint: String)] = [
        ("shortboard", "SHORTBOARD", "FAST, LOOSE AND SHARP. BEST IN GOOD WAVES, CHEST HIGH AND UP", "A STARTER BOARD"),
        ("fish", "FISH", "QUICK SPEED IN SMALL, SOFT WAVES. WIDE AND FORGIVING", "ARRIVES WITH THE BOARD UPDATE"),
        ("midlength", "MIDLENGTH", "EASY PADDLING, SMOOTH RAIL, STEADY. GOOD IN MOST WAVES", "CLEAR TIER 1 IN CAREER"),
        ("longboard", "LONGBOARD", "CATCHES EVERYTHING AND GLIDES. SLOW TO TURN", "A STARTER BOARD"),
        ("gun", "GUN", "HOLDS A LINE IN THE BIGGEST WAVES. STIFF IN SMALL ONES", "REACH LEVEL 13"),
    ]

    var boardClasses: [BoardClassInfo] {
        Self.classes.map { c in
            let open = progress.rules.boardClasses.contains(c.id) && !profile.boards(of: c.id).isEmpty
            return BoardClassInfo(id: c.id, label: c.label, blurb: c.blurb, unlocked: open, unlockHint: open ? nil : c.hint)
        }
    }

    func boards(ofClass cls: String) -> [BoardInfo] {
        let on = profile.quiver[cls]
        return profile.boards(of: cls).compactMap { i in
            guard let b = i.board else { return nil }
            return BoardInfo(id: i.id, cls: b.cls, name: Format.label(b.graphic) + " " + Format.label(b.tail),
                             rarity: ItemRarity(rawValue: i.rarity.rawValue) ?? .common, nose: b.nose, tail: b.tail, graphic: b.graphic,
                             scheme: b.scheme, source: i.source, acquiredAt: i.acquiredAt, equipped: i.id == on)
        }
    }

    var rideClass: String { profile.rideClass }

    func setRideClass(_ cls: String) {
        guard boardClasses.contains(where: { $0.id == cls && $0.unlocked }) else { return }
        progress.setRideClass(cls)
    }

    func equipBoard(_ id: String) -> Bool {
        guard profile.item(id)?.kind == .board else { return false }
        progress.equip(id)
        if let cls = profile.item(id)?.board?.cls { progress.setRideClass(cls) }
        return true
    }

    // MARK: character

    private static let categories: [CosmeticSlot: String] = [.head: "head", .top: "rashguard", .trunks: "boardshorts", .wetsuit: "wetsuit"]
    private static let nouns: [CosmeticSlot: String] = [.head: "", .top: "TOP", .trunks: "TRUNKS", .wetsuit: "SUIT"]

    static func itemName(_ id: String, slot: CosmeticSlot) -> String {
        var parts = id.split(separator: "-").map(String.init)
        if parts.count > 1 { parts.removeFirst() }
        let base = parts.joined(separator: " ").uppercased()
        let noun = nouns[slot] ?? ""
        return noun.isEmpty || base.contains(noun) ? base : base + " " + noun
    }

    private var catalogue: [PackRules.Cosmetic] { progress.packRules?.cosmetics ?? [] }

    func cosmetics(in slot: CosmeticSlot) -> [CosmeticInfo] {
        guard let cat = Self.categories[slot] else { return [] }
        let worn = outfit[slot]
        return catalogue.filter { $0.category == cat }.map { c in
            let owned = profile.ownsCosmetic(c.id)
            return CosmeticInfo(id: c.id, slot: slot, name: Self.itemName(c.id, slot: slot), rarity: ItemRarity(rawValue: c.rarity.rawValue) ?? .common,
                                owned: owned, equipped: worn == c.id, source: owned ? nil : "PACKS OR THE SHOP")
        }.sorted { ($0.owned ? 0 : 1, $0.rarity) < ($1.owned ? 0 : 1, $1.rarity) }
    }

    private static let outfitKey = "frontEnd.outfit.v1"

    var outfit: [CosmeticSlot: String] {
        var out: [CosmeticSlot: String] = [:]
        if let d = defaults.dictionary(forKey: Self.outfitKey) as? [String: String] {
            for (k, v) in d { if let s = CosmeticSlot(rawValue: k), profile.ownsCosmetic(v) { out[s] = v } }
        }
        // Nobody surfs without trunks or a suit: the first owned trunks by default.
        if out[.trunks] == nil && out[.wetsuit] == nil,
           let first = catalogue.first(where: { $0.category == "boardshorts" && profile.ownsCosmetic($0.id) }) { out[.trunks] = first.id }
        return out
    }

    func equipCosmetic(_ id: String?, in slot: CosmeticSlot) -> Bool {
        var d = (defaults.dictionary(forKey: Self.outfitKey) as? [String: String]) ?? [:]
        if let id = id {
            guard profile.ownsCosmetic(id) else { return false }
            d[slot.rawValue] = id
            if slot == .wetsuit { d[CosmeticSlot.trunks.rawValue] = nil; d[CosmeticSlot.top.rawValue] = nil }
            if slot == .trunks || slot == .top { d[CosmeticSlot.wetsuit.rawValue] = nil }
        } else {
            d[slot.rawValue] = nil
        }
        defaults.set(d, forKey: Self.outfitKey)
        return true
    }

    // MARK: riding styles (looks only)

    private static func loadStyles(_ bundle: Bundle) -> [StyleRecord] {
        let fallback = [StyleRecord(id: "fundamentals", name: "Fundamentals", archetype: "Balanced baseline", level: 1, coins: 0, skill: nil)]
        guard let url = bundle.url(forResource: "riding_styles", withExtension: "json"), let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let list = root["styles"] as? [[String: Any]] else {
            return fallback
        }
        let parsed: [StyleRecord] = list.compactMap { s in
            guard let id = s["id"] as? String, let name = s["name"] as? String else { return nil }
            let unlock = s["unlock"] as? [String: Any]
            let skill = (unlock?["skill"] as? [String: Any])?["label"] as? String
            return StyleRecord(id: id, name: name, archetype: s["archetype"] as? String ?? "", level: unlock?["level"] as? Int ?? 1,
                               coins: unlock?["coins"] as? Int ?? 0, skill: skill)
        }
        return parsed.isEmpty ? fallback : parsed
    }

    private static let styleKey = "frontEnd.style.v1", ownedStylesKey = "frontEnd.ownedStyles.v1"
    private var ownedStyles: Set<String> {
        Set(defaults.stringArray(forKey: Self.ownedStylesKey) ?? []).union(stylesData.filter { $0.coins == 0 }.map(\.id))
    }

    var styles: [StyleInfo] {
        let on = defaults.string(forKey: Self.styleKey) ?? stylesData.first?.id
        return stylesData.map { s in
            let owned = ownedStyles.contains(s.id)
            let locked: String? = owned ? nil : (profile.level < s.level ? "LEVEL \(s.level)" : nil)
            return StyleInfo(id: s.id, name: s.name.uppercased(), archetype: s.archetype.uppercased(), owned: owned, equipped: owned && s.id == on,
                             lockedReason: locked, priceCoins: owned ? nil : s.coins)
        }
    }

    func equipStyle(_ id: String) -> Bool {
        guard ownedStyles.contains(id) else { return false }
        defaults.set(id, forKey: Self.styleKey)
        return true
    }

    // MARK: attributes

    /// Perks Jack decided (progression_proposal_v2.json, attributes.perks), shown behind Details until WS03 ships them.
    private static let perks: [String: [AttributeInfo.Perk]] = [
        "technique": [.init(rank: 5, text: "QUICK RECOVERY"), .init(rank: 10, text: "COMBO LINK")],
        "stoke": [.init(rank: 5, text: "WAVE SENSE"), .init(rank: 10, text: "CHARGER")],
        "style": [.init(rank: 5, text: "GOUGE-TIER TURNS"), .init(rank: 10, text: "MASSIVE-TIER TURNS")],
    ]

    var attributes: [AttributeInfo] {
        progress.rules.stats.map { s in
            AttributeInfo(id: s.id, label: s.label.uppercased(), blurb: s.blurb.uppercased(), rank: profile.rank(s.id),
                          maxRank: progress.rules.maxRank, perks: Self.perks[s.id] ?? [])
        }
    }

    func spendToken(on id: String) -> Bool {
        let before = profile.rank(id)
        progress.spendToken(on: id)
        return profile.rank(id) > before
    }

    // MARK: shop (provisional until WS04's store)

    /// Stand-in prices by rarity (coins). WS04 owns the real table.
    static let wearablePrice: [ItemRarity: Int] = [.common: 150, .uncommon: 400, .rare: 900, .epic: 2000, .legendary: 4500]

    private func pick(_ pool: [PackRules.Cosmetic], count: Int, seed: Int) -> [PackRules.Cosmetic] {
        guard !pool.isEmpty else { return [] }
        var out: [PackRules.Cosmetic] = []
        var x = UInt64(truncatingIfNeeded: seed) &* 0x9E37_79B9_7F4A_7C15 | 1
        while out.count < min(count, pool.count) {
            x ^= x << 13; x ^= x >> 7; x ^= x << 17
            let c = pool[Int(x % UInt64(pool.count))]
            if !out.contains(where: { $0.id == c.id }) { out.append(c) }
        }
        return out
    }

    private func slot(of c: PackRules.Cosmetic) -> CosmeticSlot? { Self.categories.first { $0.value == c.category }?.key }

    func shopItems(now: Date) -> [ShopItem] {
        var items: [ShopItem] = []
        let week = WeeklyClock.week(now), day = WeeklyClock.dayIndex(now)
        let featured = pick(catalogue.filter { $0.rarity == .rare || $0.rarity == .epic }, count: 1, seed: week)
        for c in featured {
            guard let s = slot(of: c) else { continue }
            let r = ItemRarity(rawValue: c.rarity.rawValue) ?? .rare
            items.append(ShopItem(id: c.id, section: .weekly, name: Self.itemName(c.id, slot: s), detail: "THIS WEEK ONLY", rarity: r,
                                  price: .coins(Self.wearablePrice[r] ?? 900), owned: profile.ownsCosmetic(c.id), preview: .cosmetic(s),
                                  endsAt: WeeklyClock.weekEnds(now)))
        }
        let daily = pick(catalogue.filter { [.common, .uncommon, .rare].contains($0.rarity) && !featured.contains($0) }, count: 6, seed: day &* 7 &+ 3)
        for c in daily {
            guard let s = slot(of: c) else { continue }
            let r = ItemRarity(rawValue: c.rarity.rawValue) ?? .common
            items.append(ShopItem(id: c.id, section: .daily, name: Self.itemName(c.id, slot: s), detail: "", rarity: r,
                                  price: .coins(Self.wearablePrice[r] ?? 150), owned: profile.ownsCosmetic(c.id), preview: .cosmetic(s),
                                  endsAt: WeeklyClock.dayEnds(now)))
        }
        for p in progress.packRules?.packs ?? [] {
            items.append(ShopItem(id: "pack:" + p.id, section: .packs, name: p.label, detail: "\(p.items) ITEM\(p.items == 1 ? "" : "S"). ODDS SHOWN BEFORE YOU BUY",
                                  rarity: nil, price: .coins(p.priceCoins), owned: false, preview: .pack))
        }
        for s in styles where !s.owned && s.priceCoins != nil {
            items.append(ShopItem(id: "style:" + s.id, section: .styles, name: s.name, detail: s.archetype + ". LOOKS ONLY", rarity: nil,
                                  price: .coins(s.priceCoins!), owned: false, preview: .style))
        }
        // Real money is never live in this build (no product ids, no StoreKit): shown, clearly unavailable.
        items.append(ShopItem(id: "coins:pouch", section: .coins, name: "COIN POUCH", detail: "", rarity: nil, price: .realMoney("$0.99"), owned: false, preview: .coins))
        items.append(ShopItem(id: "coins:chest", section: .coins, name: "COIN CHEST", detail: "", rarity: nil, price: .realMoney("$4.99"), owned: false, preview: .coins))
        items.append(ShopItem(id: "pass:breaks", section: .passes, name: "ALL BREAKS PASS",
                              detail: "OPENS EVERY BREAK IN FREE SURF. CAREER STOPS, CONTESTS AND CAREER REWARDS STILL UNLOCK BY SURFING THEM.",
                              rarity: nil, price: .realMoney("$4.99"), owned: false, preview: .pass))
        items.append(ShopItem(id: "pass:noads", section: .passes, name: "REMOVE ADS", detail: "THERE ARE NO ADS IN THE BETA", rarity: nil,
                              price: .realMoney("$2.99"), owned: false, preview: .pass))
        return items
    }

    func buy(_ id: String, now: Date) -> PurchaseResult {
        guard let item = shopItems(now: now).first(where: { $0.id == id }) else { return .unavailable("NO LONGER IN THE SHOP") }
        if item.owned { return .alreadyOwned }
        guard case .coins(let price) = item.price else { return .unavailable("NOT AVAILABLE IN THE BETA") }
        guard profile.coins >= price else { return .notEnoughCoins(short: price - profile.coins) }
        switch item.preview {
        case .cosmetic(let slot):
            guard progress.spend(coins: price) else { return .notEnoughCoins(short: price - profile.coins) }
            progress.addCosmetic(id, rarity: Rarity(rawValue: item.rarity?.rawValue ?? "common") ?? .common, source: "store")
            _ = equipCosmetic(id, in: slot)
            return .bought(equipped: true)
        case .style:
            let sid = String(id.dropFirst("style:".count))
            guard progress.spend(coins: price) else { return .notEnoughCoins(short: price - profile.coins) }
            defaults.set(Array(ownedStyles.union([sid])), forKey: Self.ownedStylesKey)
            _ = equipStyle(sid)
            return .bought(equipped: true)
        default:
            return .unavailable("OPEN PACKS FROM THEIR PREVIEW")
        }
    }

    // MARK: packs

    var packStack: [String] { [] }

    func packLabel(_ id: String) -> String { progress.packRules?.pack(id)?.label ?? Format.label(id) + " PACK" }

    func packOdds(_ id: String) -> [String] {
        guard let r = progress.packRules else { return [] }
        return r.oddsLines(id) + ["EPIC OR BETTER WITHIN \(r.pity.epicOrBetterWithin) PACKS", "DUPLICATES TURN INTO COINS"]
    }

    func openPack(_ id: String, fromStack: Bool) -> [PackReveal]? {
        guard !fromStack, let drops = progress.openPackDrops(id) else { return nil }
        return drops.map { d -> PackReveal in
            switch d {
            case .item(let i):
                let r = ItemRarity(rawValue: i.rarity.rawValue) ?? .common
                if let b = i.board { return PackReveal(kind: .board, name: Format.label(b.cls) + " " + Format.label(b.graphic), rarity: r) }
                let c = catalogue.first { $0.id == i.cosmeticId }
                let name = c.flatMap { slot(of: $0) }.map { Self.itemName(i.cosmeticId ?? "", slot: $0) } ?? Format.label(i.cosmeticId ?? "")
                return PackReveal(kind: .cosmetic, name: name, rarity: r)
            case .duplicate(let r, let coins):
                return PackReveal(kind: .duplicate, name: "DUPLICATE", rarity: ItemRarity(rawValue: r.rawValue) ?? .common, coins: coins)
            case .coins(let r, let coins):
                return PackReveal(kind: .coins, name: "COINS", rarity: ItemRarity(rawValue: r.rawValue) ?? .common, coins: coins)
            }
        }
    }

    // MARK: breaks and career

    static let regions: [String: String] = [
        "newport": "California", "malibu": "California", "lower_trestles": "California", "mavericks": "California",
        "snapper_rocks": "Australia", "jeffreys_bay": "South Africa", "uluwatu": "Indonesia", "pipeline": "Hawaii",
        "waimea_bay": "Hawaii", "jaws": "Hawaii", "teahupoo": "Tahiti",
    ]

    var breaks: [BreakInfo] {
        guard let c = progress.campaign else {
            return [BreakInfo(id: "newport", name: "Newport", region: "California", playable: true, unlocked: true, suggestedLevel: 1)]
        }
        return c.breaks.map { b in
            BreakInfo(id: b.id, name: b.name, region: Self.regions[b.id] ?? "World", playable: b.playable,
                      unlocked: profile.isUnlocked(b.id, campaign: c), suggestedLevel: b.level,
                      lockedReason: b.playable ? nil : "Coming in a later build")
        }
    }

    var career: CareerSnapshot {
        let list = breaks
        let stops = list.enumerated().map { (i, b) -> CareerStop in
            let tier = i < 2 ? 1 : i < 5 ? 2 : i < 8 ? 3 : 4
            let state: CareerStop.State = b.playable ? .current : .comingLater
            return CareerStop(breakId: b.id, name: b.name, region: b.region, tier: tier, state: state)
        }
        return CareerSnapshot(stops: stops, next: .waiting("Newport contest arrives with the Career update"))
    }
}
