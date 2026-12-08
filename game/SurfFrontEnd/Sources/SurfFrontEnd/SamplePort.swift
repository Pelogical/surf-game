// A self-contained game for tests and screenshots: a few boards, outfits, styles, shop items and a Newport career
// stop. Nothing here is tuning; the app's real data comes through MetaAdapter.
import Foundation

public final class SamplePort: GameDataPort {
    public var player = PlayerSummary(level: 4, xp: 620, xpForLevel: 1460, coins: 2350, tokens: 1)
    public private(set) var rideClass = "shortboard"
    private var equippedBoard: [String: String] = ["shortboard": "b1", "fish": "b3", "longboard": "b4"]
    private var ownedBoards: [BoardInfo]
    private var wardrobe: [CosmeticInfo]
    private var outfitIds: [CosmeticSlot: String] = [.hair: "hair-mop", .trunks: "shorts-long"]
    private var styleList: [StyleInfo]
    private var ranks: [String: Int] = ["technique": 2, "stoke": 1, "style": 0]
    private var owned: Set<String> = []
    public var packStack: [String] = ["standard"]

    public init() {
        let t = Date(timeIntervalSince1970: 1_796_000_000)
        func board(_ id: String, _ cls: String, _ name: String, _ r: ItemRarity, _ g: String, _ s: Int) -> BoardInfo {
            BoardInfo(id: id, cls: cls, name: name, rarity: r, nose: "pointed", tail: "squash", graphic: g, scheme: s,
                      source: "starter", acquiredAt: t, equipped: false)
        }
        ownedBoards = [board("b1", "shortboard", "SOLID SQUASH", .common, "solid", 0),
                       board("b2", "shortboard", "SUNBURST SWALLOW", .epic, "sunburst", 4),
                       board("b3", "fish", "TWIN KEEL", .common, "stripes", 1),
                       board("b4", "longboard", "NOSE DIP LOG", .common, "nose_dip", 3)]
        wardrobe = [CosmeticInfo(id: "hair-mop", slot: .hair, name: "MOP", rarity: .common, owned: true, equipped: false),
                    CosmeticInfo(id: "hair-buzz", slot: .hair, name: "BUZZ", rarity: .common, owned: true, equipped: false),
                    CosmeticInfo(id: "beanie-camo", slot: .head, name: "CAMO BEANIE", rarity: .rare, owned: false, equipped: false, source: "STANDARD PACK"),
                    CosmeticInfo(id: "tank-white", slot: .top, name: "WHITE TANK", rarity: .common, owned: true, equipped: false),
                    CosmeticInfo(id: "shorts-long", slot: .trunks, name: "LONG TRUNKS", rarity: .common, owned: true, equipped: false),
                    CosmeticInfo(id: "shorts-sunset", slot: .trunks, name: "SUNSET TRUNKS", rarity: .uncommon, owned: true, equipped: false),
                    CosmeticInfo(id: "wetsuit-3-2", slot: .wetsuit, name: "3/2 FULLSUIT", rarity: .uncommon, owned: false, equipped: false, source: "LEVEL 5"),
                    CosmeticInfo(id: "necklace-shell", slot: .accessory, name: "SHELL NECKLACE", rarity: .common, owned: true, equipped: false)]
        styleList = [StyleInfo(id: "fundamentals", name: "FUNDAMENTALS", archetype: "BALANCED BASELINE", owned: true, equipped: true),
                     StyleInfo(id: "groundswell", name: "GROUNDSWELL", archetype: "CLASSIC AND EFFORTLESS", owned: false, equipped: false, priceCoins: 1500),
                     StyleInfo(id: "heavy_rail", name: "HEAVY RAIL", archetype: "POWER SURFING", owned: false, equipped: false, lockedReason: "STYLE RANK 3", priceCoins: 3500)]
    }

    public var boardClasses: [BoardClassInfo] {
        [BoardClassInfo(id: "shortboard", label: "SHORTBOARD", blurb: "FAST AND LOOSE IN GOOD WAVES"),
         BoardClassInfo(id: "fish", label: "FISH", blurb: "SPEED IN SMALL, SOFT WAVES"),
         BoardClassInfo(id: "midlength", label: "MIDLENGTH", blurb: "EASY PADDLING, SMOOTH RAIL", unlocked: false, unlockHint: "CLEAR TIER 1 IN CAREER"),
         BoardClassInfo(id: "longboard", label: "LONGBOARD", blurb: "CATCHES EVERYTHING, GLIDES"),
         BoardClassInfo(id: "gun", label: "GUN", blurb: "HOLDS THE BIGGEST WAVES", unlocked: false, unlockHint: "LEVEL 13")]
    }

