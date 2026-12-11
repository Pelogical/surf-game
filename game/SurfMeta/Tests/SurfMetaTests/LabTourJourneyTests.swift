// Stage 2 of the Newport Tour journeys (Jack 2026-12-10: "complete career journeys from fresh installation through
// final championship using actual integrated scoring, reward, save and equipment systems"). The rides are not modelled:
// they come from SurfCore's GameplayTourLab (phone-thumb lab profiles, FreeSim, RideJudge, the app's wave path at each
// stop). Here every profile starts from a fresh install and plays the career loop through the real meta systems:
// Free Surf sessions pay XP and coins, heats are judged against the stop's field, prizes and boards are granted, coins
// open packs, pulled boards are equipped, tokens are spent, and the profile goes through the save every day.
//
//   LAB_TOUR=/w/.tour-rides.json swift test --package-path game/SurfMeta --filter LabTourJourneyTests
//
// Report only: it prints how far each profile gets and why it stops. It asserts what must hold for any profile (the
// save round-trips, a first clear pays its prize, nothing is cleared below the field's clear place) and never counts
// as a pass when the ride file is missing (it fails, it does not skip, when LAB_TOUR is set to a file that isn't there).
import XCTest
import Foundation
@testable import SurfMeta

final class LabTourJourneyTests: XCTestCase {
    struct TourRide: Codable { let outcome: String; let judgedMilli: Int; let rawMilli: Int; let families: [String: Int]; let set: Bool; let tubeTicks: Int; let heightMm: Int; let condition: String }
    struct TourRides: Codable { let rules: String; let wavesPerPool: Int; let note: String; let rides: [String: [String: [String: [TourRide]]]] }

    var rules: ProgressionRules!
    var career: CareerRules!
    var packs: PackRules!
    var campaign: CampaignRules { career.campaign }
    var tour: [CampaignRules.Break] { campaign.breaks.filter(\.playable) }

