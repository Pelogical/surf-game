// Surf Style collection: starting loadout, earned unlocks, pacing, saves.
import XCTest
@testable import SurfMeta

final class SurfStyleCollectionTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()
    func catalog() throws -> StyleCatalog { try StyleCatalog.load(Self.repo.appendingPathComponent("data/surf_style.json")) }

    func testStartingSurferHasAFullLoadout() throws {
        let cat = try catalog()
        let s = SurfStyleState.starting(cat)
        XCTAssertEqual(Set(s.equipped.keys), Set(cat.slots.map(\.id)), "every slot equipped from the first launch")
        for (slot, id) in s.equipped { XCTAssertEqual(cat.move(id)?.slot, slot); XCTAssertTrue(s.owns(id)) }
        XCTAssertTrue(s.toReveal.isEmpty)
    }

    /// A believable first session (beginner: a few turns, falls, no airs or barrels) already unlocks something, and a
    /// believable first week unlocks a good share of the commons and uncommons but no legendary.
    func testUnlockPacing() throws {
        let cat = try catalog()
        var s = SurfStyleState.starting(cat)
        var firstSession: [String] = []
        for i in 0..<8 {
            let fell = i % 3 == 0
            let r = StyleRideFacts(outcome: fell ? "wipeout" : "completed", scoreMilli: 2500 + i * 300,
                                   maneuvers: fell ? [:] : ["bottom_turn": 1, "top_turn": 1], boardClass: "shortboard",
                                   streakStep: fell ? 0 : 1 + i / 3, wipeoutsThisSession: (i + 2) / 3)
            firstSession += s.record(r, catalog: cat).map(\.id)
        }
        XCTAssertGreaterThanOrEqual(firstSession.count, 2, "first session unlocks: \(firstSession)")
        for i in 0..<70 {
            let r = StyleRideFacts(outcome: i % 5 == 0 ? "wipeout" : (i % 7 == 0 ? "kick_out" : "completed"),
                                   scoreMilli: 3000 + (i * 97) % 5000,
                                   maneuvers: ["bottom_turn": 1 + i % 2, "top_turn": 1 + i % 3, "cutback": i % 4 == 0 ? 1 : 0,
                                               "carve": i % 3 == 0 ? 1 : 0, "air": i % 9 == 0 ? 1 : 0],
                                   barrels: i % 11 == 0 ? 1 : 0, boardClass: i % 6 == 0 ? "longboard" : "shortboard",
                                   streakStep: i % 8, wipeoutsThisSession: i % 4)
            s.record(r, catalog: cat)
        }
        let owned = s.owned.compactMap { cat.move($0) }
        print("after ~80 rides owned by rarity:", Dictionary(grouping: owned, by: \.rarity).mapValues(\.count))
        XCTAssertFalse(owned.contains { $0.rarity == "legendary" }, "legendaries are feats, not grinds")
        XCTAssertGreaterThanOrEqual(owned.filter { $0.rarity == "uncommon" }.count, 6)
        XCTAssertLessThan(owned.count, cat.moves.count, "something left to chase")
        // a perfect 10 opens a legendary at once
        let fresh = s.record(StyleRideFacts(outcome: "completed", scoreMilli: 10000, maneuvers: ["air": 1]), catalog: cat)
        XCTAssertTrue(fresh.contains { $0.rarity == "legendary" })
        XCTAssertEqual(s.nextReveal(), s.owned.first { !SurfStyleState.starting(cat).owned.contains($0) })
    }

    func testEquipRules() throws {
        let cat = try catalog()
        var s = SurfStyleState.starting(cat)
        XCTAssertThrowsError(try s.equip("air_method", catalog: cat)) { XCTAssertEqual($0 as? SurfStyleState.EquipError, .notOwned) }
        for _ in 0..<5 { s.record(StyleRideFacts(outcome: "completed", scoreMilli: 3000, boardClass: "longboard"), catalog: cat) }
        try s.equip("lb_cross_step", catalog: cat)
        XCTAssertEqual(s.ridingLoadout(boardClass: "longboard", catalog: cat)["longboard"], "lb_cross_step")
        XCTAssertEqual(s.ridingLoadout(boardClass: "shortboard", catalog: cat)["longboard"], "longboard_standard",
                       "longboard moves ride as the standard on other boards")
    }

    /// Nothing in the catalogue can be bought: no unlock rule mentions coins or a product, and no move is in a pack or
    /// the store.
    func testMovesAreEarnedNeverSold() throws {
        let cat = try catalog()
        for m in cat.moves { XCTAssertTrue(["start", "count", "feat"].contains(m.unlock.type), m.id) }
        for f in ["data/packs.json", "data/store.json", "data/collection.json", "data/monetization.json"] {
            let text = try String(contentsOf: Self.repo.appendingPathComponent(f), encoding: .utf8)
            for m in cat.moves where !m.id.hasSuffix("_standard") { XCTAssertFalse(text.contains("\"\(m.id)\""), "\(m.id) in \(f)") }
        }
    }

    func testSavesRoundTripAndOldSavesLoad() throws {
        let cat = try catalog()
        let rules = try ProgressionRules.load(Self.repo.appendingPathComponent("data/progression.json"))
        var p = PlayerProfile.new(rules: rules, seed: 1, makeID: { "id" })
        let old = try JSONEncoder().encode(p)
        XCTAssertFalse(String(data: old, encoding: .utf8)!.contains("surfStyle"))
        let back = try JSONDecoder().decode(PlayerProfile.self, from: old)
        XCTAssertNil(back.surfStyle)
        XCTAssertEqual(back.surfStyleState(cat), .starting(cat))
        var s = p.surfStyleState(cat)
        s.record(StyleRideFacts(outcome: "completed", scoreMilli: 7600, maneuvers: ["top_turn": 3]), catalog: cat)
        p.surfStyle = s
        let again = try JSONDecoder().decode(PlayerProfile.self, from: JSONEncoder().encode(p))
        XCTAssertEqual(again.surfStyle, s)
    }
}
