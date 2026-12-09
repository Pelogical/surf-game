// The Free Surf lineup on the catch rules: commit, paddle, hold, ride the same record; misses pass; sets come back.
import XCTest
import Foundation
@testable import SurfCore

final class CatchLineupTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var cfg: WaveCatchConfig = try! WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))
    lazy var place: LineupBreak = {
        let content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let b = try! WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        let c = cfg.breaks!["newport"]!
        return LineupBreak(id: "newport", kind: c.kind, swellFt: Double(c.swellFtPermille) / 1000, ride: b.generator, sectionTypes: content.sectionTypes)
    }()

    /// A player who waits for the ready cue, taps at `hz`, and holds `holdAfterCatchMs` after the catch.
    func play(_ l: inout CatchLineup, hz: Double = 4, holdAfterCatchMs: Int = 150, maxTicks: Int = 60 * 30) -> [CatchLineup.Event] {
        var events: [CatchLineup.Event] = []
        var nextTap = 0, caughtAt: Int? = nil
        for t in 0..<maxTicks {
            let e = l.step()
            if e != .none { events.append(e) }
            if e == .ready { l.tap(); nextTap = t + Int(60 / hz) }
            if l.phase == .attempt, caughtAt == nil, t >= nextTap { l.tap(); nextTap = t + Int(60 / hz) }
            if e == .caught { caughtAt = t }
            if let c = caughtAt, l.phase == .attempt, (t - c) * 1000 / 60 >= holdAfterCatchMs { l.holdDown() }
            if case .popped = e { return events }
            if [.missed, .early, .overTheFalls].contains(e) { caughtAt = nil }
        }
        return events
    }

    func testCommitPaddlePopRidesTheSameRecord() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 11)
        let ev = play(&l)
        XCTAssertEqual(ev.first, .ready, "\(ev)")
        XCTAssertTrue(ev.contains(.caught))
        guard case .popped(let late)? = ev.last else { return XCTFail("\(ev)") }
        XCTAssertLessThan(late, 0.5)
        XCTAssertEqual(l.phase, .standing)
        let w = l.target!
        let a = l.rideWave(w), b = l.rideWave(w)
        XCTAssertEqual(a.heightMm, b.heightMm)
        XCTAssertEqual(a.sections.map(\.startMm), b.sections.map(\.startMm))
        XCTAssertTrue((1200...3700).contains(a.heightMm), "Newport ride heights (data/breaks.json)")
        XCTAssertEqual(a.sections.last?.type, "closeout")
        XCTAssertEqual(a.lengthMm, a.sections.last!.startMm + a.sections.last!.lengthMm)
        // Commit to standing in the spec's 3 to 6 s.
        XCTAssertTrue((2000...6000).contains(l.outcome!.ms), "\(l.outcome!.ms)")
    }

    func testNoPaddlingTheWavePassesAndTheNextComes() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 3)
        var ev: [CatchLineup.Event] = []
        for _ in 0..<(60 * 20) {
            let e = l.step()
            if e == .ready && !ev.contains(.committed) { ev.append(.committed); l.tap() }
            if e != .none { ev.append(e) }
        }
        XCTAssertTrue(ev.contains(.missed), "\(ev)")
        XCTAssertTrue(ev.contains(.back))
        XCTAssertEqual(l.phase, .watching)
    }

    func testArcadeCommitsAndPaddlesByItself() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 5, auto: true)
        var popped = false
        for _ in 0..<(60 * 12) {
            let e = l.step()
            if e == .caught { l.holdDown() }
            if case .popped = e { popped = true; break }
        }
        XCTAssertTrue(popped)
    }

    func testHoldingTooEarlyStandsUpBeforeTheWave() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 11)
        var ev: [CatchLineup.Event] = []
        for _ in 0..<(60 * 15) {
            let e = l.step()
            if e == .ready { l.tap(); l.holdDown() }
            if e != .none { ev.append(e) }
            if e == .early { break }
        }
        XCTAssertTrue(ev.contains(.early), "\(ev)")
    }

    func testAfterARideTheStreakSetWaveComes() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 21)
        _ = play(&l)
        l.rideEnded(wiped: false, setNext: true)
        XCTAssertEqual(l.phase, .watching)
        XCTAssertTrue(l.stream.waves.last!.wave.set)
        let ev = play(&l)
        guard case .popped? = ev.last else { return XCTFail("\(ev)") }
        XCTAssertTrue(l.target!.wave.set)
    }

    func testDeterministic() {
        var a = CatchLineup(cfg: cfg, place: place, seed: 9), b = CatchLineup(cfg: cfg, place: place, seed: 9)
        XCTAssertEqual(play(&a), play(&b))
        XCTAssertEqual(a.outcome, b.outcome)
    }

    /// Over many waves at a steady 4 taps/s, Newport is catchable and its closeouts ride short.
    func testManyWaves() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 1)
        var popped = 0, other = 0, closeouts = 0
        for _ in 0..<60 {
            let ev = play(&l)
            if case .popped? = ev.last {
                popped += 1
                if l.target!.wave.closeout { closeouts += 1; XCTAssertEqual(l.rideWave(l.target!).sections.count, 2) }
                l.rideEnded(wiped: false)
            } else { other += 1; if l.phase != .watching { l.rideEnded(wiped: true) } }
        }
        print("lineup: popped \(popped) other \(other) closeouts \(closeouts)")
        XCTAssertGreaterThan(popped, 45)
    }

    /// Owner 2026-12-09: the takeoff is a cutscene. Each wave is the stream's next, ridden on its own record, and the
    /// sizes land in the owner's targets (small 4-6, standard 6-8, sets 8-12 ft).
    func testCutsceneTakesTheNextWaveEachRide() {
        var l = CatchLineup(cfg: cfg, place: place, seed: 5)
        var seen = Set<Int>(), ordinary: [Double] = [], sets: [Double] = []
        for _ in 0..<400 {
            let w = l.takeNext()
            XCTAssertEqual(l.phase, .standing)
            XCTAssertEqual(l.target, w)
            XCTAssertFalse(seen.contains(w.rideSeed), "a wave is ridden once")
            seen.insert(w.rideSeed)
            let ft = Double(l.rideWave(w).heightMm) / 304.8
            if w.wave.set { sets.append(ft) } else { ordinary.append(ft) }
            l.rideEnded(wiped: false)
            XCTAssertEqual(l.phase, .watching)
        }
        func share(_ a: [Double], _ lo: Double, _ hi: Double) -> Double { Double(a.filter { $0 >= lo && $0 < hi }.count) / Double(max(1, a.count)) }
        print("cutscene sizes: ordinary \(ordinary.count) 4-6 \(share(ordinary, 3.9, 6)) 6-8 \(share(ordinary, 6, 8.1)); sets \(sets.count) 8-10 \(share(sets, 8, 10)) 10-12 \(share(sets, 10, 12.2))")
        XCTAssertGreaterThan(ordinary.min()!, 3.9)
        XCTAssertLessThan(sets.max()!, 12.2)
        XCTAssertGreaterThan(share(ordinary, 6, 8.1), 0.35, "standard waves are 6-8 ft about half the time")
        XCTAssertGreaterThan(share(sets, 8, 12.2), 0.7, "sets are mostly 8-12 ft")
        XCTAssertGreaterThan(Double(sets.count) / 400, 0.15)
    }

    /// Stoke brings extra set waves; rank 0 still gets the stream's own sets.
    func testStokeBringsMoreSets() {
        func setShare(_ rank: Int) -> Double {
            var l = CatchLineup(cfg: cfg, place: place, seed: 8, stoke: rank)
            var n = 0
            for _ in 0..<300 { if l.takeNext().wave.set { n += 1 }; l.rideEnded(wiped: false) }
            return Double(n) / 300
        }
        let r0 = setShare(0), r10 = setShare(10)
        print("sets: stoke 0 \(r0), stoke 10 \(r10)")
        XCTAssertGreaterThan(r0, 0.15)
        XCTAssertGreaterThan(r10, r0 + 0.1)
    }

    /// Wave design: with a plan the ride is composed (same seed and catch record, same wave); without one it is WaveGen's.
    func testRideWaveComposesWithAPlan() throws {
        let D = try WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        var l = CatchLineup(cfg: cfg, place: place, seed: 17)
        var dir = WaveDirector(cfg: D, seed: 17)
        for _ in 0..<12 {
            let w = l.takeNext()
            let plan = dir.plan(isSet: w.wave.set, streakSet: false)
            let a = l.rideWave(w, design: D, plan: plan), b = l.rideWave(w, design: D, plan: plan)
            XCTAssertEqual(a.design?.tier, plan.tier)
            XCTAssertEqual(a.design?.condition, plan.condition)
            XCTAssertEqual(a.lengthMm, b.lengthMm)
            XCTAssertTrue(a.sections.last!.design == "closeout" || a.sections.last!.design == "close_soft")
            XCTAssertNil(l.rideWave(w).design)
            _ = try FreeSim(content: content, wave: a)
            l.rideEnded(wiped: false)
        }
    }
}
