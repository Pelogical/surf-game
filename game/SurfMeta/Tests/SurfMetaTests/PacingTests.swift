// Pacing gates: the real rules, run day by day for three player types, must land near the simulated curve the owner
// accepted on 2026-12-08 (progression_proposal_v2.json: level 25 around day 139 casual, 72 regular, 38 core; level 5
// in the first session; about 36 hours of play to the cap). Mechanical validation only, not proof of feel.
import XCTest
import Foundation
@testable import SurfMeta

final class PacingTests: XCTestCase {
    static var sim: PacingSim = {
        let data = ProfileTests.repo.appendingPathComponent("data")
        let rules = try! ProgressionRules.load(data.appendingPathComponent("progression.json"))
        let career = try! CareerRules.load(campaign: data.appendingPathComponent("campaign.json"),
                                           contests: data.appendingPathComponent("contests.json"))
        return PacingSim(rules: rules, career: career)
    }()

    func testRegularPlayerPacing() {
        let r = Self.sim.run(.regular, days: 120)
        XCTAssertLessThanOrEqual(r.firstDayAtLevel[5] ?? 99, 2, "level 5 in the first two sessions")
        XCTAssertLessThanOrEqual(r.firstDayAtLevel[10] ?? 99, 8, "level 10 in about a week")
        XCTAssertTrue((60...90).contains(r.firstDayAtLevel[25] ?? 0), "level 25 around day 72, got \(String(describing: r.firstDayAtLevel[25]))")
        XCTAssertTrue((30.0...45.0).contains((r.minutesToCap ?? 0) / 60), "about 36 hours to the cap")
        XCTAssertNotNil(r.clearDay["mavericks"], "the whole tour can be finished")
        XCTAssertLessThanOrEqual(r.longestGap(from: 0, to: 30), 25, "something new every 25 minutes at the start")
        XCTAssertLessThanOrEqual(r.longestGap(from: 0, to: 40 + 6 * 30), 45, "and through week 1")
    }

    /// Launch scope (Newport Tour, 2026-12-10): only the playable stops, following Continue Career. Something new
    /// every 25 minutes at the start, 30 through week 1, and no longer dry stretches before the cap than PR 15 accepted.
    func testLaunchScopePacing() {
        var sim = Self.sim; sim.playableOnly = true
        let r = sim.run(.regular, days: 120)
        XCTAssertLessThanOrEqual(r.firstDayAtLevel[5] ?? 99, 2)
        XCTAssertTrue((60...90).contains(r.firstDayAtLevel[25] ?? 0), "level 25 around day 72, got \(String(describing: r.firstDayAtLevel[25]))")
        XCTAssertNotNil(r.clearDay["newport_championship"], "the Newport Tour can be finished")
        XCTAssertLessThanOrEqual(r.longestGap(from: 0, to: 30), 25)
        XCTAssertLessThanOrEqual(r.longestGap(from: 0, to: 40 + 6 * 30), 30, "week 1")
        // Before the cap: about the late-game band accepted with PR 15 (90-107 min between major rewards); 5 seeds give
        // 94-114 min (2026-12-11), so the gate is 120.
        // One seed's longest gap moves with any data change, so gate the median over 5 seeds.
        let gaps = (1...5).map { (seed: UInt64) -> Double in
            let x = sim.run(.regular, days: 120, seed: seed); return x.longestGap(from: 0, to: x.minutesToCap ?? 0)
        }.sorted()
        XCTAssertLessThanOrEqual(gaps[2], 120, "no long dry stretch before the cap: \(gaps.map { Int($0) })")
    }

    func testCasualAndCorePacing() {
        let casual = Self.sim.run(.casual, days: 200)
        XCTAssertTrue((120...180).contains(casual.firstDayAtLevel[25] ?? 0), "casual: about 5 months, got \(String(describing: casual.firstDayAtLevel[25]))")
        let core = Self.sim.run(.core, days: 60)
        XCTAssertTrue((30...48).contains(core.firstDayAtLevel[25] ?? 0), "core: about 38 days, got \(String(describing: core.firstDayAtLevel[25]))")
    }

    func testContestOddsAreWelcomingEarlyAndHarderLater() {
        var tries = [Int: (Int, Int)]()
        for seed in 1...12 {
            for (t, f) in Self.sim.run(.regular, days: 90, seed: UInt64(seed)).firstAttemptClears {
                let o = tries[t] ?? (0, 0); tries[t] = (o.0 + f.tries, o.1 + f.cleared)
            }
        }
        func rate(_ t: Int) -> Double { Double(tries[t]?.1 ?? 0) / Double(max(1, tries[t]?.0 ?? 0)) }
        XCTAssertGreaterThanOrEqual(rate(1), 0.6, "tier 1 first tries mostly clear")
        XCTAssertLessThan(rate(3), rate(1), "reef contests are harder than the beginner ones")
        for t in 2...4 { XCTAssertTrue((0.3...0.9).contains(rate(t)), "tier \(t) first-try clear rate \(rate(t))") }
    }
}
