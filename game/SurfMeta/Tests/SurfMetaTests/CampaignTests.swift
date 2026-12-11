// Career against the real data/campaign.json and data/contests.json: tiers open by clears plus level, 1st or 2nd
// clears a stop, Perfect 10s are prestige only, heats are seeded and judged by a five-judge panel.
import XCTest
import Foundation
@testable import SurfMeta

final class CampaignTests: XCTestCase {
    var rules: ProgressionRules!
    var career: CareerRules!
    var campaign: CampaignRules { career.campaign }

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

    /// A finished heat at `breakId` where the player rode these rule scores.
    private func heat(_ breakId: String, scores: [Int], player p: PlayerProfile) -> Heat {
        var h = p.makeHeat(at: breakId, career: career)!
        h.simulate(playerScores: scores, rules: career.contests)
        return h
    }

    func testTheTourShape() {
        XCTAssertEqual(campaign.breaks.count, 17, "11 breaks plus the 6 Newport Tour events")
        XCTAssertEqual(campaign.breaks.first?.id, "newport")
        XCTAssertEqual(campaign.venues.filter(\.playable).map(\.id), ["newport"], "Newport is the only playable break this sprint")
        XCTAssertTrue(campaign.breaks.filter(\.playable).allSatisfy { $0.venueId == "newport" }, "every playable stop is held at Newport")
        XCTAssertEqual(campaign.breaks.last?.id, "mavericks")
        XCTAssertEqual(campaign.breaks.last?.level, rules.levelCap, "owner: Mavericks is the finale at the cap")
        XCTAssertEqual(Set(campaign.breaks.map(\.region)).count, 5, "five regions on the map")
        XCTAssertEqual(campaign.breaks(inTier: 4).filter(\.isVenue).map { $0.contestBoards ?? [] }, [["gun"], ["gun"], ["gun"]],
                       "big-wave breaks need the gun; the Newport Championship leaves the board to the player")
        XCTAssertEqual(campaign.clearPlace, 2)
        let challenges = career.contests.challenges
        for b in campaign.breaks {
            XCTAssertEqual(challenges.breaks[b.id]?.count, challenges.perBreakByTier[b.tier - 1], b.id)
        }
    }

    func testStopsOpenByTierClearsAndLevelNotByPerfectTens() throws {
        var p = newPlayer()
        XCTAssertTrue(p.isUnlocked("newport", campaign: campaign))
        XCTAssertFalse(p.isUnlocked("malibu", campaign: campaign), "needs level 2")
        p.level = 2
        XCTAssertTrue(p.isUnlocked("malibu", campaign: campaign), "no perfect 10 needed any more")
        p.level = 10
        XCTAssertFalse(p.isUnlocked("lower_trestles", campaign: campaign), "tier 2 needs both tier 1 contests")

        p.finishHeat(heat("newport", scores: [9_500, 9_600, 9_800], player: p), career: career, rules: rules, day: 1)
        XCTAssertTrue(p.isCleared("newport"))
        XCTAssertFalse(p.isTierOpen(2, campaign: campaign))
        let goal = p.careerStep(career)
        if case .stop = goal {} else if case .locked(let b, _, let clears, let tier) = goal {
            XCTAssertEqual(b.id, "newport_jetty_jam"); XCTAssertNil(clears); XCTAssertNil(tier)
        }
        var q = p
        q.finishHeat(q.makeHeat(at: "malibu", career: career).map { var h = $0; h.simulate(playerScores: [9_500, 9_700], rules: career.contests); return h }!,
                     career: career, rules: rules, day: 1)
        XCTAssertTrue(q.isTierOpen(2, campaign: campaign))
        XCTAssertTrue(q.isUnlocked("lower_trestles", campaign: campaign))
        XCTAssertFalse(q.isUnlocked("uluwatu", campaign: campaign), "tier 3 needs 2 tier-2 clears")
        XCTAssertNil(q.nextGoal(campaign)?.needsPerfectAt, "perfect 10s never gate")
    }

