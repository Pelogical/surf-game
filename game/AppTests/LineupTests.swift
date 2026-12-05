// The lineup: waves keep coming, a few strokes catch a normal wave, a miss is a 3 s paddle back out.
import XCTest
@testable import SurfExe

final class LineupTests: XCTestCase {
    private var config: LineupConfig { (try! GameContent(bundle: .main)).lineup }

    /// Runs `seconds` of 60 Hz frames, returning the events.
    @discardableResult
    private func run(_ l: inout Lineup, _ seconds: Double) -> [Lineup.Event] {
        var out: [Lineup.Event] = []
        for _ in 0..<Int((seconds * 60).rounded()) { let e = l.advance(1.0 / 60); if e != .none { out.append(e) } }
        return out
    }

    private func catchable(_ l: inout Lineup) { while !l.inWindow { run(&l, 1.0 / 60) } }

    func testTheDataLoadsFourNewportWavesOfFairlyConsistentSize() throws {
        let c = try GameContent(bundle: .main)
        XCTAssertEqual(c.lineupWaves.map { $0.id }, ["newport_rep_01", "newport-s1001", "newport-s1003", "newport-s1002"])
        let heights = c.lineupWaves.map { $0.wave.heightMm }
        XCTAssertLessThanOrEqual(heights.max()! - heights.min()!, 500, "no rare big wave: within half a metre")
        XCTAssertEqual(c.lineup.missPaddleOutMs, 3000)
        // The wave caught is the wave ridden: same record.
        XCTAssertEqual(c.riding(lineupWave: 1).waveId, "newport-s1001")
        XCTAssertEqual(c.riding(lineupWave: 1).sections.count, c.lineupWaves[1].sections.count)
    }

    func testBiggerWavesTakeMoreStrokesButANormalOneOnlyAFew() {
        let c = config
        XCTAssertEqual(c.tapsNeeded(heightMm: 1000), 3)
        XCTAssertEqual(c.tapsNeeded(heightMm: 1400), 4)
        XCTAssertEqual(c.tapsNeeded(heightMm: 1500), 4)
        XCTAssertEqual(c.tapsNeeded(heightMm: 2500), 6)
    }

    func testTurnPaddleHoldCatchesTheWave() {
        var l = Lineup(config: config, heightsMm: [1400, 1500, 1000, 1500])
        XCTAssertEqual(l.phase, .seated)
        l.touchDown()
        XCTAssertEqual(l.power, 0, "seated, a touch is not a stroke")
        l.turn()
        XCTAssertEqual(l.phase, .turning)
        XCTAssertEqual(l.target, 0)
        run(&l, Double(config.turnMs) / 1000 + 0.05)
        XCTAssertEqual(l.phase, .paddling)
        catchable(&l)
        // Four quick strokes for a 1.4 m wave.
        for _ in 0..<4 { l.touchDown(); l.touchUp(); run(&l, 0.1) }
        XCTAssertEqual(l.needed, 4)
        // Power has faded a little since the first stroke; one more covers it.
        if !l.ready { l.touchDown(); l.touchUp(); run(&l, 1.0 / 60) }
        XCTAssertTrue(l.ready)
        l.touchDown()
        let events = run(&l, Double(config.holdMs) / 1000 + 0.05)
        XCTAssertEqual(events.last, .caught(wave: 0))
        XCTAssertEqual(l.phase, .popping)
    }

    func testAQuickTapNeverPopsUp() {
        var l = Lineup(config: config, heightsMm: [1000])
        l.turn()
        run(&l, 1)
        catchable(&l)
        for _ in 0..<6 { l.touchDown(); run(&l, 0.05); l.touchUp(); run(&l, 0.05) }
        XCTAssertTrue(l.ready)
        XCTAssertEqual(l.phase, .paddling, "taps shorter than the hold do not pop up")
    }

    func testAMissedWaveIsAThreeSecondPaddleOutThenTheSeatedView() {
        var l = Lineup(config: config, heightsMm: [1400])
        l.turn()
        let missed = run(&l, Double(config.firstArrivalMs + config.catchLateMs) / 1000 + 0.2)
        XCTAssertEqual(missed, [.missed])
        XCTAssertEqual(l.phase, .paddleOut)
        // 3 s from the miss, not from the run above.
        run(&l, 2.9 - l.inPhase)
        XCTAssertEqual(l.phase, .paddleOut)
        XCTAssertEqual(run(&l, 0.2), [.backInLineup])
        XCTAssertEqual(l.phase, .seated)
        XCTAssertNil(l.target)
    }

    func testNoClockAndNoWaveLimit() {
        var l = Lineup(config: config, heightsMm: [1400, 1500])
        run(&l, 600)
        XCTAssertEqual(l.phase, .seated)
        XCTAssertFalse(l.visible.isEmpty, "ten minutes in, waves are still coming")
        XCTAssertGreaterThan(l.next, 60)
        XCTAssertEqual(l.height(l.next), [1400, 1500][l.next % 2])
        // And a late wave is as catchable as the first (turning with time to get there).
        while l.arrival(l.next) - l.clock < 4 { run(&l, 0.1) }
        l.turn()
        run(&l, 1)
        catchable(&l)
        for _ in 0..<6 { l.touchDown(); l.touchUp(); run(&l, 0.05) }
        l.touchDown()
        XCTAssertTrue(run(&l, 0.4).contains { if case .caught = $0 { return true }; return false })
    }

    func testTheLineupDrawingsFollowThePhases() throws {
        let look = try GameContent(bundle: .main).presentation.rider
        let s = try RiderSprites(directory: Bundle.main.resourceURL!, variant: look.variant, ramps: look.ramps)
        var pose = LineupPose(moves: s.manifest.moves, timingMs: look.timingMs)
        var l = Lineup(config: config, heightsMm: [1400])
        var seen = Set<String>()
        for _ in 0..<120 { _ = l.advance(1.0 / 60); seen.insert(pose.update(l, dt: 1.0 / 60).column) }
        XCTAssertEqual(seen, ["sit", "sit__breathe"])
        l.turn()
        XCTAssertEqual(pose.update(l, dt: 0).move, "lineup_turn")
        run(&l, 1)
        seen = []
        for _ in 0..<120 { l.touchDown(); l.touchUp(); _ = l.advance(1.0 / 60); seen.insert(pose.update(l, dt: 1.0 / 60).column) }
        XCTAssertEqual(seen, ["paddle_a", "paddle_a__paddle_b", "paddle_b", "paddle_b__paddle_a"])
        var miss = Lineup(config: config, heightsMm: [1400])
        miss.turn()
        run(&miss, 8)
        XCTAssertEqual(miss.phase, .paddleOut)
        XCTAssertEqual(pose.update(miss, dt: 0).move, "lineup_paddle_out")
        for c in s.manifest.moves.filter({ $0.key.hasPrefix("lineup") }).flatMap({ $0.value.frames }) {
            XCTAssertTrue(s.manifest.provisional?["BS"]?.contains(c) ?? false, "\(c) is marked provisional")
        }
    }
}
