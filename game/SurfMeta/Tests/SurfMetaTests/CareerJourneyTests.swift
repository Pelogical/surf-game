// Whole player journeys across Career, Free Surf, economy and the save, against the real data files: a fresh
// profile surfs, earns, levels, spends and resets tokens, opens packs, equips what it pulls, wins contests, earns the
// midlength and comes back from a save. Plus the exploit checks the economy has to survive.
import XCTest
import Foundation
@testable import SurfMeta

final class CareerJourneyTests: XCTestCase {
    var rules: ProgressionRules!
    var career: CareerRules!
    var packs: PackRules!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                      contests: data.appendingPathComponent("contests.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
    }

    private func fresh(seed: UInt64 = 11) -> PlayerProfile {
        var n = 0
        return PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: seed) { n += 1; return "j\(n)" }
    }

    /// A seeded ride as the gameplay rules would report it, converted to the wave score once (as PlayerProgress does).
    private func ride(_ rng: inout SplitMix64, cls: String) -> RideReport {
        let roll = rng.nextInt(100)
        if roll < 15 { return RideReport(outcome: "wipeout", scoreMilli: rules.ride.waveMilli(500 + rng.nextInt(2_000)), boardClass: cls) }
        let raw = roll < 25 ? 10_000 + rng.nextInt(9_000) : 1_500 + rng.nextInt(6_000) // a barrel, or turns
        return RideReport(outcome: roll < 40 ? "kick_out" : "completed", scoreMilli: rules.ride.waveMilli(raw), boardClass: cls)
    }

    func testAFreshProfileSurfsLevelsSpendsOpensPacksEquipsAndWinsItsWayToTheMidlength() throws {
        var p = fresh()
        var rng = SplitMix64(seed: 42)
        XCTAssertEqual(p.level, 1)
        XCTAssertEqual(p.coins, 0)
        XCTAssertEqual(Set(p.quiver.keys), ["shortboard", "fish", "longboard"])

        // Free Surf at Newport: a session of 40 waves.
        var s = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: 1)
        var credits = 0
        for _ in 0..<40 {
            let w = s.finish(ride(&rng, cls: p.rideClass), profile: &p, rules: rules, career: career, packs: packs)
            credits += w.payout.grants.filter { if case .packCredit = $0 { return true }; return false }.count
        }
        let summary = s.end(profile: &p)
        XCTAssertEqual(summary.waves, 40)
        XCTAssertGreaterThan(p.level, 2, "40 waves lift a new player a few levels")
        XCTAssertGreaterThan(p.coins, 300, "enough for a standard pack")
        XCTAssertGreaterThan(p.unspentTokens, 0)
        XCTAssertEqual(p.prog.packCredits["standard", default: 0] >= credits, true)

        // Spend a token, then take it back for free (below level 10).
        let tokens = p.unspentTokens
        XCTAssertTrue(p.spendToken(on: "technique", rules: rules))
        XCTAssertEqual(p.resetCost(rules), 0)
        let coinsBefore = p.coins
        XCTAssertTrue(p.resetTokens(rules: rules))
        XCTAssertEqual(p.unspentTokens, tokens)
        XCTAssertEqual(p.coins, coinsBefore)
        XCTAssertTrue(p.spendToken(on: "style", rules: rules))

        // Open standard packs while the coins last, and equip the first board pulled.
        var pulled: [OwnedItem] = []
        while p.coins >= 300 {
            for d in try p.openPack("standard", rules: packs, now: Date(timeIntervalSince1970: 100)) {
                if case .item(let it) = d { pulled.append(it) }
            }
        }
        XCTAssertGreaterThan(p.packState.opened, 0)
        XCTAssertGreaterThanOrEqual(p.coins, 0)
        if let board = pulled.first(where: { $0.kind == .board }), let cls = board.board?.cls {
            XCTAssertTrue(p.equip(board.id))
            XCTAssertEqual(p.quiver[cls], board.id)
        }

        // Career: win Newport Locals and Jetty Jam (tier 1 of the Newport Tour), which completes the tier and earns the midlength.
        XCTAssertTrue(p.boards(of: "midlength").isEmpty)
        while p.level < 3 { p.award(outcome: "completed", scoreMilli: 7_000, rules: rules) }
        for stop in ["newport", "newport_jetty_jam"] {
            var heat = try XCTUnwrap(p.makeHeat(at: stop, career: career))
            heat.simulate(playerScores: [9_000, 9_200, 8_800], rules: career.contests)
            let out = p.finishHeat(heat, career: career, rules: rules, day: 2)
            XCTAssertTrue(out.cleared, "\(stop): place \(out.place)")
        }
        XCTAssertTrue(p.isTierComplete(1, campaign: career.campaign))
        XCTAssertFalse(p.boards(of: "midlength").isEmpty)
        XCTAssertTrue(p.ownsCosmetic("contest-newport"))
        XCTAssertEqual(p.inventory.first { $0.cosmeticId == "contest-newport" }?.rarity, .epic)

        // Ride the new class back in Free Surf, then save and come back.
        while p.rideClass != "midlength" { p.nextRideClass(rules) }
        var s2 = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: 2)
        s2.finish(RideReport(outcome: "completed", scoreMilli: 6_500, boardClass: p.rideClass), profile: &p, rules: rules)
        _ = s2.end(profile: &p)

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("journey-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProfileStore(url: dir.appendingPathComponent("profile.json"))
        try store.save(p)
        // The save keeps dates to the second (ISO 8601), so compare what the player sees.
        let back = try XCTUnwrap(try store.load())
        XCTAssertEqual(back.level, p.level); XCTAssertEqual(back.coins, p.coins); XCTAssertEqual(back.ranks, p.ranks)
        XCTAssertEqual(back.inventory.map(\.id), p.inventory.map(\.id)); XCTAssertEqual(back.quiver, p.quiver)
        XCTAssertEqual(back.rideClass, p.rideClass); XCTAssertEqual(back.prog, p.prog)
        XCTAssertEqual(back.packState, p.packState); XCTAssertEqual(back.econ.earnedPackChancePermille, p.econ.earnedPackChancePermille)
        try store.save(back)
        XCTAssertEqual(try store.load(), back, "a loaded save round-trips exactly")
    }

    func testTheEarnedPackChanceBuildsInFreeSurfButNotInPracticeOrOnWipeouts() {
        var p = fresh()
        var free = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: 1)
        var hits = 0
        for _ in 0..<400 {
            let w = free.finish(RideReport(outcome: "completed", scoreMilli: 5_000), profile: &p, rules: rules, packs: packs)
            hits += w.payout.grants.filter { if case .packCredit("standard", _) = $0 { return true }; return false }.count
        }
        // About one per 20 rides by design; seeded, so a band.
        XCTAssertTrue((8...40).contains(hits), "\(hits) free packs in 400 waves")
        XCTAssertGreaterThanOrEqual(p.prog.packCredits["standard", default: 0], hits, "level-track packs add to these")

        var q = fresh()
        var practice = FreeSurfSession.start(at: "newport", profile: q, campaign: career.campaign, practice: true, day: 1)
        var wipe = FreeSurfSession.start(at: "newport", profile: q, campaign: career.campaign, day: 1)
        for _ in 0..<200 {
            practice.finish(RideReport(outcome: "completed", scoreMilli: 9_000), profile: &q, rules: rules, packs: packs)
            wipe.finish(RideReport(outcome: "wipeout", scoreMilli: 4_000), profile: &q, rules: rules, packs: packs)
        }
        XCTAssertEqual(q.econ.earnedPackChancePermille, 0, "Practice jumps to a section; wipeouts reset the streak")
    }

    // MARK: exploits

    func testDuplicatesNeverPayBackWhatAPackCosts() throws {
        // A finished collection turns every pull into a refund; that must not mint coins.
        for pack in packs.packs where pack.forSale {
            let odds = pack.rarityPermille ?? packs.rarityPermille
            let ev = odds.reduce(0) { $0 + $1.value * (packs.duplicateRefundCoins[$1.key] ?? 0) } * pack.items / 1000
            let worst = (packs.duplicateRefundCoins.values.max() ?? 0) * pack.items
            XCTAssertLessThan(ev * 2, pack.priceCoins, "\(pack.id): refunds average \(ev) of \(pack.priceCoins)")
            _ = worst
        }
    }

    func testResetIsFreeUntilTenThenCostsAndNeverMintsTokens() {
        var p = fresh()
        p.award(outcome: "completed", scoreMilli: 9_000, rules: rules)
        while p.level < rules.resetFreeBelowLevel { p.award(outcome: "completed", scoreMilli: 9_000, rules: rules) }
        let total = p.unspentTokens + p.ranks.values.reduce(0, +)
        XCTAssertTrue(p.spendToken(on: "stoke", rules: rules))
        p.coins = rules.resetCostCoins - 1
        XCTAssertFalse(p.resetTokens(rules: rules), "past level \(rules.resetFreeBelowLevel - 1) it costs coins")
        p.coins = rules.resetCostCoins
        XCTAssertTrue(p.resetTokens(rules: rules))
        XCTAssertEqual(p.coins, 0)
        XCTAssertFalse(p.resetTokens(rules: rules), "nothing spent, nothing to reset")
        XCTAssertEqual(p.unspentTokens + p.ranks.values.reduce(0, +), total, "tokens are only ever moved")
    }

    func testPracticeAndRepeatHeatsNeverOutEarnFreeSurf() throws {
        // Per wave: Practice pays half of Free Surf at the same streak.
        var a = fresh(), b = fresh()
        var free = FreeSurfSession.start(at: "newport", profile: a, campaign: career.campaign, day: 1)
        var prac = FreeSurfSession.start(at: "newport", profile: b, campaign: career.campaign, practice: true, day: 1)
        for _ in 0..<30 {
            free.finish(RideReport(outcome: "completed", scoreMilli: 8_000), profile: &a, rules: rules)
            prac.finish(RideReport(outcome: "completed", scoreMilli: 8_000), profile: &b, rules: rules)
        }
        XCTAssertLessThanOrEqual(prac.xp * 2, free.xp + 2, "practice \(prac.xp) vs free \(free.xp)")

        // A repeat Newport clear (a 5 minute heat) pays less XP than 5 minutes of Free Surf (about 10 waves).
        var c = fresh()
        for _ in 0..<2 {
            var heat = try XCTUnwrap(c.makeHeat(at: "newport", career: career))
            heat.simulate(playerScores: [9_500, 9_500], rules: career.contests)
            c.finishHeat(heat, career: career, rules: rules, day: 1)
        }
        var heat = try XCTUnwrap(c.makeHeat(at: "newport", career: career))
        heat.simulate(playerScores: [9_500, 9_500], rules: career.contests)
        let repeatXp = c.finishHeat(heat, career: career, rules: rules, day: 1).payout.xp
        var d = fresh()
        var s = FreeSurfSession.start(at: "newport", profile: d, campaign: career.campaign, day: 1)
        for _ in 0..<10 { s.finish(RideReport(outcome: "completed", scoreMilli: 7_000), profile: &d, rules: rules) }
        XCTAssertLessThan(repeatXp, s.xp, "repeat heat \(repeatXp) vs Free Surf \(s.xp)")
    }
}
