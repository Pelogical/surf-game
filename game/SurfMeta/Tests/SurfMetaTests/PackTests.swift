// Pack opening against the real data/packs.json: price, odds, guarantees, duplicates and no duplicate Epic+ boards.
import XCTest
import Foundation
@testable import SurfMeta

final class PackTests: XCTestCase {
    var rules: ProgressionRules!
    var packs: PackRules!

    override func setUpWithError() throws {
        rules = try ProgressionRules.load(ProfileTests.repo.appendingPathComponent("data/progression.json"))
        packs = try PackRules.load(ProfileTests.repo.appendingPathComponent("data/packs.json"))
    }

    private func player(seed: UInt64 = 7, coins: Int = 1_000_000) -> PlayerProfile {
        var n = 0
        var p = PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: seed) { n += 1; return "starter-\(n)" }
        p.coins = coins
        return p
    }

    private func open(_ p: inout PlayerProfile, _ id: String, _ count: Int) throws -> [[PackDrop]] {
        var n = 0
        return try (0..<count).map { _ in try p.openPack(id, rules: packs, now: Date(timeIntervalSince1970: 1)) { n += 1; return "\(id)-\(n)" } }
    }

    private func rarity(_ d: PackDrop) -> Rarity {
        switch d { case .item(let i): return i.rarity; case .duplicate(let r, _), .coins(let r, _): return r }
    }

    func testAPackCostsItsPriceAndNeedsTheCoins() throws {
        var p = player(coins: 299)
        XCTAssertThrowsError(try p.openPack("standard", rules: packs)) { XCTAssertEqual($0 as? PackError, .notEnoughCoins) }
        XCTAssertThrowsError(try p.openPack("nope", rules: packs)) { XCTAssertEqual($0 as? PackError, .unknownPack) }
        p.coins = 300
        let drops = try p.openPack("standard", rules: packs)
        XCTAssertEqual(drops.count, 3)
        XCTAssertEqual(p.packState.opened, 1)
    }

    func testTheBoardPackAlwaysGivesABoardOrItsRefund() throws {
        var p = player()
        for drops in try open(&p, "boards", 50) {
            XCTAssertEqual(drops.count, 1)
            if case .item(let i) = drops[0] { XCTAssertEqual(i.kind, .board) }
        }
    }

    func testGuaranteesHoldOverManyPacks() throws {
        for seed in UInt64(1)...20 {
            var p = player(seed: seed)
            var sinceEpic = 0, sinceLegendary = 0
            for drops in try open(&p, "standard", 200) {
                let rs = drops.map(rarity)
                sinceEpic = rs.contains { $0 == .epic || $0 == .legendary } ? 0 : sinceEpic + 1
                sinceLegendary = rs.contains(.legendary) ? 0 : sinceLegendary + 1
                XCTAssertLessThan(sinceEpic, packs.pity.epicOrBetterWithin, "seed \(seed)")
                XCTAssertLessThan(sinceLegendary, packs.pity.legendaryWithin, "seed \(seed)")
                XCTAssertLessThan(p.packState.sinceBoard, packs.pity.boardWithin, "seed \(seed)")
            }
        }
    }

    func testRarityFollowsTheOddsRoughly() throws {
        var st = PackState(seed: 42)
        var counts: [Rarity: Int] = [:]
        let n = 100_000
        for _ in 0..<n { counts[PlayerProfile.roll(&st, packs), default: 0] += 1 }
        for r in Rarity.allCases {
            let expected = Double(packs.rarityPermille[r.rawValue]!) / 1000
            XCTAssertEqual(Double(counts[r] ?? 0) / Double(n), expected, accuracy: 0.01, r.rawValue)
        }
    }

    func testDuplicatesPayCoinsAndEpicBoardsNeverRepeat() throws {
        var p = player()
        var refunds = 0
        for drops in try open(&p, "standard", 400) {
            for d in drops { if case .duplicate(_, let c) = d { refunds += c } }
        }
        XCTAssertGreaterThan(refunds, 0, "the four drawn outfits repeat quickly")
        let cosmetics = p.inventory.compactMap(\.cosmeticId)
        XCTAssertEqual(cosmetics.count, Set(cosmetics).count, "no cosmetic twice")
        let generated = p.inventory.filter { $0.rarity == .epic || $0.rarity == .legendary }.compactMap(\.board)
        XCTAssertEqual(generated.count, Set(generated).count, "no Epic or Legendary board twice")
        XCTAssertEqual(Set(p.inventory.map(\.id)).count, p.inventory.count, "instance ids stay unique")
    }

    func testPacksAreTheSameFromTheSameSeedAndDifferAcrossPlayers() throws {
        var a = player(seed: 99), b = player(seed: 99), c = player(seed: 100)
        let da = try open(&a, "standard", 20), db = try open(&b, "standard", 20), dc = try open(&c, "standard", 20)
        XCTAssertEqual(da, db)
        XCTAssertNotEqual(da, dc)
    }

    func testTheOddsAreShownBeforeBuying() {
        let lines = packs.oddsLines("standard")
        XCTAssertEqual(lines.count, Rarity.allCases.count + 1)
        XCTAssertEqual(lines.first, "COMMON  60.0%")
        XCTAssertEqual(lines.last, "BOARD IN PACK  5.0%")
        XCTAssertEqual(packs.oddsLines("boards").count, Rarity.allCases.count)
    }

    func testAProfileSavedBeforePacksStillLoads() throws {
        var p = player()
        p.packs = nil
        let data = try JSONEncoder().encode(p)
        let back = try JSONDecoder().decode(PlayerProfile.self, from: data)
        XCTAssertNil(back.packs)
        XCTAssertEqual(back.packState.opened, 0)
    }
}
