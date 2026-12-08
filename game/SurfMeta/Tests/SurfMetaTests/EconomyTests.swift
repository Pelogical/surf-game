// Collection, packs, shop, riding styles, outfits and the dormant money layer, against the real data files.
import XCTest
import Foundation
@testable import SurfMeta

final class EconomyTests: XCTestCase {
    var rules: ProgressionRules!
    var packs: PackRules!
    var catalog: CollectionCatalog!
    var store: StoreRules!
    var money: MonetizationConfig!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
        catalog = try CollectionCatalog.load(data.appendingPathComponent("collection.json"))
        store = try StoreRules.load(data.appendingPathComponent("store.json"))
        money = try MonetizationConfig.load(data.appendingPathComponent("monetization.json"))
    }

    private func player(seed: UInt64 = 7, coins: Int = 1_000_000) -> PlayerProfile {
        var n = 0
        var p = PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: seed) { n += 1; return "starter-\(n)" }
        p.coins = coins
        return p
    }

    private let monday = Date(timeIntervalSince1970: 1_796_601_600) // 2026-12-07 00:00 UTC, the store epoch

    // MARK: catalog

    func testTheCatalogHasFiveClassesAndStableUniqueIds() {
        XCTAssertEqual(catalog.classIds, ["shortboard", "fish", "longboard", "midlength", "gun"])
        XCTAssertNotNil(packs.catalog, "packs.json loads collection.json from beside it")
        let ids = catalog.boards.fixed.map(\.id) + catalog.cosmetics.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
        for c in catalog.classIds {
            for r in [Rarity.common, .uncommon, .rare] {
                XCTAssertFalse(catalog.boards.fixed.filter { $0.board.cls == c && $0.rarity == r }.isEmpty, "\(c) \(r)")
            }
            XCTAssertGreaterThan(catalog.generatedCount(cls: c, rarity: .epic), 20, c)
        }
        XCTAssertFalse(catalog.boards.fixed.contains { $0.rarity == .epic || $0.rarity == .legendary }, "Epic and Legendary are generated")
        let shapes = catalog.boards.fixed.map(\.board.shapeKey)
        XCTAssertEqual(shapes.count, Set(shapes).count, "each fixed design once")
    }

    func testEveryWearableHasAKnownSlotAndRarityRules() {
        for c in catalog.cosmetics {
            let slot = catalog.slots[c.slot]
            XCTAssertNotNil(slot, c.id)
            XCTAssertEqual(c.surfaces, slot?.surfaces, c.id)
            XCTAssertEqual(c.recolourable, c.rarity.colourFree, "colour rule: \(c.id)")
            XCTAssertFalse(c.sources.isEmpty, c.id)
        }
        XCTAssertGreaterThanOrEqual(catalog.cosmetics.count, 150)
        XCTAssertTrue(catalog.cosmetics.contains { $0.surfaces == ["menu"] }, "land fits are menu-only")
        XCTAssertFalse(catalog.cosmetics.contains { $0.category == "hair" || $0.slot == "hair" }, "hair is free, never an item")
        for c in catalog.cosmetics where c.sources.contains("contest") { XCTAssertNotNil(c.break, c.id) }
    }

    func testDesignIdsAreStable() {
        let fixed = catalog.boards.fixed[0]
        var recoloured = fixed.board
        recoloured.scheme = (recoloured.scheme + 1) % 6
        XCTAssertEqual(catalog.designId(recoloured, rarity: fixed.rarity), fixed.id, "colour does not change a fixed design")
        let g = BoardDesign(cls: "fish", nose: "semi", tail: "fish", graphic: "checker", scheme: 2)
        XCTAssertEqual(catalog.designId(g, rarity: .epic), "gen-epic-fish-semi-fish-checker-2")
    }

    // MARK: packs

    func testPacksOnlyHoldBoardsOfClassesThePlayerRides() throws {
        var p = player()
        p.inventory.removeAll { $0.board?.cls == "gun" }
        p.quiver["gun"] = nil
        var n = 0
        for _ in 0..<150 { _ = try p.openPack("boards", rules: packs, now: monday) { n += 1; return "b-\(n)" } }
        XCTAssertTrue(p.boards(of: "gun").isEmpty, "the gun is earned at level 13, never from a pack")
    }

    func testEpicAndLegendaryBoardsNeverRepeatAndTheLogCountsDuplicates() throws {
        var p = player()
        var n = 0
        for _ in 0..<300 { _ = try p.openPack("boards", rules: packs, now: monday) { n += 1; return "b-\(n)" } }
        let generated = p.inventory.filter { $0.rarity == .epic || $0.rarity == .legendary }.compactMap(\.board)
        XCTAssertEqual(generated.count, Set(generated).count)
        let logged = p.econ.designs.values.reduce(0) { $0 + $1.count }
        XCTAssertGreaterThan(logged, p.econ.designs.count, "duplicates are counted in the log")
        XCTAssertEqual(p.econ.coinsSpent, 300 * packs.pack("boards")!.priceCoins)
    }

    func testBuyingIsIdempotentAndTheRevealResumes() throws {
        var p = player(coins: 1000)
        let r1 = try p.buyPack("standard", requestId: "tap-1", rules: packs, now: monday)
        let afterFirst = p
        let r2 = try p.buyPack("standard", requestId: "tap-1", rules: packs, now: monday)
        XCTAssertEqual(r1, r2)
        XCTAssertEqual(p, afterFirst, "a repeated request charges and grants nothing")
        XCTAssertEqual(p.coins, 1000 - 300 + r1.drops.reduce(0) { $0 + $1.coins })

        // The app is killed mid-opening: the saved profile still has the items and the reveal.
        let saved = try JSONDecoder().decode(PlayerProfile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(saved.econ.pendingReveal, r1)
        for d in r1.drops where d.kind == "item" { XCTAssertNotNil(saved.item(d.itemId!)) }
        var q = saved
        for _ in r1.drops { q.advanceReveal() }
        XCTAssertNil(q.econ.pendingReveal)
    }

    func testGrantedAndUnsellablePacks() throws {
        var p = player(coins: 0)
        XCTAssertThrowsError(try p.openPack("legend", rules: packs)) { XCTAssertEqual($0 as? PackError, .notForSale) }
        let drops = try p.grantPack("legend", rules: packs, now: monday)
        XCTAssertEqual(drops.count, 3)
        XCTAssertEqual(p.coins >= 0, true)
    }

    func testTheEarnedPackChanceBuildsAndResets() {
        var p = player()
        let c = packs.earnedChance!
        XCTAssertNil(p.rollEarnedPack(scoreMilli: c.minScoreMilli - 1, rules: packs), "low scores do not count")
        XCTAssertEqual(p.econ.earnedPackChancePermille, 0)
        var hits = 0, rides = 0
        while hits < 20 && rides < 5000 {
            rides += 1
            if p.rollEarnedPack(scoreMilli: 5000, rules: packs) != nil {
                hits += 1
                XCTAssertEqual(p.econ.earnedPackChancePermille, c.startPermille)
            }
            XCTAssertLessThanOrEqual(p.econ.earnedPackChancePermille, c.maxPermille)
        }
        XCTAssertEqual(hits, 20)
        let perPack = Double(rides) / 20
        XCTAssertGreaterThan(perPack, 8)
        XCTAssertLessThan(perPack, 40)
    }

    func testTheDisclosureListsOddsAndGuarantees() {
        let p = player()
        let lines = packs.disclosure("standard", for: p)
        XCTAssertTrue(lines.contains("COMMON  60.0%"))
        XCTAssertTrue(lines.contains("BOARD IN PACK  5.0%"))
        XCTAssertTrue(lines.contains { $0.hasPrefix("GUARANTEED: EPIC OR BETTER") })
        XCTAssertTrue(lines.contains("NEXT EPIC+ GUARANTEE IN 10 PACKS"))
        XCTAssertEqual(packs.oddsLines("legend").first, "COMMON  0.0%")
    }

    // MARK: sets

    func testSetRewardsPayOnce() {
        var p = player()
        for f in catalog.boards.fixed where f.board.cls == "longboard" { p.add(board: f.board, rarity: f.rarity, source: "test") }
        let paid = p.claimSets(catalog, now: monday)
        XCTAssertTrue(paid.contains { $0.id == "set-boards-longboard" })
        XCTAssertTrue(p.prog.titles.contains("Longboard Collector"))
        XCTAssertTrue(p.claimSets(catalog, now: monday).isEmpty)
    }

    func testAnEarnedClassArrivesWithItsFirstDesignEquipped() {
        // Owner 2026-12-08: fish is a starter; the midlength is the first earned class.
        var p = player()
        XCTAssertNotNil(p.grantClass("midlength", catalog: catalog, now: monday, id: "midlength-1"))
        XCTAssertEqual(p.quiver["midlength"], "midlength-1")
        XCTAssertNil(p.grantClass("midlength", catalog: catalog, now: monday), "only once")
        XCTAssertTrue(p.ownedClasses(catalog).contains("midlength"))
    }

    // MARK: shop

    func testShelvesTurnOverByDayAndWeekAndNeverGoBack() {
        var p = player()
        let a = p.refreshStore(store, catalog: catalog, now: monday)
        XCTAssertEqual(a.first?.section, .featured)
        XCTAssertEqual(a.filter { $0.section == .daily }.count, store.daily.slots)
        XCTAssertEqual(a.filter { $0.section == .vault }.count, store.vault.slots)
        XCTAssertEqual(p.refreshStore(store, catalog: catalog, now: monday.addingTimeInterval(3600)), a, "same day, same shelves")
        let tue = p.refreshStore(store, catalog: catalog, now: monday.addingTimeInterval(86_400))
        XCTAssertEqual(tue.filter { $0.section != .daily }, a.filter { $0.section != .daily }, "weekly holds all week")
        XCTAssertNotEqual(tue.filter { $0.section == .daily }, a.filter { $0.section == .daily })
        let back = p.refreshStore(store, catalog: catalog, now: monday)
        XCTAssertEqual(back, tue, "a clock moved back does not bring back Monday")
        let next = p.refreshStore(store, catalog: catalog, now: monday.addingTimeInterval(7 * 86_400))
        XCTAssertNotEqual(next.first, a.first)
        for o in a + next { XCTAssertFalse(o.board?.cls == "gun" && !p.ownedClasses(catalog).contains("gun")) }
    }

    func testBuyingFromTheShop() throws {
        var p = player(coins: 100_000)
        let offers = p.refreshStore(store, catalog: catalog, now: monday)
        let offer = offers.first { $0.section == .daily }!
        let before = p.coins
        let item = try p.buy(offer.key, rules: store, catalog: catalog, now: monday, id: "bought-1")
        XCTAssertEqual(p.coins, before - offer.price)
        XCTAssertEqual(item.id, "bought-1")
        XCTAssertTrue(p.owns(offer))
        XCTAssertThrowsError(try p.buy(offer.key, rules: store, catalog: catalog, now: monday)) { XCTAssertEqual($0 as? StoreError, .alreadyBought) }
        let vault = offers.first { $0.section == .vault }!
        XCTAssertThrowsError(try p.buy(vault.key, rules: store, catalog: catalog, now: monday)) { XCTAssertEqual($0 as? StoreError, .levelTooLow) }
        p.level = 25
        XCTAssertNoThrow(try p.buy(vault.key, rules: store, catalog: catalog, now: monday))
        var poor = player(coins: 0)
        let o = poor.refreshStore(store, catalog: catalog, now: monday)[0]
        XCTAssertThrowsError(try poor.buy(o.key, rules: store, catalog: catalog, now: monday)) { XCTAssertEqual($0 as? StoreError, .notEnoughCoins) }
    }

    func testTheShopNeverSellsLegendaryBoards() {
        var p = player()
        for w in 0..<30 {
            for o in p.refreshStore(store, catalog: catalog, now: monday.addingTimeInterval(Double(w) * 7 * 86_400)) {
                XCTAssertFalse(o.kind == .board && o.rarity == .legendary, o.key)
            }
        }
    }

    func testAnOldSaveWithoutEconomyLoads() throws {
        var p = player()
        p.economy = nil
        let back = try JSONDecoder().decode(PlayerProfile.self, from: JSONEncoder().encode(p))
        XCTAssertNil(back.economy)
        XCTAssertEqual(back.econ, EconomyState())
        let partial = try JSONDecoder().decode(EconomyState.self, from: Data(#"{"ownedStyles":["drift"]}"#.utf8))
        XCTAssertEqual(partial.ownedStyles, ["drift"])
    }

    // MARK: riding styles

    func testStylesUnlockByRankAndAreBoughtWithCoins() throws {
        var p = player(coins: 10_000)
        XCTAssertEqual(p.activeStyle(store), "fundamentals")
        XCTAssertEqual(p.styleStatus("drift", rules: store), .locked(needRank: 2))
        XCTAssertThrowsError(try p.buyStyle("drift", rules: store)) { XCTAssertEqual($0 as? StoreError, .locked(needRank: 2)) }
        p.ranks["style"] = 2
        XCTAssertEqual(p.styleStatus("drift", rules: store), .buyable(coins: 2500))
        try p.buyStyle("drift", rules: store)
        XCTAssertEqual(p.coins, 7500)
        XCTAssertEqual(p.styleStatus("drift", rules: store), .equipped)
        p.ranks = [:]
        XCTAssertTrue(p.ownsStyle("drift", store), "owned styles survive a respec")
        try p.equipStyle("fundamentals", rules: store)
        XCTAssertEqual(p.styleStatus("drift", rules: store), .owned)
    }

    func testAStyleTrialLastsItsSessions() {
        var p = player()
        p.startStyleTrial("groundswell", sessions: 1, rules: store)
        XCTAssertEqual(p.activeStyle(store), "groundswell")
        p.endSession()
        XCTAssertEqual(p.activeStyle(store), "fundamentals")
    }

    // MARK: outfits

    func testWearingAWetsuitClearsShortsAndTheMenuShowsTheLandFit() throws {
        var p = player()
        p.add(cosmetic: "suit-full", rarity: .common, source: "test")
        p.add(cosmetic: "land-tank", rarity: .common, source: "test")
        p.add(cosmetic: "acc-shell-necklace", rarity: .common, source: "test")
        try p.wear("shorts-long", catalog: catalog)
        try p.wear("suit-full", catalog: catalog)
        XCTAssertNil(p.econ.outfit.slots["water_bottom"])
        try p.wear("land-tank", catalog: catalog)
        try p.wear("acc-shell-necklace", catalog: catalog)
        XCTAssertEqual(p.wornItems(on: "ride", catalog: catalog), ["acc-shell-necklace", "suit-full"])
        XCTAssertEqual(p.wornItems(on: "menu", catalog: catalog), ["land-tank", "acc-shell-necklace"].sorted { a, b in
            catalog.cosmetic(a)!.slot < catalog.cosmetic(b)!.slot })
        XCTAssertThrowsError(try p.wear("shorts-circuit", catalog: catalog)) { XCTAssertEqual($0 as? OutfitError, .notOwned) }
        XCTAssertNoThrow(try p.setAppearance(hair: "dreads", skin: "skinTan", catalog: catalog))
        XCTAssertThrowsError(try p.setAppearance(hair: "mohawk-gold", catalog: catalog))
    }

    // MARK: money (dormant)

    func testRealMoneyAndAdsAreOff() async throws {
        XCTAssertFalse(Monetization.canSell(money))
        XCTAssertFalse(Monetization.canShowAds(money))
        XCTAssertTrue(money.earnedOnly)
        var p = player(coins: 0)
        let service = MockPurchaseService(config: money, approve: true)
        do {
            _ = try await Monetization.buyCoins(money.coinProducts[0].productId, config: money, service: service, profile: &p)
            XCTFail("purchases must be refused while off")
        } catch { XCTAssertEqual(error as? MonetizationError, .disabled) }
        XCTAssertTrue(service.log.isEmpty, "the store is never even asked")
        XCTAssertEqual(p.coins, 0)
        XCTAssertThrowsError(try p.creditRewardedAd("double_session_coins", config: money, day: 0))
        XCTAssertFalse(Monetization.paidPacksAllowed(money, region: "be"))
    }

    func testTheMockPathWorksWhenSwitchedOnForTests() async throws {
        let on = MonetizationConfig(purchasesEnabled: true, adsEnabled: true, earnedOnly: false, coinProducts: money.coinProducts,
                                    unlocks: money.unlocks, adPlacements: money.adPlacements, paidRandomItemsBlockedRegions: [])
        var p = player(coins: 0)
        let out = try await Monetization.buyCoins(on.coinProducts[1].productId, config: on, service: MockPurchaseService(config: on, approve: true), profile: &p)
        XCTAssertEqual(out, .success(transactionId: "mock-1"))
        XCTAssertEqual(p.coins, 1300)
        XCTAssertEqual(p.econ.coinsPurchased, 1300)
        for _ in 0..<3 { _ = try p.creditRewardedAd("double_session_coins", config: on, day: 4) }
        XCTAssertThrowsError(try p.creditRewardedAd("double_session_coins", config: on, day: 4)) { XCTAssertEqual($0 as? MonetizationError, .dailyCapReached) }
    }
}
