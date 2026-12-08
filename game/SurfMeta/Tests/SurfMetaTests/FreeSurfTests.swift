// The Free Surf loop and payouts against the real data/progression.json: streak grow / hold / reset, set waves,
// additive capped bonuses, the per-wave coin cap, tier pay, Practice, daily goals, the level track, Legend levels.
import XCTest
import Foundation
@testable import SurfMeta

final class FreeSurfTests: XCTestCase {
    var rules: ProgressionRules!
    var career: CareerRules!

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                      contests: data.appendingPathComponent("contests.json"))
    }

    private func newPlayer() -> PlayerProfile {
        var n = 0
        return PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: 7) { n += 1; return "i\(n)" }
    }

    private func ride(_ outcome: String, _ score: Int) -> RideReport { RideReport(outcome: outcome, scoreMilli: score) }
    private func ride(_ score: Int) -> RideReport { RideReport(outcome: "completed", scoreMilli: score) }

    func testTheStreakGrowsHoldsAndResets() {
        var p = newPlayer()
        var s = FreeSurfSession(breakId: "newport", payTier: 1, day: 100)
        XCTAssertEqual(s.label(rules), "x1")
        XCTAssertEqual(s.finish(ride(6_000), profile: &p, rules: rules).change, .grew)
        XCTAssertEqual(s.label(rules), "x1.5")
        XCTAssertEqual(s.finish(ride(4_900), profile: &p, rules: rules).change, .held, "clean under 5.0 holds")
        XCTAssertEqual(s.finish(ride("kick_out", 7_000), profile: &p, rules: rules).change, .held, "a kick-out banks and holds")
        s.skip()
        XCTAssertEqual(s.step, 1, "a passed wave holds")
        let g = s.finish(ride(5_000), profile: &p, rules: rules)
        XCTAssertEqual(g.sessionPointsMilli, 5_000 * 1_500 / 1_000, "the wave counts at the streak it was ridden on")
        XCTAssertEqual(s.step, 2)
        let w = s.finish(ride("wipeout", 3_000), profile: &p, rules: rules)
        XCTAssertEqual(w.change, .reset)
        XCTAssertEqual(w.sessionPointsMilli, 3_000, "a wipeout's points count raw")
        XCTAssertEqual(s.step, 0)
        for _ in 0..<9 { s.finish(ride(8_000), profile: &p, rules: rules) }
        XCTAssertEqual(s.label(rules), "x5", "the streak tops out at x5")
        s.quitMidWave()
        XCTAssertEqual(s.step, 0, "quitting mid-wave is a wipeout")
        XCTAssertEqual(p.prog.bestStreak["newport"], 5)
    }

    func testEveryFifthGrowingWaveBringsASetWave() {
        var p = newPlayer()
        var s = FreeSurfSession(breakId: "newport", payTier: 1, day: 100)
        var flags: [Bool] = []
        for _ in 0..<10 { flags.append(s.finish(ride(7_000), profile: &p, rules: rules).setWaveNext) }
        XCTAssertEqual(flags.enumerated().filter(\.element).map(\.offset), [4, 9])
        s.finish(ride(7_000), profile: &p, rules: rules)
        XCTAssertEqual(s.setWaves, 2, "waves 6 and 11 were set waves")
    }

    func testBonusesAddThenCapAndOneWavePaysAtMost30Coins() {
        var p = newPlayer()
        p.unspentTokens = 10
        for _ in 0..<10 { p.spendToken(on: "style", rules: rules) }
        let b = p.bonuses(streakStep: 5, rules: rules)
        XCTAssertEqual(b.xpBonus, 800, "Style 10 (+30%) plus x5 (+50%) is the +80% cap")
        XCTAssertEqual(b.coinMult, 2_000, "coins cap at 2.0x")
        let pay = p.pay(ride(10_000), context: PayContext(mode: .free, breakTier: 4, streakStep: 5), rules: rules)
        XCTAssertEqual(pay.coins, 30)
        let expected: Int = (40 + 100) * 1_800 / 1_000 * 1_600 / 1_000
        XCTAssertEqual(pay.xp, expected)
    }

    func testTierPayAndPracticeAndStreaksOnlyInFreeSurf() {
        var a = newPlayer(), b = newPlayer(), c = newPlayer(), d = newPlayer()
        let t1 = a.pay(ride(8_000), context: PayContext(mode: .free, breakTier: 1), rules: rules)
        let t3 = b.pay(ride(8_000), context: PayContext(mode: .free, breakTier: 3), rules: rules)
        XCTAssertEqual(t3.xp, t1.xp * 1_400 / 1_000)
        let contest = c.pay(ride(8_000), context: PayContext(mode: .contest, breakTier: 1, streakStep: 5), rules: rules)
        XCTAssertEqual(contest.xp, t1.xp, "no streak in contests")
        let practice = d.pay(ride(8_000), context: PayContext(mode: .practice, breakTier: 1), rules: rules)
        XCTAssertEqual(practice.xp, t1.xp / 2)

        var p = newPlayer()
        var s = FreeSurfSession(breakId: "newport", payTier: 1, practice: true, day: 100)
        for _ in 0..<6 { XCTAssertEqual(s.finish(ride(9_000), profile: &p, rules: rules).change, .none) }
        XCTAssertEqual(s.step, 0)
        XCTAssertNil(p.prog.daily, "goals never count in Practice")
    }

    func testDailyGoalsAreStableForADayAndPayWhenDone() throws {
        var p = newPlayer()
        let today = p.dailyGoals(day: 9_000, rules: rules).map(\.id)
        XCTAssertEqual(today.count, 3)
        XCTAssertEqual(Set(today).count, 3)
        XCTAssertEqual(p.dailyGoals(day: 9_000, rules: rules).map(\.id), today)
        XCTAssertEqual(DailyGoals.pick(day: 9_000, rules: rules, maxTier: 1).map(\.id), today)
        XCTAssertFalse(today.contains("barrel_1"), "no barrel goal before the reef tier")
        let days = (9_000..<9_030).map { DailyGoals.pick(day: $0, rules: rules, maxTier: 1).map(\.id) }
        XCTAssertGreaterThan(Set(days).count, 15, "goals change from day to day")

        var s = FreeSurfSession(breakId: "newport", payTier: 1, day: 9_000)
        var done: [Grant] = []
        for _ in 0..<40 {
            let r = RideReport(outcome: "completed", scoreMilli: 8_500, maneuvers: ["turn": 4, "air": 1], boardClass: "shortboard")
            done += s.finish(r, profile: &p, rules: rules).completed.filter { if case .dailyGoal = $0 { return true }; return false }
        }
        if today.contains("contest") { XCTAssertEqual(done.count, 2) } else { XCTAssertEqual(done.count, 3) }
        XCTAssertEqual(s.goalsDone, done.count)
    }

    func testTheLevelTrackGivesItemsPacksAndTheGun() {
        var p = newPlayer()
        let toTwo = p.addXP(rules.xpToNext[0], rules: rules)
        XCTAssertEqual(p.level, 2)
        XCTAssertTrue(toTwo.grants.contains(.level(2)))
        XCTAssertTrue(toTwo.grants.contains(.cosmetic("shorts-mid", .common)))
        XCTAssertTrue(p.ownsCosmetic("shorts-mid"))
        p.addXP(rules.xpToNext[1], rules: rules)
        XCTAssertEqual(p.prog.packCredits["standard"], 1, "level 3 gives a pack")
        p.addXP(rules.xpToNext[2], rules: rules)
        XCTAssertEqual(p.prog.styleTrials["groundswell"], 1, "level 4 lends a riding style for a session")
        XCTAssertTrue(p.boards(of: "gun").isEmpty)
        let toThirteen = p.addXP(rules.xpToNext[3..<12].reduce(0, +), rules: rules)
        XCTAssertEqual(p.level, 13)
        XCTAssertEqual(p.boards(of: "gun").count, 1)
        XCTAssertTrue(toThirteen.grants.contains { if case .board(_, "Common gun") = $0 { return true }; return false })
        XCTAssertEqual(p.unspentTokens, 12, "a token every level")

        var q = newPlayer()
        for id in ["shorts-mid", "shorts-short", "shorts-pro"] { q.add(cosmetic: id, rarity: .common, source: "test") }
        let c0 = q.coins
        let owned = q.addXP(rules.xpToNext[0], rules: rules)
        XCTAssertEqual(q.coins - c0, rules.levelTrack.fallbackCoins["common"])
        XCTAssertTrue(owned.grants.contains(.coins(rules.levelTrack.fallbackCoins["common"]!, reason: "owned")))
    }

    func testPastTheCapXPFillsLegendLevelsWithNoTokens() {
        var p = newPlayer()
        p.addXP(rules.xpToNext.reduce(0, +), rules: rules)
        XCTAssertEqual(p.level, rules.levelCap)
        let tokens = p.unspentTokens
        XCTAssertEqual(tokens, rules.levelCap - 1)
        let coins = p.coins
        let L = rules.legend
        let out = p.addXP(L.xpPerLevel * 10 + 5, rules: rules)
        XCTAssertEqual(p.prog.legendLevel, 10)
        XCTAssertEqual(p.prog.legendXp, 5)
        XCTAssertEqual(p.unspentTokens, tokens, "Legend levels never give tokens")
        XCTAssertEqual(p.coins - coins, L.coinsPerLevel * 10)
        XCTAssertEqual(p.prog.packCredits[L.pack], 2, "a Legend pack every 5th")
        XCTAssertTrue(out.grants.contains(.badge(10)))
        XCTAssertEqual(p.xp, 0)
    }

    func testPerksSwitchOnAtRankFiveAndTen() {
        var p = newPlayer()
        p.unspentTokens = 15
        for _ in 0..<5 { p.spendToken(on: "stoke", rules: rules) }
        XCTAssertEqual(p.activePerks(rules).map(\.id), ["wave_sense"])
        for _ in 0..<10 { p.spendToken(on: "technique", rules: rules) }
        XCTAssertEqual(Set(p.activePerks(rules).map(\.id)), ["wave_sense", "quick_recovery", "combo_link"])
        XCTAssertTrue(p.hasPerk("combo_link", rules: rules))
        XCTAssertEqual(rules.levelCap - 1, 24, "24 tokens: nobody maxes all three")
    }

    func testMasteryCountsCleanWavesFromLevelEight() {
        var p = newPlayer()
        let r = RideReport(outcome: "completed", scoreMilli: 6_000, boardClass: "fish", ridingStyle: "drift")
        p.pay(r, context: PayContext(mode: .free, breakTier: 1), rules: rules)
        XCTAssertNil(p.prog.masteryWaves["class:fish"], "not before level 8")
        p.level = rules.mastery.fromLevel
        var got: [Grant] = []
        for _ in 0..<rules.mastery.wavesPerRank { got += p.pay(r, context: PayContext(mode: .free, breakTier: 1), rules: rules).grants }
        XCTAssertTrue(got.contains(.mastery(track: "class:fish", rank: 1)))
        XCTAssertTrue(got.contains(.mastery(track: "style:drift", rank: 1)))
    }

    func testChallengesCountAtAnOpenStop() {
        var p = newPlayer()
        var s = FreeSurfSession.start(at: "newport", profile: p, campaign: career.campaign, day: 100)
        XCTAssertEqual(s.payTier, 1)
        let r = RideReport(outcome: "completed", scoreMilli: 7_200, maneuvers: ["turn": 3])
        let first = s.finish(r, profile: &p, rules: rules, career: career)
        XCTAssertTrue(first.payout.grants.contains(.challenge("newport_2")), "3 turns on one wave")
        XCTAssertTrue(first.payout.grants.contains(.challenge("newport_3")), "a 7.0")
        XCTAssertEqual(p.challengeProgress("newport_1"), 1)
        s.finish(r, profile: &p, rules: rules, career: career)
        s.finish(r, profile: &p, rules: rules, career: career)
        XCTAssertTrue(p.isChallengeDone("newport_1"))
    }

    func testOldSavesStillLoad() throws {
        let p = newPlayer()
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as! [String: Any]
        json.removeValue(forKey: "progress")
        let back = try JSONDecoder().decode(PlayerProfile.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(back.progress)
        XCTAssertEqual(back.prog, ProgressState())
    }
}
