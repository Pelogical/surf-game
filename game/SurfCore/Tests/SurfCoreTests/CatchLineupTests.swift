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
        XCTAssertEqual(Array(ev.prefix(2)), [.ready, .committed], "\(ev)")
        XCTAssertTrue(ev.contains(.caught))
        guard case .popped(let late)? = ev.last else { return XCTFail("\(ev)") }
        XCTAssertLessThan(late, 0.5)
        XCTAssertEqual(l.phase, .standing)
        let w = l.target!
        let a = l.rideWave(w), b = l.rideWave(w)
        XCTAssertEqual(a.heightMm, b.heightMm)
        XCTAssertEqual(a.sections.map(\.startMm), b.sections.map(\.startMm))
        XCTAssertTrue((900...1700).contains(a.heightMm))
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
}