    func testOneOrTwoClearsAndFirstPaysMoreAndRepeatsPayAQuarter() throws {
        let R = career.contests.rewards
        var p = newPlayer()
        let win = heat("newport", scores: [9_900, 9_900, 9_900], player: p)
        XCTAssertEqual(win.playerPlace, 1)
        let coins0 = p.coins
        let o = p.finishHeat(win, career: career, rules: rules, day: 1)
        XCTAssertTrue(o.cleared && o.firstClear)
        XCTAssertTrue(o.payout.grants.contains(.coins(R.clearCoins[0] * R.firstPlacePermille / 1000, reason: "contest")), "1st pays 25% more")
        XCTAssertEqual(p.coins - coins0, o.payout.coins)
        XCTAssertTrue(o.payout.grants.contains(.contestClear(breakId: "newport", place: 1)))
        XCTAssertTrue(p.ownsCosmetic("contest-newport"), "first-clear prize")
        XCTAssertTrue(p.isWon("newport"))

        let again = p.finishHeat(heat("newport", scores: [9_900, 9_900], player: p), career: career, rules: rules, day: 1)
        XCTAssertFalse(again.firstClear)
        XCTAssertTrue(again.payout.grants.contains(.coins(R.clearCoins[0] * R.firstPlacePermille / 1000 * R.repeatClearPermille / 1000, reason: "contest")))

        var q = newPlayer()
        let lose = heat("newport", scores: [500, 800], player: q)
        XCTAssertGreaterThan(lose.playerPlace, 2)
        let l = q.finishHeat(lose, career: career, rules: rules, day: 1)
        XCTAssertFalse(l.cleared)
        XCTAssertFalse(q.isCleared("newport"))
        XCTAssertEqual(q.prog.career.heatsSurfed, 1)
    }

    func testClearingTierOneEarnsTheMidlength() throws {
        var p = newPlayer()
        p.level = 4
        XCTAssertTrue(p.boards(of: "midlength").isEmpty)
        p.finishHeat(heat("newport", scores: [9_900, 9_900], player: p), career: career, rules: rules, day: 1)
        XCTAssertTrue(p.boards(of: "midlength").isEmpty, "only when all of tier 1 is cleared")
        // Unbuilt breaks never block a tier (owner 2026-12-10, Newport Tour): tier 1 is Newport Locals + Jetty Jam.
        p.level = 4
        let o = p.finishHeat(heat("newport_jetty_jam", scores: [9_900, 9_900], player: p), career: career, rules: rules, day: 1)
        XCTAssertEqual(p.boards(of: "midlength").count, 1)
        XCTAssertNotNil(p.equippedBoard("midlength"))
        XCTAssertTrue(o.payout.grants.contains { if case .board(_, "Common midlength") = $0 { return true }; return false })
        XCTAssertTrue(o.payout.grants.contains(.breakOpened("newport_pier_pro")) || p.level < 6)
    }

    func testHeatsAreSeededJudgedAndRanked() throws {
        let p = newPlayer()
        let a = p.makeHeat(at: "newport", career: career)!, b = p.makeHeat(at: "newport", career: career)!
        XCTAssertEqual(a, b, "same save, same heat")
        XCTAssertEqual(a.competitors.count, 4, "the player and 3 rivals")
        XCTAssertEqual(Set(a.competitors.map(\.id)).count, 4)
        XCTAssertEqual(a.seconds, career.contests.format(tier: 1).heatSeconds)
        XCTAssertTrue(a.schedule.allSatisfy { $0.atSec > 0 && $0.atSec < a.seconds })
        for r in a.schedule { XCTAssertEqual(r.wave.judges.count, 5) }

        var h = a
        XCTAssertEqual(h.advance(to: 0), [])
        let events = h.advance(to: h.seconds)
        XCTAssertEqual(events.last, .horn)
        XCTAssertNil(h.recordPlayerWave(rawMilli: 9_000, rules: career.contests), "no waves after the horn")
        XCTAssertEqual(h.standings.map(\.place).sorted(), h.standings.map(\.place))
        XCTAssertEqual(h.playerPlace, 4, "no waves, last")

        var j = b
        j.advance(to: j.seconds / 2)
        XCTAssertNotNil(j.playerNeeds(place: 2), "one wave can still do it at half time")
        let w = j.recordPlayerWave(rawMilli: 7_000, rules: career.contests)!
        XCTAssertEqual(j.priority.last, 0, "riding a wave sends the player to the back")
        XCTAssertTrue(abs(w.finalMilli - 7_000) < 1_000)
    }

    func testTheJudgingPanelDropsHighAndLowAndKeepsATenATen() {
        var rng = SplitMix64(seed: 1)
        let J = career.contests.judging
        let ten = JudgedWave.judge(10_000, rules: J, rng: &rng)
        XCTAssertEqual(ten.finalMilli, 10_000)
        XCTAssertEqual(ten.judges, [10_000, 10_000, 10_000, 10_000, 10_000])
        for raw in stride(from: 0, through: 9_900, by: 900) {
            let w = JudgedWave.judge(raw, rules: J, rng: &rng)
            let mid = w.judges.sorted().dropFirst().dropLast()
            XCTAssertEqual(w.finalMilli, mid.reduce(0, +) / 3 / 10 * 10)
            XCTAssertLessThan(w.finalMilli, 10_000, "only a perfect ride is a 10")
            XCTAssertTrue(w.judges.allSatisfy { $0 % 100 == 0 }, "judges score in tenths")
        }
        XCTAssertEqual(J.band(8_100), "EXCELLENT")
        XCTAssertEqual(J.band(4_500), "AVERAGE")
    }

