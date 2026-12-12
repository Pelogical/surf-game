// The Newport Tour (owner 2026-12-10): with Newport the only launch break, Career is 7 contest stops held at Newport
// across the 4 tiers. Against the real data files: every stop is playable and reachable, each one differs (waves,
// conditions, field, format, prize), every board class is earnable, nothing needs a perfect 10, Free Surf alone still
// gets a player to the cap, and a fresh profile can go all the way to Newport Champion through a save.
import XCTest
import Foundation
@testable import SurfMeta

final class NewportTourTests: XCTestCase {
    var rules: ProgressionRules!
    var career: CareerRules!
    var packs: PackRules!
    var campaign: CampaignRules { career.campaign }

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                      contests: data.appendingPathComponent("contests.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
    }

    private func fresh(seed: UInt64 = 21) -> PlayerProfile {
        var n = 0
        return PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: seed) { n += 1; return "t\(n)" }
    }

    private var tour: [CampaignRules.Break] { campaign.breaks.filter(\.playable) }

    // MARK: structure

    func testSevenPlayableStopsAllHeldAtNewportAcrossFourTiers() {
        XCTAssertEqual(tour.count, 7)
        XCTAssertTrue(tour.allSatisfy { $0.venueId == "newport" })
        XCTAssertEqual(Set(tour.map(\.tier)), [1, 2, 3, 4])
        XCTAssertEqual(campaign.venues.filter(\.playable).map(\.id), ["newport"], "Free Surf lists Newport once")
        XCTAssertEqual(campaign.venue(of: "newport_open"), "newport")
        XCTAssertEqual(Set(tour.map(\.eventName)).count, 7, "every stop has its own name")
    }

    func testEveryStopIsItsOwnContest() {
        for b in tour {
            XCTAssertNotNil(b.waveCondition, b.id)
            let mm = b.waveMm ?? []
            XCTAssertEqual(mm.count, 2, b.id)
            // Owner 2026-12-10: standard waves about 6-8 ft, building to 8-12 ft. Never small beginner waves.
            XCTAssertGreaterThanOrEqual(mm.first ?? 0, 1_800, "\(b.id): at least 6 ft")
            XCTAssertNotNil(b.contest?.rivals, b.id)
            XCTAssertNotNil(b.contest?.headline, b.id)
            XCTAssertNotNil(b.conditions?.time, b.id)
            XCTAssertGreaterThanOrEqual((career.contests.challenges.breaks[b.id] ?? []).count, 3, b.id)
        }
        // Waves get bigger as the tour goes on, and no two stops share waves and field.
        let lows = tour.map { $0.waveMm![0] }
        XCTAssertEqual(lows, lows.sorted())
        XCTAssertGreaterThanOrEqual(tour.last!.waveMm![1], 3_600, "the final reaches 12 ft")
        let keys = tour.map { "\($0.waveCondition!)|\($0.contest!.rivals!.joined(separator: ","))" }
        XCTAssertEqual(Set(keys).count, keys.count)
        // The field's specialties match what the day favours somewhere in the tour (rivals are characters).
        for b in tour { for id in b.contest?.rivals ?? [] {
            XCTAssertNotNil(career.contests.rivals.first { $0.id == id }?.bio, "\(id) has a personality line")
        } }
    }

    func testEachStopSeatsItsOwnFieldAndFormat() throws {
        for b in tour {
            var h = Heat(breakId: b.id, tier: b.tier, seed: 9, rules: career.contests, stop: b.contest)
            XCTAssertEqual(Array(h.competitors.dropFirst().map(\.id)), b.contest!.rivals!, b.id)
            if let s = b.contest?.heatSeconds { XCTAssertEqual(h.seconds, s, b.id) }
            _ = h.advance(to: h.seconds)
            XCTAssertTrue(h.competitors.dropFirst().allSatisfy { !$0.waves.isEmpty }, b.id)
        }
        // The rivals whose specialty the day favours surf better there than on a neutral day.
        let open = try XCTUnwrap(campaign.breakInfo("newport_open"))
        let neutral = StopContest(heatSeconds: open.contest?.heatSeconds, maxWaves: open.contest?.maxWaves,
                                  fieldMeanShiftMilli: open.contest?.fieldMeanShiftMilli, rivals: open.contest?.rivals)
        var favoured = 0, plain = 0
        for seed in 0..<60 as Range<UInt64> {
            var a = Heat(breakId: open.id, tier: open.tier, seed: seed, rules: career.contests, stop: open.contest)
            var b = Heat(breakId: open.id, tier: open.tier, seed: seed, rules: career.contests, stop: neutral)
            _ = a.advance(to: a.seconds); _ = b.advance(to: b.seconds)
            favoured += a.competitors.dropFirst().map { $0.total(counting: 2) }.reduce(0, +)
            plain += b.competitors.dropFirst().map { $0.total(counting: 2) }.reduce(0, +)
        }
        XCTAssertGreaterThan(favoured, plain, "tube specialists like a hollow day")
    }

    // MARK: rewards and boards

    func testEveryStopPaysAMeaningfulFirstClearPrize() {
        for b in tour where b.id != "newport" {
            XCTAssertNotNil(b.prize, b.id)
        }
        XCTAssertEqual(tour.last?.prize?.pack, "legend")
        XCTAssertEqual(tour.last?.winTitle, "Newport Champion")
    }

    func testEveryBoardClassIsEarnableAtNewport() throws {
        // Midlength: tier 1 complete (Locals + Jetty Jam). Gun: level 13. Both reachable with launch content.
        var p = fresh()
        while p.level < 3 { p.award(outcome: "completed", scoreMilli: 7_000, rules: rules) }
        for id in ["newport", "newport_jetty_jam"] {
            var h = try XCTUnwrap(p.makeHeat(at: id, career: career))
            h.simulate(playerScores: [9_000, 8_800], rules: career.contests)
            XCTAssertTrue(p.finishHeat(h, career: career, rules: rules, day: 1).cleared, id)
        }
        XCTAssertFalse(p.boards(of: "midlength").isEmpty, "midlength from the first two Newport contests")
        while p.level < 13 { p.award(outcome: "completed", scoreMilli: 7_000, rules: rules) }
        XCTAssertFalse(p.boards(of: "gun").isEmpty)
        for cls in rules.boardClasses { XCTAssertFalse(p.boards(of: cls).isEmpty, "\(cls) owned") }
    }

    func testFreeSurfAtNewportPaysAtTheHighestOpenedTourTier() throws {
        var p = fresh()
        XCTAssertEqual(p.payTier(at: "newport", campaign: campaign), 1)
        while p.level < 6 { p.award(outcome: "completed", scoreMilli: 7_000, rules: rules) }
        for id in ["newport", "newport_jetty_jam"] {
            var h = try XCTUnwrap(p.makeHeat(at: id, career: career))
            h.simulate(playerScores: [9_000, 8_800], rules: career.contests)
            p.finishHeat(h, career: career, rules: rules, day: 1)
        }
        XCTAssertTrue(p.isUnlocked("newport_pier_pro", campaign: campaign))
        XCTAssertEqual(p.payTier(at: "newport", campaign: campaign), 2)
    }

    // MARK: journeys

    /// A ride as the native judge scores it (anchors from RideJudge calibration: one big hack ~4.7, three linked turns
    /// ~7, clean barrel ~6, deep barrel with spit ~8.4; capped at 9.4 so no wave in this journey is a 10).
    private func ride(_ r: inout SplitMix64, cls: String, skill: Double, barrels: Bool) -> RideReport {
        if r.unit() < 0.14 - 0.08 * skill {
            return RideReport(outcome: "wipeout", scoreMilli: 1_500 + r.nextInt(2_000), boardClass: cls)
        }
        let barrel = barrels && r.unit() < 0.3
        let base = 4.7 + 2.6 * skill + r.gaussian() * 0.9 + (barrel ? 1.2 : 0)
        let s = Int(min(9.4, max(1, base)) * 1000)
        let air = r.unit() < 0.15 + 0.2 * skill
        return RideReport(outcome: r.unit() < 0.1 ? "kick_out" : "completed", scoreMilli: s,
                          maneuvers: ["turn": 2 + r.nextInt(4), "air": air ? 1 + r.nextInt(2) : 0, "floater": r.unit() < 0.2 ? 1 : 0],
                          barrels: barrel ? 1 + (r.unit() < 0.3 ? 1 : 0) : 0, boardClass: cls, setWave: r.unit() < 0.15)
    }

    func testAFreshInstallReachesNewportChampionWithoutAPerfectTenThroughASave() throws {
        var p = fresh()
        var r = SplitMix64(seed: 77)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tour-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProfileStore(url: dir.appendingPathComponent("profile.json"))
        var waves = 0, heats = 0, day = 1, bestWave = 0
        var prizes: [String: [Grant]] = [:], clearDays: [String: Int] = [:]

        while !tour.allSatisfy({ p.isCleared($0.id) }), day < 400 {
            // A session: Free Surf on the current stop's challenges (rotating through the owned boards, as the
            // challenges ask for different ones), then the next open contest the player hasn't cleared.
            let step = p.careerStep(career)
            var at = "newport"
            if case .stop(let b, _, _) = step { at = b.id }
            let skill = min(1, Double(waves) / 1200)
            let owned = p.ridableClasses(rules)
            let cls = owned[day % max(1, owned.count)]
            var s = FreeSurfSession.start(at: at, profile: p, campaign: campaign, day: day)
            for _ in 0..<12 {
                let w = ride(&r, cls: cls, skill: skill, barrels: (campaign.breakInfo(at)?.tier ?? 1) >= 2)
                bestWave = max(bestWave, w.scoreMilli)
                s.finish(w, profile: &p, rules: rules, career: career, packs: packs)
                waves += 1
            }
            _ = s.end(profile: &p)
            if let b = tour.first(where: { p.isUnlocked($0.id, campaign: campaign) && !p.isCleared($0.id) }) {
                let heatClass = b.tier == 4 && !p.boards(of: "gun").isEmpty ? "gun" : "shortboard"
                var h = try XCTUnwrap(p.makeHeat(at: b.id, career: career))
                let scores = (0..<max(2, h.seconds / 50)).map { _ in ride(&r, cls: heatClass, skill: skill, barrels: b.tier >= 2).scoreMilli }
                bestWave = max(bestWave, scores.max() ?? 0)
                h.simulate(playerScores: scores, rules: career.contests)
                let o = p.finishHeat(h, career: career, rules: rules, day: day)
                heats += 1
                if o.firstClear { prizes[b.id] = o.payout.grants; clearDays[b.id] = day }
            }
            // Coins go on packs; any board pulled for the ride class is equipped (the quiver loop).
            while p.coins >= 300, let drops = try? p.openPack("standard", rules: packs) {
                for case .item(let it) in drops where it.kind == .board && it.board?.cls == p.rideClass { _ = p.equip(it.id) }
            }
            // Spend tokens as they come.
            while p.unspentTokens > 0, p.spendToken(on: ["technique", "stoke", "style"][p.unspentTokens % 3], rules: rules) {}
            try store.save(p)
            p = try XCTUnwrap(try store.load(), "comes back from the save every day")
            day += 1
        }

        XCTAssertTrue(tour.allSatisfy { p.isCleared($0.id) }, "whole Newport Tour cleared by day \(day)")
        XCTAssertLessThan(bestWave, 10_000, "never needed a perfect 10")
        XCTAssertEqual(p.prog.titles.contains("Newport Champion"), p.isWon("newport_championship"))
        XCTAssertFalse(p.boards(of: "midlength").isEmpty)
        XCTAssertFalse(p.boards(of: "gun").isEmpty)
        for b in tour { XCTAssertFalse((prizes[b.id] ?? []).isEmpty, "\(b.id) paid a first-clear prize") }
        XCTAssertGreaterThanOrEqual(p.level, campaign.breaks.last { $0.playable }!.level)
        XCTAssertGreaterThan(p.packState.opened, 3)
        print("# Newport Tour journey: champion on day \(day - 1), \(waves) waves, \(heats) heats, level \(p.level), best wave \(bestWave)")
        print("# first clears by day: " + tour.map { "\($0.eventName) \(clearDays[$0.id] ?? -1)" }.joined(separator: ", "))
        print("# challenges done \(p.prog.career.challengesDone.count), titles \(p.prog.titles)")
    }

    func testFreeSurfAloneReachesTheCapAndTheGunWithoutCareer() {
        var p = fresh()
        var r = SplitMix64(seed: 5)
        var day = 1, waves = 0
        while p.level < rules.levelCap, day < 600 {
            var s = FreeSurfSession.start(at: "newport", profile: p, campaign: campaign, day: day)
            for _ in 0..<25 { s.finish(ride(&r, cls: p.rideClass, skill: min(1, Double(waves) / 1500), barrels: true),
                                       profile: &p, rules: rules, career: career, packs: packs); waves += 1 }
            _ = s.end(profile: &p)
            day += 1
        }
        XCTAssertEqual(p.level, rules.levelCap, "Free Surf only, \(waves) waves")
        XCTAssertFalse(p.boards(of: "gun").isEmpty, "the gun is a level reward, not a Career one")
        XCTAssertEqual(p.prog.career.heatsSurfed, 0)
        print("# Free Surf only: level \(rules.levelCap) after \(waves) waves (\(day - 1) days of 25 waves)")
    }
}

extension NewportTourTests {
    /// Saves from before the pacing pass (flat 30-wave ranks, 3 class / 4 style) never see a rank go down, so no rank
    /// and its coins are paid twice.
    func testMasteryRanksNeverDropBelowTheOldFlatRanks() {
        let m = rules.mastery
        for waves in 0...600 {
            XCTAssertGreaterThanOrEqual(m.rank(waves: waves, most: m.classRanks), min(3, waves / 30), "class, \(waves) waves")
            XCTAssertGreaterThanOrEqual(m.rank(waves: waves, most: m.styleRanks), min(4, waves / 30), "style, \(waves) waves")
        }
    }
}
