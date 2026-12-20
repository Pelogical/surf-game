// The arcade run (owner direction 2026-12-20): 60-second timer, x1-x5 combo multiplier, repeat penalty, wipeouts, the
// seeded goal draw, each goal kind, star unlocks, event order, replay determinism and the shipped data file.
import XCTest
@testable import SurfFrontEnd

final class ArcadeTests: XCTestCase {
    typealias Goal = ArcadeConfig.Goal
    let cfg = ArcadeConfig.standard

    private func goal(_ id: String, _ kind: Goal.Kind, _ target: Int, family: String? = nil) -> Goal {
        Goal(id: id, kind: kind, target: target, family: family, text: id.uppercased())
    }

    private func pts(_ e: [ArcadeEvent]) -> [Int] {
        e.compactMap { (x: ArcadeEvent) -> Int? in
            if case .points(let p, multiplier: _, trick: _, combo: _) = x { return p }
            return nil
        }
    }

    // MARK: Timer

    func testTheRunEndsAtExactlyRunSeconds() {
        var r = ArcadeRun(goals: [])
        XCTAssertEqual(cfg.runMs, 60_000)
        XCTAssertEqual(r.timeLeftMs(atMs: 0), 60_000)
        XCTAssertEqual(r.advance(toMs: 59_999), [])
        XCTAssertFalse(r.isOver)
        XCTAssertEqual(r.timeLeftMs(atMs: 59_999), 1)
        XCTAssertEqual(r.advance(toMs: 60_000), [.runOver(finalScore: 0)])
        XCTAssertTrue(r.isOver)
        XCTAssertEqual(r.timeLeftMs(atMs: 60_000), 0)
        XCTAssertEqual(r.advance(toMs: 61_000), [], "runOver is reported once")
        XCTAssertEqual(r.landed(trick: "snap", pointsMilli: 900, atMs: 61_000), [], "nothing scores after the run")
        XCTAssertEqual(r.finalScore, 0)

        var late = ArcadeRun(goals: [])
        late.landed(trick: "snap", pointsMilli: 900, atMs: 59_999)
        XCTAssertEqual(late.landed(trick: "cutback", pointsMilli: 800, atMs: 60_000), [.runOver(finalScore: 90)],
                       "a move at exactly 60 s is too late")
        XCTAssertEqual(late.finalScore, 90)
    }

    func testTimeNeverRunsBackwards() {
        var r = ArcadeRun(goals: [])
        r.advance(toMs: 5_000)
        r.landed(trick: "snap", pointsMilli: 900, atMs: 3_000)
        XCTAssertEqual(r.nowMs, 5_000)
        XCTAssertEqual(r.lastMoveMs, 5_000, "an out-of-order input counts at the latest time")
    }

    // MARK: Combo multiplier

    func testTheMultiplierStepsAtItsThresholdsAndCapsAtX5() {
        var r = ArcadeRun(goals: [])
        var mults: [Int] = [], ups: [Int] = []
        for i in 1...12 {
            let e = r.landed(trick: "t\(i)", pointsMilli: 1_000, atMs: i * 1_000)
            for x in e {
                if case .points(_, multiplier: let m, trick: _, combo: let c) = x { mults.append(m); XCTAssertEqual(c, i) }
                if case .multiplierUp(let m) = x { ups.append(m) }
            }
        }
        XCTAssertEqual(mults, [1, 2, 2, 3, 3, 3, 4, 4, 4, 4, 5, 5], "steps at 2, 4, 7, 11 moves; the move that reaches one plays at it")
        XCTAssertEqual(ups, [2, 3, 4, 5])
        XCTAssertEqual(r.multiplier, 5)
        XCTAssertEqual(r.bestMultiplier, 5)
        XCTAssertEqual(r.score, 100 * mults.reduce(0, +), "1000 milli = 100 points at x1")
        XCTAssertEqual(cfg.multiplier(forComboMoves: 100), 5)
        XCTAssertEqual(cfg.maxMultiplier, 5)
    }

