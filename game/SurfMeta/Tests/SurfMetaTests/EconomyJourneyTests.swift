// Whole-player journeys across Free Surf, levels, the level track, packs, the shop, riding styles and outfits, with
// the save written and read back between steps as a relaunch would. Against the real data files.
import XCTest
import Foundation
@testable import SurfMeta

final class EconomyJourneyTests: XCTestCase {
    var rules: ProgressionRules!
    var packs: PackRules!
    var catalog: CollectionCatalog!
    var store: StoreRules!
    var dir: URL!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
        catalog = try CollectionCatalog.load(data.appendingPathComponent("collection.json"))
        store = try StoreRules.load(data.appendingPathComponent("store.json"))
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("surf-journey-\(UUID().uuidString)")
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private let monday = Date(timeIntervalSince1970: 1_796_601_600)

    /// Saves and loads through the real store, as the app does on every change and at launch.
    private func relaunch(_ p: PlayerProfile) throws -> PlayerProfile {
        let s = ProfileStore(url: dir.appendingPathComponent("profile.json"))
        try s.save(p)
        return try XCTUnwrap(s.load())
    }

    func testFreshProfileToPacksEquipAndBackToTheWater() throws {
        var n = 0
        var p = PlayerProfile.new(rules: rules, now: monday, seed: 11) { n += 1; return "s\(n)" }
        XCTAssertEqual(Set(p.ownedClasses(catalog)), ["shortboard", "fish", "longboard"], "the three free starters")
        p = try relaunch(p)

        // Surf until level 4: the level track gives a pack credit (level 3) and a riding-style trial (level 4).
        var session = FreeSurfSession(breakId: "newport", payTier: 1, day: 1)
        var waves = 0
        while p.level < 4 && waves < 500 {
            session.finish(RideReport(outcome: "completed", scoreMilli: 6_500), profile: &p, rules: rules)
            waves += 1
        }
        XCTAssertGreaterThanOrEqual(p.level, 4, "level 4 within \(waves) waves")
        XCTAssertGreaterThan(p.coins, 0)
        _ = session.end(profile: &p)
        p = try relaunch(p)

        // Spend a token.
        XCTAssertGreaterThan(p.unspentTokens, 0)
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))

        // Open the earned pack; the app closes mid-reveal; the reveal resumes and nothing is granted twice.
        XCTAssertEqual(p.packCredits["standard"], 1)
        let reveal = try p.openCredit("standard", requestId: "credit-1", rules: packs, now: monday)
        let owned = p.inventory.count
        p = try relaunch(p)
        XCTAssertEqual(p.econ.pendingReveal?.requestId, "credit-1")
        let again = try p.openCredit("standard", requestId: "credit-1", rules: packs, now: monday)
        XCTAssertEqual(again.drops, reveal.drops)
        XCTAssertEqual(p.inventory.count, owned)
        XCTAssertNil(p.packCredits["standard"], "the credit was used once")
        XCTAssertThrowsError(try p.openCredit("standard", requestId: "credit-2", rules: packs)) { XCTAssertEqual($0 as? PackError, .noCredit) }
        while p.econ.pendingReveal != nil { p.advanceReveal() }

        // Wear something from the pack (or the starter shorts), and it shows on the rider.
        let wearable = p.inventory.first { $0.kind == .cosmetic && catalog.cosmetic($0.cosmeticId ?? "")?.surfaces.contains("ride") == true }
        let id = wearable?.cosmeticId ?? "shorts-long"
        try p.wear(id, catalog: catalog)
        XCTAssertTrue(p.wornItems(on: "ride", catalog: catalog).contains(id))

        // The level-4 trial: try it for one session, then it goes back to the default.
        XCTAssertEqual(p.trialSessions("groundswell"), 1)
        XCTAssertEqual(p.styleStatus("groundswell", rules: store), .trialAvailable(sessions: 1))
        try p.equipStyle("groundswell", rules: store)
        XCTAssertEqual(p.activeStyle(store), "groundswell")
        p = try relaunch(p)
        XCTAssertEqual(p.activeStyle(store), "groundswell", "a trial survives a relaunch")
        var s2 = FreeSurfSession(breakId: "newport", payTier: 1, day: 2)
        s2.finish(RideReport(outcome: "completed", scoreMilli: 6_000, ridingStyle: p.activeStyle(store)), profile: &p, rules: rules)
        _ = s2.end(profile: &p)
        p.endSession()
        XCTAssertEqual(p.activeStyle(store), store.ridingStyles.default)
        XCTAssertEqual(p.styleStatus("groundswell", rules: store), .buyable(coins: 1500), "Style rank 1 makes it buyable")

        // The shop is the same after a relaunch, and buying from it sticks.
        p.coins += 5_000
        let shelves = p.refreshStore(store, catalog: catalog, now: monday)
        p = try relaunch(p)
        XCTAssertEqual(p.refreshStore(store, catalog: catalog, now: monday.addingTimeInterval(60)), shelves)
        let daily = try XCTUnwrap(shelves.first { $0.section == .daily && $0.price <= p.coins })
        try p.buy(daily.key, rules: store, catalog: catalog, now: monday)
        p = try relaunch(p)
        XCTAssertTrue(p.owns(daily))
        XCTAssertTrue(p.bought(daily))

        // Back in the water with the equipped board of a class the player owns.
        let cls = p.rideClass
        XCTAssertNotNil(p.equippedBoard(cls), "a board is equipped for \(cls)")
        XCTAssertEqual(Set(p.inventory.map(\.id)).count, p.inventory.count, "instance ids stay unique")
        XCTAssertEqual(p.collectionLog(catalog).count >= Set(p.inventory.compactMap { $0.cosmeticId }).count, true)
    }

    func testWeeklyShelvesSurviveRelaunchAndClockChanges() throws {
        var p = PlayerProfile.new(rules: rules, now: monday, seed: 3) { UUID().uuidString }
        let wed = monday.addingTimeInterval(2 * 86_400)
        let a = p.refreshStore(store, catalog: catalog, now: wed)
        p = try relaunch(p)
        XCTAssertEqual(p.refreshStore(store, catalog: catalog, now: wed), a)
        // Clock wound back a week, then forward again: the shelf never goes back and the week does not reroll.
        XCTAssertEqual(p.refreshStore(store, catalog: catalog, now: wed.addingTimeInterval(-7 * 86_400)), a)
        XCTAssertEqual(p.refreshStore(store, catalog: catalog, now: wed), a)
        // A pack hands out an item on the shelf mid-week: the shelf stays, marked owned.
        if let c = a.first(where: { $0.kind == .cosmetic }) {
            p.add(cosmetic: c.itemId, rarity: c.rarity, source: "pack")
            let b = p.refreshStore(store, catalog: catalog, now: wed)
            XCTAssertEqual(b, a)
            XCTAssertTrue(p.owns(c))
            XCTAssertThrowsError(try p.buy(c.key, rules: store, catalog: catalog, now: wed)) { XCTAssertEqual($0 as? StoreError, .alreadyOwned) }
        }
        // Next week: a new rotation without what is owned.
        let next = p.refreshStore(store, catalog: catalog, now: wed.addingTimeInterval(7 * 86_400))
        for o in next where o.kind == .cosmetic { XCTAssertFalse(p.ownsCosmetic(o.itemId), o.itemId) }
    }

    func testAnUnreadableSaveStartsOverAndKeepsTheBrokenFile() throws {
        let s = ProfileStore(url: dir.appendingPathComponent("profile.json"))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data("{ not json".utf8).write(to: s.url)
        let p = s.loadOrCreate(rules: rules)
        XCTAssertEqual(p.level, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("profile-unreadable.json").path))
    }

    // MARK: data agreement between Career/progression and the collection

    func testEveryRewardTheProgressionDataGivesExistsInTheCollection() {
        for (level, rewards) in rules.levelTrack.levels {
            for r in rewards {
                switch r.kind {
                case "cosmetic":
                    for id in r.choose ?? [] { XCTAssertNotNil(catalog.cosmetic(id), "level \(level): \(id)") }
                case "pack":
                    XCTAssertNotNil(packs.pack(r.pack ?? "standard"), "level \(level): pack \(r.pack ?? "")")
                case "styleTrial":
                    XCTAssertNotNil(store.stylePackage(r.style ?? ""), "level \(level): style \(r.style ?? "")")
                case "board":
                    if let d = r.design { XCTAssertNotNil(catalog.boardClass(d.cls), "level \(level): class \(d.cls)") }
                default: break
                }
            }
        }
        for e in rules.earnedBoards { XCTAssertNotNil(catalog.boardClass(e.design.cls), e.label) }
        XCTAssertEqual(Set(rules.boardClasses), Set(catalog.classIds), "progression and collection agree on the classes")
    }
}

extension EconomyJourneyTests {
    func testRidingStylePricesComeFromTheSharedStylesFile() {
        XCTAssertEqual(store.ridingStyles.default, "fundamentals")
        XCTAssertEqual(store.ridingStyles.packages.count, 8)
        XCTAssertEqual(store.stylePackage("drift"), StoreRules.StylePackage(id: "drift", styleRank: 2, coins: 2500))
    }

    func testTheLegacyCosmeticListIsFilledFromTheCollection() {
        XCTAssertEqual(packs.cosmetics?.count, catalog.cosmetics.count, "older screens that read packRules.cosmetics still see every wearable")
    }
}