    func testPerfectTensArePrestigeOnly() throws {
        var p = newPlayer()
        XCTAssertFalse(p.recordScore(9_999, at: "newport", campaign: campaign))
        XCTAssertFalse(p.recordScore(50_000, at: "tube_lab", campaign: campaign), "the test scene is not in the campaign")
        XCTAssertTrue(p.recordScore(10_000, at: "newport", campaign: campaign))
        XCTAssertFalse(p.recordScore(12_000, at: "newport", campaign: campaign), "only the first counts")
        let o = p.payPerfect10(at: "newport", career: career, rules: rules)
        XCTAssertTrue(o.grants.contains(.perfect10("newport")))
        XCTAssertTrue(o.grants.contains(.title("Newport Local")))
        XCTAssertEqual(p.prog.packCredits["boards"], 1)
        XCTAssertEqual(p.payPerfect10(at: "newport", career: career, rules: rules).grants, [], "paid once")
        XCTAssertFalse(p.isUnlocked("lower_trestles", campaign: campaign), "a 10 opens nothing")
    }

    func testPassOnlyBreaksPayAtTheHighestClearedTier() {
        var p = newPlayer()
        XCTAssertEqual(p.payTier(at: "pipeline", campaign: campaign), 1)
        XCTAssertEqual(p.payTier(at: "newport", campaign: campaign), 1)
        var pr = p.prog; pr.career.cleared = ["newport", "malibu", "lower_trestles"]; p.progress = pr
        XCTAssertEqual(p.payTier(at: "pipeline", campaign: campaign), 2)
    }

    func testBigWaveContestsOnlyTakeTheGun() {
        var p = newPlayer()
        XCTAssertEqual(p.contestClasses(at: "mavericks", campaign: campaign, rules: rules), [])
        p.addXP(rules.xpToNext.prefix(12).reduce(0, +), rules: rules)
        XCTAssertEqual(p.contestClasses(at: "mavericks", campaign: campaign, rules: rules), ["gun"])
        XCTAssertEqual(p.contestClasses(at: "newport", campaign: campaign, rules: rules), ["shortboard", "fish", "longboard", "gun"])
    }

    func testContinueCareerGoesToTheNextThingToDo() {
        var p = newPlayer()
        guard case .stop(let b, let next, let cleared) = p.careerStep(career) else { return XCTFail() }
        XCTAssertEqual(b.id, "newport"); XCTAssertEqual(next?.id, "newport_1"); XCTAssertFalse(cleared)
        var pr = p.prog
        pr.career.cleared = ["newport"]; pr.career.challengesDone = ["newport_1", "newport_2", "newport_3"]
        p.progress = pr
        guard case .locked(let l, let lvl, _, _) = p.careerStep(career) else { return XCTFail() }
        XCTAssertEqual(l.id, "newport_jetty_jam", "the next Newport Tour event, never an unbuilt break while one is left")
        XCTAssertEqual(lvl, 3)
    }

    // MARK: the wave score scale (raw ride points from the gameplay rules -> 0-10)

    func testRawPointsMapOntoTheTenPointScale() {
        let r = rules.ride
        XCTAssertEqual(r.waveMilli(0), 0)
        XCTAssertEqual(r.waveMilli(-50), 0)
        XCTAssertEqual(r.waveMilli(3_123), 3_123, "turn-only rides read as they are (novice replay)")
        XCTAssertEqual(r.waveMilli(6_895), 6_290, "expert turns on newport_rep")
        XCTAssertEqual(r.waveMilli(15_000), 8_000, "one clean Newport barrel")
        XCTAssertEqual(r.waveMilli(40_000), 10_000)
        XCTAssertEqual(r.waveMilli(90_000), 10_000)
        var last = 0
        for raw in stride(from: 0, through: 50_000, by: 250) { let w = r.waveMilli(raw); XCTAssertGreaterThanOrEqual(w, last); last = w }
    }

    func testOneCleanBarrelIsNotAPerfectTen() {
        // Measured on the reference sim: a lone clean 2 s Newport barrel scores 10.5-19 raw points, two score 30-34.
        var p = newPlayer()
        for raw in [10_551, 19_097, 33_995] {
            XCTAssertFalse(p.recordScore(rules.ride.waveMilli(raw), at: "newport", campaign: campaign), "raw \(raw)")
        }
        XCTAssertTrue(p.recordScore(rules.ride.waveMilli(40_000), at: "newport", campaign: campaign))
    }
}