    func testAWipeoutResetsTheComboAndCostsTime() {
        var r = ArcadeRun(goals: [])
        for i in 1...3 { r.landed(trick: "t\(i)", pointsMilli: 1_000, atMs: i * 1_000) }
        XCTAssertEqual(r.multiplier, 2)
        XCTAssertEqual(r.wipeout(atMs: 4_000), [.comboDropped(.wipeout, moves: 3)])
        XCTAssertEqual(r.multiplier, 1)
        XCTAssertEqual(r.comboMoves, 0)
        XCTAssertEqual(r.comboMeter(atMs: 4_000), 0)
        XCTAssertEqual(r.timeLeftMs(atMs: 4_000), 60_000 - 3_000 - 4_000)
        XCTAssertEqual(r.landed(trick: "t1", pointsMilli: 1_000, atMs: 5_000), [.points(100, multiplier: 1, trick: "t1", combo: 1)],
                       "a fresh combo; the same trick as before the wipeout is not a repeat")
        XCTAssertEqual(r.wipeout(atMs: 8_000), [.comboDropped(.wipeout, moves: 1)])
        XCTAssertEqual(r.wipeout(atMs: 9_500), [], "no combo to drop")
        XCTAssertEqual(r.wipeouts, 3)
        // Three wipeouts: the run ends 9 s early.
        XCTAssertEqual(r.advance(toMs: 50_999), [])
        XCTAssertEqual(r.advance(toMs: 51_000), [.runOver(finalScore: r.score)])
    }

    func testAWipeoutThatUsesUpTheClockEndsTheRun() {
        var r = ArcadeRun(goals: [])
        r.landed(trick: "snap", pointsMilli: 900, atMs: 58_000)
        XCTAssertEqual(r.wipeout(atMs: 58_000), [.comboDropped(.wipeout, moves: 1), .runOver(finalScore: 90)])
        XCTAssertTrue(r.isOver)
    }

    func testTheComboDropsAfterASlowStretch() {
        var r = ArcadeRun(goals: [])
        r.landed(trick: "snap", pointsMilli: 900, atMs: 1_000)
        XCTAssertEqual(r.comboMeter(atMs: 1_000), 1)
        XCTAssertEqual(r.comboMeter(atMs: 2_750), 0.5, accuracy: 1e-9)
        XCTAssertEqual(r.advance(toMs: 4_499), [])
        XCTAssertGreaterThan(r.comboMeter(atMs: 4_499), 0)
        XCTAssertEqual(r.advance(toMs: 4_500), [.comboDropped(.timeout, moves: 1)])
        XCTAssertEqual(r.comboMeter(atMs: 4_500), 0)

        // A move at the very moment the combo runs out starts a new combo (the drop happens first).
        var s = ArcadeRun(goals: [])
        s.landed(trick: "snap", pointsMilli: 900, atMs: 1_000)
        s.landed(trick: "cutback", pointsMilli: 800, atMs: 2_000)
        XCTAssertEqual(s.landed(trick: "floater", pointsMilli: 250, atMs: 5_500),
                       [.comboDropped(.timeout, moves: 2), .points(25, multiplier: 1, trick: "floater", combo: 1)])
        // Moves inside the window keep it going however long the combo runs.
        var t = ArcadeRun(goals: [])
        for i in 0..<10 { t.landed(trick: "t\(i % 3)", pointsMilli: 500, atMs: 1_000 + i * 3_400) }
        XCTAssertEqual(t.comboMoves, 10)
    }

    func testBackToBackRepeatsPayLessAndDoNotBuildTheCombo() {
        var r = ArcadeRun(goals: [])
        XCTAssertEqual(pts(r.landed(trick: "snap", pointsMilli: 900, atMs: 1_000)), [90])
        XCTAssertEqual(r.landed(trick: "snap", pointsMilli: 900, atMs: 2_000), [.points(45, multiplier: 1, trick: "snap", combo: 1)],
                       "half for the first repeat, and the combo does not grow")
        XCTAssertEqual(pts(r.landed(trick: "snap", pointsMilli: 900, atMs: 3_000)), [22], "a quarter after that (rounded down)")
        XCTAssertEqual(pts(r.landed(trick: "snap", pointsMilli: 900, atMs: 4_000)), [22], "holds at the last factor")
        XCTAssertEqual(r.comboMoves, 1)
        XCTAssertEqual(r.comboMeter(atMs: 4_000), 1, "a repeat still keeps the combo alive")
        XCTAssertEqual(r.landed(trick: "cutback", pointsMilli: 800, atMs: 5_000),
                       [.multiplierUp(2), .points(160, multiplier: 2, trick: "cutback", combo: 2)])
        XCTAssertEqual(pts(r.landed(trick: "snap", pointsMilli: 900, atMs: 6_000)), [180], "not back to back: full points again")
        XCTAssertEqual(pts(r.landed(trick: "carve", pointsMilli: 0, atMs: 7_000)), [15], "every move pops at least minMovePoints (5, here at x3)")
    }

