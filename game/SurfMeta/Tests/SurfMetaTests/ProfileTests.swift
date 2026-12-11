// Levels, tokens, rewards, the quiver and the save, against the real data/progression.json.
import XCTest
import Foundation
@testable import SurfMeta

final class ProfileTests: XCTestCase {
    // .../game/SurfMeta/Tests/SurfMetaTests/ProfileTests.swift -> repo root
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    var rules: ProgressionRules!

    override func setUpWithError() throws {
        rules = try ProgressionRules.load(Self.repo.appendingPathComponent("data/progression.json"))
    }

    private func newPlayer() -> PlayerProfile {
        var n = 0
        return PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0)) { n += 1; return "item-\(n)" }
    }

    func testANewPlayerHasEveryClassEquippedAndRidesAtTheCurrentTuning() {
        let p = newPlayer()
        XCTAssertEqual(p.level, 1)
        XCTAssertEqual(Set(p.quiver.keys), ["shortboard", "fish", "longboard"], "owner 2026-12-08: midlength and gun are earned")
        for cls in p.quiver.keys { XCTAssertEqual(p.equippedBoard(cls)?.board?.cls, cls) }
        XCTAssertEqual(Set(p.inventory.map(\.id)).count, p.inventory.count, "instance ids are unique")
        XCTAssertTrue(p.ownsCosmetic("shorts-long"), "the outfit the rider wears today")
        let s = p.surferStats(rules)
        XCTAssertEqual([s.skill, s.speed, s.style], [5, 5, 5], "a new surfer rides like everyone has so far")
        XCTAssertNil(p.inventory[0].serial, "no serials before a backend exists")
        XCTAssertEqual(p.inventory[0].history.first?.what, "acquired:starter")
    }

    func testRidesPayXPAndCoinsAndLevelUpsGiveTokens() {
        var p = newPlayer()
        let a = p.award(outcome: "completed", scoreMilli: 8_400, rules: rules)
        XCTAssertEqual(a.xp, rules.ride.xpBase["completed"]! + 8_400 * rules.ride.xpPerScorePoint / 1000)
        XCTAssertEqual(a.coins, rules.ride.coinsBase["completed"]! + 8_400 * rules.ride.coinsPerScorePoint / 1000)
        XCTAssertEqual(p.rides, 1)
        XCTAssertEqual(p.bestScoreMilli, 8_400)
        var gained = a.levelsGained
        for _ in 0..<400 { gained += p.award(outcome: "completed", scoreMilli: 10_000, rules: rules).levelsGained }
        XCTAssertGreaterThan(p.level, 1)
        XCTAssertEqual(p.unspentTokens, gained)
        XCTAssertEqual(p.level, 1 + gained)
    }

    /// Operation One More Wave 1.15: the assistance can carry an idle player to the end of a wave; that pays like a
    /// wipeout, not like a surfed wave.
    func testACleanFinishNobodySurfedPaysNothing() {
        var p = newPlayer()
        let idle = p.award(outcome: "completed", scoreMilli: 300, rules: rules)
        XCTAssertEqual(idle.xp, 0, "not even its own points")
        XCTAssertEqual(idle.coins, 0)
        var f = newPlayer()
        let drift = f.award(outcome: "foam", scoreMilli: 999, rules: rules)
        XCTAssertEqual(drift.xp, 0, "a hands-off board that drifts into the foam earns nothing")
        XCTAssertEqual(drift.coins, 0)
        var w = newPlayer()
        XCTAssertEqual(w.award(outcome: "wipeout", scoreMilli: 0, rules: rules).coins, rules.ride.coinsBase["default"]!,
                       "a wipeout is something the player did and keeps its base")
        var z = newPlayer()
        let none = z.award(outcome: "kick_out", scoreMilli: 0, rules: rules)
        XCTAssertEqual(none.xp, 0, "a hands-off ride earns nothing")
        XCTAssertEqual(none.coins, 0)
        var q = newPlayer()
        let surfed = q.award(outcome: "completed", scoreMilli: 1_000, rules: rules)
        XCTAssertEqual(surfed.xp, rules.ride.xpBase["completed"]! + 1_000 * rules.ride.xpPerScorePoint / 1000)
    }

    func testAnUnknownOutcomeUsesTheDefaultAndScoresAreCapped() {
        var p = newPlayer()
        let a = p.award(outcome: "something_new", scoreMilli: 10_000_000, rules: rules)
        XCTAssertEqual(a.xp, rules.ride.xpBase["default"]! + rules.ride.scoreCapPoints * rules.ride.xpPerScorePoint)
        var q = newPlayer()
        XCTAssertEqual(q.award(outcome: "wipeout", scoreMilli: -5, rules: rules).coins, rules.ride.coinsBase["default"]!)
    }

    func testTheCapStopsLevellingAndXP() {
        var p = newPlayer()
        for _ in 0..<5_000 { p.award(outcome: "completed", scoreMilli: 400_000, rules: rules) }
        XCTAssertEqual(p.level, rules.levelCap)
        XCTAssertEqual(p.xp, 0)
        XCTAssertEqual(p.unspentTokens, rules.levelCap - 1)
        XCTAssertEqual(p.levelProgress(rules), 1)
        XCTAssertNil(p.xpToNextLevel(rules))
    }

    func testStyleRaisesXPAndCoins() {
        var plain = newPlayer(), stylish = newPlayer()
        stylish.unspentTokens = 10
        for _ in 0..<10 { stylish.spendToken(on: "style", rules: rules) }
        let a = plain.award(outcome: "completed", scoreMilli: 20_000, rules: rules)
        let b = stylish.award(outcome: "completed", scoreMilli: 20_000, rules: rules)
        XCTAssertEqual(b.xp, a.xp * (1000 + 10 * rules.styleBonusPermillePerRank) / 1000)
        XCTAssertGreaterThan(b.coins, a.coins)
    }

    func testTokensRaiseRanksAndRanksReachTheRules() {
        var p = newPlayer()
        XCTAssertFalse(p.spendToken(on: "technique", rules: rules), "no token yet")
        p.unspentTokens = 12
        for _ in 0..<12 { p.spendToken(on: "technique", rules: rules) }
        XCTAssertEqual(p.rank("technique"), rules.maxRank, "ranks stop at the max")
        XCTAssertEqual(p.unspentTokens, 2)
        XCTAssertFalse(p.spendToken(on: "nerve", rules: rules), "unknown stats take nothing")
        XCTAssertEqual(p.surferStats(rules).skill, rules.rankToSim[rules.maxRank])
        XCTAssertEqual(p.surferStats(rules).speed, rules.rankToSim[0])
    }

    func testResetIsFreeEarlyThenCostsCoins() {
        var p = newPlayer()
        p.unspentTokens = 3
        p.spendToken(on: "stoke", rules: rules)
        p.spendToken(on: "style", rules: rules)
        XCTAssertEqual(p.resetCost(rules), 0)
        XCTAssertTrue(p.resetTokens(rules: rules))
        XCTAssertEqual(p.unspentTokens, 3)
        XCTAssertEqual(p.ranks.values.reduce(0, +), 0)
        XCTAssertFalse(p.resetTokens(rules: rules), "nothing spent, nothing to reset")

        p.level = rules.resetFreeBelowLevel
        p.spendToken(on: "stoke", rules: rules)
        XCTAssertFalse(p.resetTokens(rules: rules), "cannot pay")
        p.coins = rules.resetCostCoins
        XCTAssertTrue(p.resetTokens(rules: rules))
        XCTAssertEqual(p.coins, 0)
    }

    func testTheQuiverEquipsOwnedBoardsInTheirOwnClass() {
        var p = newPlayer()
        let d = BoardDesign(cls: "gun", nose: "rounded", tail: "swallow", graphic: "checker", scheme: 0)
        let epic = p.add(board: d, rarity: .epic, source: "pack", now: Date(timeIntervalSince1970: 100), id: "epic-1")
        XCTAssertTrue(p.equip(epic.id))
        XCTAssertEqual(p.equippedBoard("gun")?.id, "epic-1")
        XCTAssertEqual(p.boards(of: "gun").count, 1, "the gun is earned, so this is the only one")
        XCTAssertFalse(p.equip("nope"))
        XCTAssertFalse(p.recolour("epic-1", scheme: 2, schemes: 6), "Epic keeps its colours")
        let starter = p.equippedBoard("shortboard")!.id
        XCTAssertTrue(p.recolour(starter, scheme: 4, schemes: 6))
        XCTAssertFalse(p.recolour(starter, scheme: 6, schemes: 6), "scheme out of range")
        XCTAssertEqual(p.item(starter)?.board?.scheme, 4)
    }

    func testTheRideClassCyclesThroughTheClassesThePlayerOwns() {
        var p = newPlayer()
        var seen: [String] = [p.rideClass]
        for _ in 0..<3 { p.nextRideClass(rules); seen.append(p.rideClass) }
        XCTAssertEqual(seen, ["shortboard", "fish", "longboard", "shortboard"])
        p.addXP(rules.xpToNext.prefix(12).reduce(0, +), rules: rules)
        XCTAssertEqual(p.level, 13)
        XCTAssertEqual(p.ridableClasses(rules), ["shortboard", "fish", "longboard", "gun"], "the gun arrives at level 13")
    }

    func testTheSaveRoundTripsAndABrokenSaveStartsOver() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("surfmeta-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProfileStore(url: dir.appendingPathComponent("profile.json"))
        XCTAssertNil(try store.load())
        var p = newPlayer()
        p.award(outcome: "completed", scoreMilli: 12_000, rules: rules)
        try store.save(p)
        XCTAssertEqual(try store.load(), p)

        try Data("not json".utf8).write(to: store.url)
        let fresh = store.loadOrCreate(rules: rules)
        XCTAssertEqual(fresh.level, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("profile-unreadable.json").path))
    }
}