    override func setUpWithError() throws {
        let data = ProfileTests.repo.appendingPathComponent("data")
        rules = try ProgressionRules.load(data.appendingPathComponent("progression.json"))
        career = try CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                      contests: data.appendingPathComponent("contests.json"))
        packs = try PackRules.load(data.appendingPathComponent("packs.json"))
    }

    /// Hands out a profile's recorded rides in order for (context, board), wrapping round when a pool runs out.
    struct Pools {
        let rides: [String: [String: [TourRide]]]
        var cursor: [String: Int] = [:]
        var wrapped = 0
        mutating func next(_ ctx: String, _ board: String) -> TourRide {
            let pool = rides[ctx]?[board] ?? rides["free"]![board]!
            let k = ctx + "/" + board, i = cursor[k, default: 0]
            if i > 0 && i % pool.count == 0 { wrapped += 1 }
            cursor[k] = i + 1
            return pool[i % pool.count]
        }
    }

    func report(_ r: TourRide, cls: String) -> RideReport {
        RideReport(outcome: r.outcome, scoreMilli: r.judgedMilli, maneuvers: r.families, barrels: r.families["barrel"] ?? 0,
                   boardClass: cls, setWave: r.set)
    }

    func testLabProfilesPlayTheNewportTourFromAFreshInstall() throws {
        guard let path = ProcessInfo.processInfo.environment["LAB_TOUR"], !path.isEmpty else { throw XCTSkip("LAB_TOUR not set") }
        let file = try JSONDecoder().decode(TourRides.self, from: Data(contentsOf: URL(fileURLWithPath: path)))
        let maxDays = Int(ProcessInfo.processInfo.environment["LAB_TOUR_DAYS"] ?? "") ?? 200
        print("LAB-TOUR-BEGIN rules=\(file.rules) wavesPerPool=\(file.wavesPerPool) days<=\(maxDays) wavesPerDay=12")
        for name in file.rides.keys.sorted() {
            var pools = Pools(rides: file.rides[name]!)
            var n = 0
            var p = PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: 31) { n += 1; return "l\(n)" }
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("labtour-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            let store = ProfileStore(url: dir.appendingPathComponent("profile.json"))
            var day = 1, waves = 0, heats = 0, bestWave = 0, tens = 0, zeroWaves = 0
            var clearDay: [String: Int] = [:], attempts: [String: Int] = [:], bestPlace: [String: Int] = [:], bestHeat: [String: Int] = [:]
            var midDay = -1, gunDay = -1

            while !tour.allSatisfy({ p.isCleared($0.id) }), day <= maxDays {
                // Free Surf at the stop Continue Career points to (it rides that stop's waves), on a rotating owned board.
                var at = "newport"
                if case .stop(let b, _, _) = p.careerStep(career) { at = b.id }
                let owned = p.ridableClasses(rules)
                let cls = owned[day % max(1, owned.count)]
                var s = FreeSurfSession.start(at: at, profile: p, campaign: campaign, day: day)
                for _ in 0..<12 {
                    let r = pools.next(at == "newport" ? "free" : at, cls)
                    bestWave = max(bestWave, r.judgedMilli); if r.judgedMilli >= 10_000 { tens += 1 }; if r.judgedMilli == 0 { zeroWaves += 1 }
                    s.finish(report(r, cls: cls), profile: &p, rules: rules, career: career, packs: packs)
                    waves += 1
                }
                _ = s.end(profile: &p)
                // The next open, uncleared stop: one heat a day.
                if let b = tour.first(where: { p.isUnlocked($0.id, campaign: campaign) && !p.isCleared($0.id) }) {
                    let classes = p.contestClasses(at: b.id, campaign: campaign, rules: rules)
                    let heatClass = classes.contains("gun") && b.tier == 4 ? "gun" : classes.contains("shortboard") ? "shortboard" : classes.first ?? "shortboard"
                    var h = try XCTUnwrap(p.makeHeat(at: b.id, career: career))
                    let scores = (0..<max(2, h.seconds / 50)).map { _ in pools.next(b.id, heatClass).judgedMilli }
                    bestWave = max(bestWave, scores.max() ?? 0)
                    h.simulate(playerScores: scores, rules: career.contests)
                    let o = p.finishHeat(h, career: career, rules: rules, day: day)
                    heats += 1; attempts[b.id, default: 0] += 1
                    bestPlace[b.id] = min(bestPlace[b.id] ?? 99, o.place)
                    bestHeat[b.id] = max(bestHeat[b.id] ?? 0, o.totalMilli)
                    if o.cleared { XCTAssertLessThanOrEqual(o.place, campaign.clearPlace, "\(name) \(b.id) cleared at place \(o.place)") }
                    if o.firstClear {
                        clearDay[b.id] = day
                        XCTAssertFalse(o.payout.grants.isEmpty, "\(name): \(b.id) first clear paid its prize")
                    }
                }
                while p.coins >= 300, let drops = try? p.openPack("standard", rules: packs) {
                    for case .item(let it) in drops where it.kind == .board && it.board?.cls == p.rideClass { _ = p.equip(it.id) }
                }
                while p.unspentTokens > 0, p.spendToken(on: ["technique", "stoke", "style"][p.unspentTokens % 3], rules: rules) {}
                if midDay < 0 && !p.boards(of: "midlength").isEmpty { midDay = day }
                if gunDay < 0 && !p.boards(of: "gun").isEmpty { gunDay = day }
                try store.save(p)
                let back = try XCTUnwrap(try store.load())
                XCTAssertEqual(back.level, p.level); XCTAssertEqual(back.coins, p.coins); XCTAssertEqual(back.quiver, p.quiver)
                XCTAssertEqual(back.prog, p.prog, "\(name) day \(day): the save round-trips")
                p = back
                day += 1
            }
            let champion = p.isCleared("newport_championship")
            let stopLine = tour.map { b -> String in
                let a = attempts[b.id] ?? 0
                if let d = clearDay[b.id] { return "\(b.eventName) d\(d) (\(a) heats)" }
                if a == 0 { return "\(b.eventName) not reached" }
                return "\(b.eventName) NOT CLEARED after \(a) heats, best place \(bestPlace[b.id]!), best heat \(Double(bestHeat[b.id]!) / 1000)"
            }.joined(separator: "; ")
            print("LAB-TOUR \(name): \(champion ? "CHAMPION on day \(clearDay["newport_championship"]!)" : "stopped at day \(day - 1)") level \(p.level) waves \(waves) heats \(heats) best wave \(Double(bestWave) / 1000) tens \(tens) zero-score waves \(zeroWaves)/\(waves) midlength d\(midDay) gun d\(gunDay) coins \(p.coins) packs \(p.packState.opened) ride reuse \(pools.wrapped)")
            print("LAB-TOUR \(name) stops: \(stopLine)")
        }
        print("LAB-TOUR-END")
    }
}