    // MARK: Goals

    func testTheGoalDrawIsSeededAndNeverRepeatsAKind() {
        let a = ArcadeGoals.draw(seed: 42, config: cfg), b = ArcadeGoals.draw(seed: 42, config: cfg)
        XCTAssertEqual(a, b, "same seed, same goals")
        XCTAssertEqual(ArcadeRun(seed: 42).goals, a)
        var sets = Set<[String]>()
        for seed in UInt64(0)..<300 {
            let g = ArcadeGoals.draw(seed: seed, config: cfg)
            XCTAssertEqual(g.count, 3)
            XCTAssertEqual(Set(g.map(\.kind)).count, 3, "seed \(seed): three different kinds")
            XCTAssertTrue(g.allSatisfy { ($0.minStars ?? 0) == 0 }, "a new player only gets starter goals")
            sets.insert(g.map(\.id))
        }
        XCTAssertGreaterThan(sets.count, 10, "seeds vary the goals")
        let veteran = (UInt64(0)..<300).flatMap { ArcadeGoals.draw(seed: $0, config: cfg, totalStars: 99) }
        XCTAssertTrue(veteran.contains { ($0.minStars ?? 0) > 0 }, "stars open harder goals")
    }

    func testGoalsAlreadyDoneAreSkippedWhileEnoughKindsRemain() {
        let first = ArcadeGoals.draw(seed: 7, config: cfg, totalStars: 99)
        let again = ArcadeGoals.draw(seed: 7, config: cfg, totalStars: 99, done: Set(first.map(\.id)))
        XCTAssertTrue(Set(again.map(\.id)).isDisjoint(with: first.map(\.id)))
        XCTAssertEqual(Set(again.map(\.kind)).count, 3)
        // Everything done: the pool comes back rather than leaving the run with fewer goals.
        let all = ArcadeGoals.draw(seed: 7, config: cfg, done: Set(cfg.goals.map(\.id)))
        XCTAssertEqual(all.count, 3)
    }

    func testScoreAndMultiplierGoalsCompleteOnTheMoveThatReachesThem() {
        var r = ArcadeRun(goals: [goal("s", .score, 300), goal("m", .multiplier, 3)])
        XCTAssertFalse(r.landed(trick: "a", pointsMilli: 1_000, atMs: 1_000).contains(.goalDone("s")))
        XCTAssertEqual(r.landed(trick: "b", pointsMilli: 1_000, atMs: 2_000).last, .goalDone("s"), "100 + 200 = 300")
        XCTAssertFalse(r.landed(trick: "c", pointsMilli: 1_000, atMs: 3_000).contains(.goalDone("m")))
        XCTAssertEqual(r.landed(trick: "d", pointsMilli: 1_000, atMs: 4_000).last, .goalDone("m"))
        XCTAssertEqual(r.completedGoals, ["s", "m"])
        XCTAssertEqual(r.starsEarned, 2)
    }

    func testVarietyCountsDifferentMovesInOneCombo() {
        var r = ArcadeRun(goals: [goal("v", .variety, 3)])
        r.landed(trick: "a", pointsMilli: 500, atMs: 1_000)
        r.landed(trick: "b", pointsMilli: 500, atMs: 2_000)
        r.advance(toMs: 9_000)                      // combo dropped
        r.landed(trick: "c", pointsMilli: 500, atMs: 9_000)
        r.landed(trick: "c", pointsMilli: 500, atMs: 10_000)
        XCTAssertEqual(r.goalStatus.first?.current, 2, "different moves only count within one combo")
        r.landed(trick: "a", pointsMilli: 500, atMs: 11_000)
        XCTAssertEqual(r.landed(trick: "b", pointsMilli: 500, atMs: 12_000).last, .goalDone("v"))
        XCTAssertEqual(r.goalStatus.first?.done, true)
        XCTAssertEqual(r.goalStatus.first?.progress, 1)
    }