final class AnimationUnlockTests: XCTestCase {
    let defaults = ["check", "snap", "hack"]

    func testStyleUnlocksBetterTurnsForTheTopTier() throws {
        let rules = try ProgressionRules.load(ProfileTests.repo.appendingPathComponent("data/progression.json"))
        var p = PlayerProfile.new(rules: rules, seed: 1)
        XCTAssertEqual(p.choices(tier: 2, defaults: defaults, rules: rules), ["hack"])
        p.nextTurn(tier: 2, defaults: defaults, rules: rules)
        XCTAssertNil(p.turnLoadout, "nothing to change to yet")

        p.unspentTokens = 10
        for _ in 0..<10 { p.spendToken(on: "style", rules: rules) }
        XCTAssertEqual(p.choices(tier: 2, defaults: defaults, rules: rules), ["hack", "gouge", "massive"])
        XCTAssertEqual(p.choices(tier: 0, defaults: defaults, rules: rules), ["check"])
        p.nextTurn(tier: 2, defaults: defaults, rules: rules)
        XCTAssertEqual(p.turns(defaults: defaults), ["check", "snap", "gouge"])
        p.nextTurn(tier: 2, defaults: defaults, rules: rules)
        p.nextTurn(tier: 2, defaults: defaults, rules: rules)
        XCTAssertNil(p.turnLoadout, "back round to the default")

        p.nextTurn(tier: 2, defaults: defaults, rules: rules)
        p.resetTokens(rules: rules)
        p.dropLockedTurns(defaults: defaults, rules: rules)
        XCTAssertEqual(p.turns(defaults: defaults), defaults, "a reset takes the unlock back")
    }
}