    public func boards(ofClass cls: String) -> [BoardInfo] {
        ownedBoards.filter { $0.cls == cls }.map {
            BoardInfo(id: $0.id, cls: $0.cls, name: $0.name, rarity: $0.rarity, nose: $0.nose, tail: $0.tail, graphic: $0.graphic,
                      scheme: $0.scheme, source: $0.source, acquiredAt: $0.acquiredAt, equipped: equippedBoard[cls] == $0.id)
        }
    }

    public func setRideClass(_ cls: String) {
        if boardClasses.contains(where: { $0.id == cls && $0.unlocked }) { rideClass = cls }
    }

    public func equipBoard(_ id: String) -> Bool {
        guard let b = ownedBoards.first(where: { $0.id == id }) else { return false }
        equippedBoard[b.cls] = id
        rideClass = b.cls
        return true
    }

    public func cosmetics(in slot: CosmeticSlot) -> [CosmeticInfo] {
        wardrobe.filter { $0.slot == slot }.map {
            CosmeticInfo(id: $0.id, slot: $0.slot, name: $0.name, rarity: $0.rarity, owned: $0.owned || owned.contains($0.id),
                         equipped: outfitIds[slot] == $0.id, source: $0.source)
        }
    }

    public var outfit: [CosmeticSlot: String] { outfitIds }

    public func equipCosmetic(_ id: String?, in slot: CosmeticSlot) -> Bool {
        guard let id = id else { outfitIds[slot] = nil; return true }
        guard cosmetics(in: slot).contains(where: { $0.id == id && $0.owned }) else { return false }
        outfitIds[slot] = id
        if slot == .wetsuit { outfitIds[.trunks] = nil; outfitIds[.top] = nil }
        if slot == .trunks || slot == .top { outfitIds[.wetsuit] = nil }
        return true
    }

    public var styles: [StyleInfo] { styleList }

    public func equipStyle(_ id: String) -> Bool {
        guard styleList.contains(where: { $0.id == id && $0.owned }) else { return false }
        styleList = styleList.map { StyleInfo(id: $0.id, name: $0.name, archetype: $0.archetype, owned: $0.owned, equipped: $0.id == id,
                                              lockedReason: $0.lockedReason, priceCoins: $0.priceCoins) }
        return true
    }

    public var attributes: [AttributeInfo] {
        [AttributeInfo(id: "technique", label: "TECHNIQUE", blurb: "TIGHTER TURNS, CONTROL BACK SOONER", rank: ranks["technique"]!, maxRank: 10,
                       perks: [.init(rank: 5, text: "QUICK RECOVERY"), .init(rank: 10, text: "COMBO LINK")]),
         AttributeInfo(id: "stoke", label: "STOKE", blurb: "MORE SPEED, CATCH WAVES EARLIER", rank: ranks["stoke"]!, maxRank: 10),
         AttributeInfo(id: "style", label: "STYLE", blurb: "WIDER WINDOWS, MORE XP AND COINS", rank: ranks["style"]!, maxRank: 10)]
    }

    public func spendToken(on id: String) -> Bool {
        guard player.tokens > 0, let r = ranks[id], r < 10 else { return false }
        ranks[id] = r + 1
        player.tokens -= 1
        return true
    }