    func testFamilyGoalsCountTheRulesTrickNames() {
        var r = ArcadeRun(goals: [goal("air", .family, 2, family: "air"), goal("snaps", .family, 2, family: "snap")])
        r.landed(trick: "pop", pointsMilli: 600, atMs: 1_000)
        r.landed(trick: "check turn", pointsMilli: 300, atMs: 2_000)
        XCTAssertEqual(r.completedGoals, [])
        XCTAssertEqual(r.landed(trick: "big spin", pointsMilli: 3_200, atMs: 3_000).last, .goalDone("air"))
        XCTAssertEqual(r.landed(trick: "big hack", pointsMilli: 1_800, atMs: 4_000).last, .goalDone("snaps"))
        XCTAssertEqual(cfg.family(of: "power roundhouse"), "cutback")
        XCTAssertEqual(cfg.family(of: "kickflip"), "kickflip", "unknown names are their own family")
        XCTAssertEqual(cfg.family(of: ArcadeConfig.barrelTrick), "barrel")
    }

    func testBarrelGoalsAndBarrelScoring() {
        var r = ArcadeRun(goals: [goal("b", .barrel, 1_500)])
        XCTAssertEqual(r.barrel(heldMs: 1_499, atMs: 2_000), [.multiplierUp(2), .points(2 * (150 + 149), multiplier: 2, trick: "barrel", combo: 2)],
                       "a barrel is a big combo move: it counts as two")
        XCTAssertEqual(r.barrel(heldMs: 1_500, atMs: 4_000).last, .goalDone("b"))
        XCTAssertEqual(r.longestBarrelMs, 1_500)
        XCTAssertEqual(r.comboMoves, 4)
    }

    func testCleanGoalsNeedMovesWithoutAWipeoutButSurviveASlowStretch() {
        var r = ArcadeRun(goals: [goal("c", .clean, 4)])
        for i in 1...3 { r.landed(trick: "t\(i)", pointsMilli: 500, atMs: i * 1_000) }
        r.wipeout(atMs: 4_000)
        for i in 1...3 { r.landed(trick: "t\(i)", pointsMilli: 500, atMs: 4_000 + i * 1_000) }
        XCTAssertEqual(r.completedGoals, [])
        XCTAssertEqual(r.goalStatus.first?.current, 3)
        r.advance(toMs: 20_000)                     // the combo times out; the clean streak does not
        XCTAssertEqual(r.landed(trick: "t4", pointsMilli: 500, atMs: 20_000).last, .goalDone("c"))
    }

    // MARK: Stars and unlocks

    func testStarsUnlockBoards() {
        XCTAssertEqual(cfg.unlockedBoards(stars: 0), ["shortboard"])
        XCTAssertEqual(cfg.unlockedBoards(stars: 2), ["shortboard"])
        XCTAssertEqual(cfg.unlockedBoards(stars: 3), ["shortboard", "fish"])
        XCTAssertEqual(cfg.unlockedBoards(stars: 99), ["shortboard", "fish", "longboard", "midlength", "gun"])
        XCTAssertEqual(cfg.nextUnlock(stars: 0), ArcadeConfig.Unlock(board: "fish", stars: 3))
        XCTAssertEqual(cfg.nextUnlock(stars: 7), ArcadeConfig.Unlock(board: "midlength", stars: 12))
        XCTAssertNil(cfg.nextUnlock(stars: 18))
    }

    // MARK: Events and determinism

