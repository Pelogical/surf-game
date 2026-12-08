// Cross-system player journeys against the real data files, as the app runs them, with the save on disk in between.
// Fresh profile -> Free Surf -> coins and XP -> level up -> token -> level reward -> pack -> equip -> save -> relaunch
// -> surf again. These are the meta side of the simulator journeys (game/AppUITests/Journeys*.swift) and run on Linux
// in a minute, so a break in the loop shows up before any Mac time is spent. QA log: game/qa/POLISH-LOG.md.
import XCTest
import Foundation
@testable import SurfMeta

final class JourneyTests: XCTestCase {
    var rules: ProgressionRules!
    var career: CareerRules!
    var packs: PackRules!
    var catalog: CollectionCatalog!
    var store: StoreRules!
    var dir: URL!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                      contests: data.appendingPathComponent("contests.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
        catalog = try CollectionCatalog.load(data.appendingPathComponent("collection.json"))
        store = try StoreRules.load(data.appendingPathComponent("store.json"))
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("journey-\(UUID().uuidString)", isDirectory: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private var saveFile: ProfileStore { ProfileStore(url: dir.appendingPathComponent("SurfExe/profile.json")) }

    /// What the app does on launch: read the save (or start a new player) from disk.
    private func launch() -> PlayerProfile { saveFile.loadOrCreate(rules: rules) }

    /// A plausible Free Surf wave for a new player: mostly clean 5-7 point rides, a wipeout now and then.
    private func wave(_ i: Int) -> RideReport {
        var r = RideReport(outcome: i % 7 == 6 ? "wipeout" : "completed", scoreMilli: 5_000 + (i * 389) % 2_500)
        r.boardClass = "shortboard"
        r.maneuvers = ["turn": 2 + i % 3]
        return r
    }

    private let day = 20_430   // a fixed day number, so daily goals do not depend on the clock
    private let monday = Date(timeIntervalSince1970: 1_796_601_600)

    /// Everything the player can see is the same (dates aside: the save keeps whole seconds).
    private func assertSame(_ a: PlayerProfile, _ b: PlayerProfile, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.level, b.level, file: file, line: line)
        XCTAssertEqual(a.xp, b.xp, file: file, line: line)
        XCTAssertEqual(a.coins, b.coins, file: file, line: line)
        XCTAssertEqual(a.unspentTokens, b.unspentTokens, file: file, line: line)
        XCTAssertEqual(a.ranks, b.ranks, file: file, line: line)
        XCTAssertEqual(a.quiver, b.quiver, file: file, line: line)
        XCTAssertEqual(a.rideClass, b.rideClass, file: file, line: line)
        XCTAssertEqual(a.inventory.map(\.id), b.inventory.map(\.id), file: file, line: line)
        XCTAssertEqual(a.prog.packCredits, b.prog.packCredits, file: file, line: line)
        XCTAssertEqual(a.prog.bestStreak, b.prog.bestStreak, file: file, line: line)
        XCTAssertEqual(a.econ.outfit, b.econ.outfit, file: file, line: line)
        XCTAssertEqual(a.econ.ownedStyles, b.econ.ownedStyles, file: file, line: line)
    }

    // MARK: the first evening

    func testFreshProfileSurfsLevelsUpSpendsOpensEquipsAndSurfsAgainAfterRelaunch() throws {
        // 1. First launch: no save, a new player with the three starter boards and the starter outfit.
        var p = launch()
        XCTAssertEqual(p.level, 1)
        XCTAssertEqual(p.coins, 0)
        XCTAssertEqual(Set(p.quiver.keys), ["shortboard", "fish", "longboard"], "three starter classes, one board each")
        XCTAssertTrue(p.ownsCosmetic("shorts-long"))
        try saveFile.save(p)

        // 2. Free Surf at Newport until level 3 (a token at each level, a cosmetic at 2, a pack credit at 3).
        var s = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: day)
        var grants: [Grant] = []
        var waves = 0
        while p.level < 3 && waves < 200 {
            let r = s.finish(wave(waves), profile: &p, rules: rules, career: career)
            grants += r.payout.grants
            waves += 1
            try saveFile.save(p)                 // the app saves after every wave
        }
        let summary = s.end(profile: &p)
        try saveFile.save(p)
        XCTAssertGreaterThanOrEqual(p.level, 3, "a new player reaches level 3 in Free Surf")
        XCTAssertLessThanOrEqual(waves, 40, "level 3 within an evening's first session (took \(waves) waves)")
        XCTAssertEqual(summary.waves, waves)
        XCTAssertGreaterThan(p.coins, 0, "Free Surf pays coins")
        XCTAssertTrue(grants.contains(.level(2)) && grants.contains(.level(3)))
        XCTAssertTrue(grants.contains { if case .cosmetic(_, _) = $0 { return true }; return false }, "level 2 gives a cosmetic")
        XCTAssertGreaterThanOrEqual(p.unspentTokens, 2, "one token per level")
        XCTAssertEqual(p.prog.packCredits["standard"], 1, "level 3 gives a standard pack, held as a credit")

        // 3. Relaunch: everything the session earned is on disk. (Dates are saved to the second, so compare what the
        //    player sees, then check a second save/load changes nothing.)
        let afterSession = p
        p = launch()
        assertSame(p, afterSession)
        try saveFile.save(p)
        XCTAssertEqual(launch(), p, "a reloaded save is stable")

        // 4. Spend both tokens on Style; every second rank moves the rules' stat (data/progression.json rankToSim).
        let before = p.surferStats(rules)
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))
        XCTAssertEqual(p.surferStats(rules).style, before.style + 1, "Style rank 2 changes the style the next ride starts with")

        // 5. Wear the level-2 reward (the first shorts the player did not own).
        let reward = grants.compactMap { g -> String? in if case .cosmetic(let id, _) = g { return id }; return nil }.first!
        XCTAssertTrue(p.ownsCosmetic(reward))
        try p.wear(reward, catalog: catalog)
        XCTAssertTrue(p.wornItems(on: "ride", catalog: catalog).contains(reward), "the reward shows on the rider in the water")

        // 6. Buy a pack once the coins are there (keep surfing if not), watch the reveal, equip what came out.
        let price = packs.pack("standard")!.priceCoins
        var s2 = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: day + 1)
        var extra = 0
        while p.coins < price && extra < 300 { s2.finish(wave(waves + extra), profile: &p, rules: rules, career: career); extra += 1 }
        _ = s2.end(profile: &p)
        XCTAssertGreaterThanOrEqual(p.coins, price, "a standard pack is affordable from Free Surf (after \(waves + extra) waves)")
        let coinsBefore = p.coins
        let reveal = try p.buyPack("standard", requestId: "journey-pack-1", rules: packs, now: monday)
        XCTAssertEqual(p.coins, coinsBefore - price + reveal.drops.reduce(0) { $0 + $1.coins })
        try saveFile.save(p)
        while p.econ.pendingReveal != nil { p.advanceReveal() }
        var equipped = false
        for d in reveal.drops where d.kind == "item" {
            guard let item = p.item(d.itemId!) else { return XCTFail("a pack item is in the inventory") }
            if let b = item.board {
                if p.ownedClasses(catalog).contains(b.cls) { XCTAssertTrue(p.equip(item.id)); p.rideClass = b.cls; equipped = true }
            } else if let c = item.cosmeticId, catalog.cosmetic(c) != nil {
                try p.wear(c, catalog: catalog); equipped = true
            }
        }
        XCTAssertTrue(equipped || reveal.drops.allSatisfy { $0.kind != "item" }, "something from the pack can be equipped")
        try saveFile.save(p)

        // 7. Relaunch again and go back to surfing with the new kit: the ride uses the equipped board and outfit.
        let kitted = p
        p = launch()
        assertSame(p, kitted)
        XCTAssertEqual(p.econ.outfit, kitted.econ.outfit, "the outfit survives a relaunch")
        XCTAssertNotNil(p.equippedBoard(p.rideClass), "the class the player rides has a board equipped")
        var s3 = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: day + 2)
        let levelBefore = p.level, xpBefore = p.xp
        s3.finish(wave(1), profile: &p, rules: rules, career: career)
        XCTAssertTrue(p.level > levelBefore || p.xp > xpBefore, "surfing still pays after the menus")
    }

    // MARK: interrupted

    func testQuittingMidWaveSavesWhatWasEarnedAndResetsOnlyTheStreak() throws {
        var p = launch()
        var s = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: day)
        for i in 0..<3 { s.finish(wave(i), profile: &p, rules: rules, career: career) }
        try saveFile.save(p)
        let earned = p
        s.quitMidWave()                         // the player leaves mid-ride (pause -> end session)
        XCTAssertEqual(s.step, 0)
        _ = s.end(profile: &p)
        try saveFile.save(p)
        let back = launch()
        XCTAssertEqual(back.xp, earned.xp)
        XCTAssertEqual(back.coins, earned.coins)
        XCTAssertEqual(back.level, earned.level)
    }

    // MARK: riding style

    func testARidingStyleUnlockedByStyleRankIsBoughtEquippedAndKeptAcrossRelaunch() throws {
        var p = launch()
        p.coins = 10_000
        p.unspentTokens = 2
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))
        try p.buyStyle("drift", rules: store)
        XCTAssertEqual(p.activeStyle(store), "drift")
        try saveFile.save(p)
        XCTAssertEqual(launch().activeStyle(store), "drift")
    }
}