    public func shopItems(now: Date) -> [ShopItem] {
        let week = WeeklyClock.weekEnds(now), day = WeeklyClock.dayEnds(now)
        let list: [ShopItem] = [
            ShopItem(id: "beanie-camo", section: .weekly, name: "CAMO BEANIE", detail: "WEEKLY DROP", rarity: .rare, price: .coins(900),
                     owned: false, preview: .cosmetic(.head), endsAt: week),
            ShopItem(id: "shorts-sunset", section: .daily, name: "SUNSET TRUNKS", detail: "", rarity: .uncommon, price: .coins(400),
                     owned: true, preview: .cosmetic(.trunks), endsAt: day),
            ShopItem(id: "tank-white", section: .daily, name: "WHITE TANK", detail: "", rarity: .common, price: .coins(150),
                     owned: false, preview: .cosmetic(.top), endsAt: day),
            ShopItem(id: "pack:standard", section: .packs, name: "STANDARD PACK", detail: "3 ITEMS", rarity: nil, price: .coins(300),
                     owned: false, preview: .pack),
            ShopItem(id: "style:groundswell", section: .styles, name: "GROUNDSWELL", detail: "CLASSIC AND EFFORTLESS", rarity: nil,
                     price: .coins(1500), owned: false, preview: .style),
            ShopItem(id: "coins:small", section: .coins, name: "1,000 COINS", detail: "", rarity: nil, price: .realMoney("$0.99"),
                     owned: false, preview: .coins),
            ShopItem(id: "pass:breaks", section: .passes, name: "ALL BREAKS PASS", detail: "OPENS EVERY BREAK IN FREE SURF. CAREER STILL UNLOCKS BY SURFING.",
                     rarity: nil, price: .realMoney("$4.99"), owned: false, preview: .pass),
        ]
        return list.map { i in
            guard owned.contains(i.id) else { return i }
            return ShopItem(id: i.id, section: i.section, name: i.name, detail: i.detail, rarity: i.rarity, price: i.price,
                            owned: true, preview: i.preview, endsAt: i.endsAt)
        }
    }

    public func buy(_ id: String, now: Date) -> PurchaseResult {
        guard let item = shopItems(now: now).first(where: { $0.id == id }) else { return .unavailable("GONE") }
        if item.owned { return .alreadyOwned }
        switch item.price {
        case .realMoney: return .unavailable("NOT AVAILABLE IN THE BETA")
        case .free: break
        case .coins(let c):
            guard player.coins >= c else { return .notEnoughCoins(short: c - player.coins) }
            player.coins -= c
        }
        if item.preview == .pack { return .bought(equipped: false) }
        owned.insert(id)
        if case .cosmetic(let slot) = item.preview {
            if let i = wardrobe.firstIndex(where: { $0.id == id }) {
                let w = wardrobe[i]
                wardrobe[i] = CosmeticInfo(id: w.id, slot: w.slot, name: w.name, rarity: w.rarity, owned: true, equipped: false, source: nil)
            }
            outfitIds[slot] = id
            return .bought(equipped: true)
        }
        return .bought(equipped: false)
    }

    public func packLabel(_ id: String) -> String { Format.label(id) + " PACK" }
    public func packOdds(_ id: String) -> [String] { ["COMMON 60%", "UNCOMMON 25%", "RARE 11%", "EPIC 3.5%", "LEGENDARY 0.5%", "EPIC OR BETTER WITHIN 6 PACKS"] }

    public func openPack(_ id: String, fromStack: Bool) -> [PackReveal]? {
        if fromStack {
            guard let i = packStack.firstIndex(of: id) else { return nil }
            packStack.remove(at: i)
        } else {
            guard player.coins >= 300 else { return nil }
            player.coins -= 300
        }
        return [PackReveal(kind: .cosmetic, name: "SHELL NECKLACE", rarity: .common),
                PackReveal(kind: .duplicate, name: "WHITE TANK", rarity: .common, coins: 20),
                PackReveal(kind: .board, name: "SUNBURST SWALLOW", rarity: .epic)]
    }

    public var breaks: [BreakInfo] {
        [BreakInfo(id: "newport", name: "Newport", region: "California", playable: true, unlocked: true, suggestedLevel: 1),
         BreakInfo(id: "malibu", name: "Malibu", region: "California", playable: false, unlocked: false, suggestedLevel: 2, lockedReason: "Coming in a later build"),
         BreakInfo(id: "pipeline", name: "Pipeline", region: "Hawaii", playable: false, unlocked: false, suggestedLevel: 16, lockedReason: "Coming in a later build")]
    }

    public var career: CareerSnapshot {
        CareerSnapshot(stops: [
            CareerStop(breakId: "newport", name: "Newport", region: "California", tier: 1, state: .current,
                       challenges: [ChallengeInfo(id: "n1", text: "Score a 5 on one wave", done: true),
                                    ChallengeInfo(id: "n2", text: "Link 3 turns on one wave", done: false),
                                    ChallengeInfo(id: "n3", text: "Score a perfect 10", done: false)],
                       reward: "Newport trunks"),
            CareerStop(breakId: "malibu", name: "Malibu", region: "California", tier: 1, state: .comingLater),
            CareerStop(breakId: "pipeline", name: "Pipeline", region: "Hawaii", tier: 3, state: .comingLater),
        ], next: .challenge(breakId: "newport", index: 1, text: "Link 3 turns on one wave"))
    }
}