    func testEventsComeInAFixedOrder() {
        // One move: multiplier first, then its points, then goals in the run's goal order.
        var r = ArcadeRun(goals: [goal("m", .multiplier, 2), goal("v", .variety, 2), goal("s", .score, 5_000)])
        r.landed(trick: "a", pointsMilli: 1_000, atMs: 1_000)
        XCTAssertEqual(r.landed(trick: "b", pointsMilli: 1_000, atMs: 2_000),
                       [.multiplierUp(2), .points(200, multiplier: 2, trick: "b", combo: 2), .goalDone("m"), .goalDone("v")])
        // One clock step across a combo drop and the end of the run.
        var d = ArcadeRun(goals: [])
        d.landed(trick: "a", pointsMilli: 1_000, atMs: 56_000)
        XCTAssertEqual(d.advance(toMs: 60_000), [.comboDropped(.timeout, moves: 1), .runOver(finalScore: 100)])
        // The run ends before the combo would have dropped: no drop.
        var e = ArcadeRun(goals: [])
        e.landed(trick: "a", pointsMilli: 1_000, atMs: 58_000)
        XCTAssertEqual(e.advance(toMs: 70_000), [.runOver(finalScore: 100)])
    }

    func testTheSameInputsReplayTheSameRun() {
        func play() -> (ArcadeRun, [ArcadeEvent]) {
            var r = ArcadeRun(seed: 2026_12_20, totalStars: 5)
            var log: [ArcadeEvent] = []
            let tricks = ["snap", "cutback", "pop", "snap", "snap", "floater", "carve", "big hack", "air", "roundhouse"]
            var t = 500
            for (i, name) in tricks.enumerated() {
                t += 700 + (i * 937) % 2_900
                log += r.landed(trick: name, pointsMilli: 300 + (i * 271) % 1_500, atMs: t)
                if i == 4 { log += r.barrel(heldMs: 2_100, atMs: t + 400) }
                if i == 6 { log += r.wipeout(atMs: t + 200) }
            }
            log += r.advance(toMs: 90_000)
            return (r, log)
        }
        let (a, la) = play(), (b, lb) = play()
        XCTAssertEqual(a, b)
        XCTAssertEqual(la, lb)
        XCTAssertTrue(a.isOver)
        XCTAssertEqual(la.last, .runOver(finalScore: a.finalScore))
        XCTAssertEqual(a.finalScore, pts(la).reduce(0, +), "the score is exactly the points the pop-ups showed")
    }

    func testReadingTheRunNeverChangesIt() {
        var r = ArcadeRun(seed: 1)
        r.landed(trick: "snap", pointsMilli: 900, atMs: 1_000)
        let before = r
        _ = r.comboMeter(atMs: 3_000); _ = r.timeLeftMs(atMs: 50_000); _ = r.goalStatus
        XCTAssertEqual(r, before)
    }

    // MARK: Data

    func testTheBundledFileMatchesTheBuiltInStandardAndIsSane() throws {
        let data = try Data(contentsOf: ScopeTests.repo.appendingPathComponent("data/arcade.json"))
        let c = try JSONDecoder().decode(ArcadeConfig.self, from: data)
        XCTAssertEqual(c, .standard, "data/arcade.json and ArcadeConfig.standard agree")
        XCTAssertEqual(ArcadeConfig.load(data), c)
        XCTAssertEqual(ArcadeConfig.load(nil), .standard)
        XCTAssertEqual(ArcadeConfig.load(Data("{".utf8)), .standard)

        XCTAssertEqual(c.runSeconds, 60)
        XCTAssertEqual(c.maxMultiplier, 5)
        XCTAssertEqual(c.multiplierAt, c.multiplierAt.sorted())
        XCTAssertLessThan(c.wipeoutCostMs, c.comboTimeoutMs * 2, "a wipeout costs a few seconds, not the run")
        XCTAssertGreaterThan(c.comboTimeoutMs, 1_000)
        XCTAssertEqual(c.repeatPermille.first, 1000)
        XCTAssertEqual(Set(c.goals.map(\.id)).count, c.goals.count, "goal ids are unique")
        XCTAssertEqual(Set(c.goals.map(\.kind)), Set(ArcadeConfig.Goal.Kind.allCases), "every kind is in the pool")
        XCTAssertTrue(c.goals.filter { $0.kind == .multiplier }.allSatisfy { $0.target <= c.maxMultiplier })
        XCTAssertEqual(c.unlocks.first?.stars, 0)
        let text = String(decoding: data, as: UTF8.self).lowercased()
        XCTAssertFalse(text.contains("trestles"), "owner 2026-12-20: no spot name in the arcade data")
    }
}
