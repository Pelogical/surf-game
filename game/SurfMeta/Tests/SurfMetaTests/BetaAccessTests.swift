// Product scope 2026-12-11 (free surf at Lower Trestles): beta access opens every board, wearable and style without
// touching what the player earned, and comes back out cleanly; paused progression leaves the save untouched.
import XCTest
import Foundation
@testable import SurfMeta

final class BetaAccessTests: XCTestCase {
    var rules: ProgressionRules!
    var catalog: CollectionCatalog!
    var store: StoreRules!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        catalog = try CollectionCatalog.load(data.appendingPathComponent("collection.json"))
        store = try StoreRules.load(data.appendingPathComponent("store.json"))
    }

    private func newPlayer() -> PlayerProfile {
        var n = 0
        return PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: 7) { n += 1; return "i\(n)" }
    }

    private func grant(_ p: inout PlayerProfile) -> Int {
        var n = 0
        return p.grantBetaAccess(catalog: catalog, styles: store, now: Date(timeIntervalSince1970: 100)) { n += 1; return "beta\(n)" }
    }

    func testEveryClassDesignWearableAndStyleIsOpen() throws {
        var p = newPlayer()
        XCTAssertLessThan(p.ownedClasses(catalog).count, 5, "a new player starts with the starter classes only")
        let added = grant(&p)
        XCTAssertGreaterThan(added, 0)
        XCTAssertEqual(Set(p.ownedClasses(catalog)), ["shortboard", "fish", "midlength", "longboard", "gun"])
        for cls in ["shortboard", "fish", "midlength", "longboard", "gun"] {
            XCTAssertNotNil(p.equippedBoard(cls), "\(cls) has a board equipped")
        }
        for f in catalog.boards.fixed {
            XCTAssertTrue(p.inventory.contains { $0.board == f.board }, "\(f.id) is in the quiver")
        }
        for c in catalog.cosmetics { XCTAssertNoThrow(try p.wear(c.id, catalog: catalog), "\(c.id) can be worn") }
        for s in store.ridingStyles.packages { XCTAssertNoThrow(try p.equipStyle(s.id, rules: store), "\(s.id) can be equipped") }
        XCTAssertEqual(p.coins, 0, "nothing is paid")
        XCTAssertTrue(p.econ.designs.isEmpty, "beta items are not logged, so collection set rewards never pay for them")
    }

    func testGrantingTwiceAddsNothing() {
        var p = newPlayer()
        _ = grant(&p)
        let once = p
        XCTAssertEqual(grant(&p), 0)
        XCTAssertEqual(p, once)
    }

    func testEarnedItemsAreKeptAndRevokeRestoresTheSave() throws {
        var p = newPlayer()
        // Something earned before the beta: a midlength board, a worn wearable, a bought style.
        let earned = p.grantClass("midlength", catalog: catalog, now: Date(timeIntervalSince1970: 50), id: "earned-mid")
        XCTAssertNotNil(earned)
        let wearable = try XCTUnwrap(catalog.cosmetics.first { !$0.sources.contains("starter") })
        p.add(cosmetic: wearable.id, rarity: wearable.rarity, source: "pack", id: "earned-cos")
        try p.wear(wearable.id, catalog: catalog)
        let style = try XCTUnwrap(store.ridingStyles.packages.first)
        p.grantStyle(style.id, rules: store)
        try p.equipStyle(style.id, rules: store)
        let before = p

        _ = grant(&p)
        XCTAssertEqual(p.quiver["midlength"], "earned-mid", "the earned board stays equipped")
        XCTAssertEqual(p.inventory.filter { $0.source != PlayerProfile.betaSource }, before.inventory, "nothing earned is changed")
        XCTAssertFalse(p.econ.betaStyles.contains(style.id), "a bought style is not counted as beta")

        // Ride beta gear, then take beta access away.
        let betaGun = try XCTUnwrap(p.betaItems.first { $0.board?.cls == "gun" })
        XCTAssertTrue(p.equip(betaGun.id))
        p.rideClass = "gun"
        let betaWear = try XCTUnwrap(p.betaItems.compactMap(\.cosmeticId).first { catalog.cosmetic($0)?.slot == "head" })
        try p.wear(betaWear, catalog: catalog)
        let betaStyle = try XCTUnwrap(p.econ.betaStyles.first)
        try p.equipStyle(betaStyle, rules: store)

        XCTAssertGreaterThan(p.revokeBetaAccess(), 0)
        XCTAssertTrue(p.betaItems.isEmpty)
        XCTAssertEqual(p.inventory, before.inventory)
        XCTAssertEqual(p.econ.ownedStyles, before.econ.ownedStyles)
        XCTAssertNil(p.econ.equippedStyle, "a revoked beta style falls back to the default")
        XCTAssertNil(p.quiver["gun"], "a class only beta access opened is empty again")
        XCTAssertNotEqual(p.rideClass, "gun", "the class ridden next moves to one still owned")
        XCTAssertNil(p.econ.outfit.slots["head"], "a worn beta wearable comes off")
        XCTAssertEqual(p.econ.outfit.slots[wearable.slot] ?? wearable.id, wearable.id)
    }

    func testOldSavesWithoutBetaStylesStillLoad() throws {
        var p = newPlayer()
        _ = grant(&p)
        let data = try JSONEncoder().encode(p)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        var econ = try XCTUnwrap(json["economy"] as? [String: Any])
        econ.removeValue(forKey: "betaStyles")
        json["economy"] = econ
        let old = try JSONDecoder().decode(PlayerProfile.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(old.econ.betaStyles, [])
        let round = try JSONDecoder().decode(PlayerProfile.self, from: data)
        XCTAssertEqual(round, p, "beta grants survive a save and load")
    }

    func testPausedProgressionLeavesTheSaveUntouched() {
        var p = newPlayer()
        let before = p
        var s = FreeSurfSession(breakId: "lower_trestles", payTier: 1, day: 100)
        let w = s.finish(RideReport(outcome: "completed", scoreMilli: 7_000), profile: &p, rules: rules, pays: false)
        _ = s.finish(RideReport(outcome: "completed", scoreMilli: 9_000, maneuvers: ["turn": 3]), profile: &p, rules: rules, pays: false)
        XCTAssertEqual(w.payout.xp, 0)
        XCTAssertEqual(w.payout.coins, 0)
        XCTAssertTrue(w.payout.grants.isEmpty)
        XCTAssertEqual(w.change, .grew, "the streak still works: it is part of the session score")
        let sum = s.end(profile: &p, keepRecords: false)
        XCTAssertEqual(sum.waves, 2)
        XCTAssertEqual(sum.bestWaveMilli, 9_000)
        XCTAssertEqual(sum.xp, 0)
        XCTAssertEqual(p, before, "XP, coins, rides, records, goals, challenges and packs are all untouched")
    }
}
