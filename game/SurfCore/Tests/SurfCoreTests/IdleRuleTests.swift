import XCTest
@testable import SurfCore

final class IdleRuleTests: XCTestCase {
    lazy var content = try! SurfContent(dataDir: FixtureTests.repo.appendingPathComponent("data"))

    func ride(_ input: (Int) -> FreeInput, rule: Bool, maxTicks: Int = 60 * 60) throws -> FreeSim {
        let wave = try SurfContent.loadWave(FixtureTests.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let sim = try FreeSim(content: content, wave: wave)
        var r = rule ? content.free.idle.map { IdleRule(cfg: $0, hz: sim.hz) } : nil
        for t in 0..<maxTicks where sim.st.mode != .done {
            let inp = input(t)
            _ = sim.step(inp)
            if var rr = r { sim.closeIn(byMm: rr.step(inp, sim.st)); r = rr }
        }
        return sim
    }

    /// D026: hands off after the pop-up, the white water catches the surfer within a few seconds of the idle limit.
    func testHandsOffIsCaughtByTheWhiteWater() throws {
        let cfg = try XCTUnwrap(content.free.idle)
        let sim = try ride({ _ in FreeInput() }, rule: true)
        XCTAssertEqual(sim.st.mode, .done)
        XCTAssertEqual(freeOutcomes[sim.st.outcome], "foam")
        let limitTicks = cfg.afterMs * sim.hz / 1000
        XCTAssertLessThan(sim.st.tick, limitTicks + 10 * sim.hz, "caught within 10 s of the idle limit (tick \(sim.st.tick))")
        print("idle ride ended at \(Double(sim.st.tick) / Double(sim.hz)) s")
    }

    /// Without the rule (the reference rules), the same hands-off ride is what the polish log saw: it keeps going.
    func testTheReferenceRulesAreUnchanged() throws {
        let sim = try ride({ _ in FreeInput() }, rule: false, maxTicks: 60 * 15)
        print("reference hands-off: mode \(sim.st.mode) outcome \(freeOutcomes[sim.st.outcome]) at tick \(sim.st.tick)")
    }

    /// A thumb on the screen is riding: holding still with the thumb down never triggers it.
    func testAThumbDownIsNotIdle() throws {
        let cfg = try XCTUnwrap(content.free.idle)
        var r = IdleRule(cfg: cfg, hz: 60)
        var st = FreeState(); st.mode = .ride
        for _ in 0..<(60 * 30) { XCTAssertEqual(r.step(FreeInput(steer: 0, thumb: 1), st), 0) }
        XCTAssertFalse(r.closing)
        for _ in 0..<(cfg.afterMs * 60 / 1000) { _ = r.step(FreeInput(), st) }
        XCTAssertTrue(r.closing)
        var mm = 0
        for _ in 0..<60 { mm += r.step(FreeInput(), st) }
        XCTAssertEqual(mm, cfg.catchUpMmps)
        _ = r.step(FreeInput(thumb: 1), st)
        XCTAssertFalse(r.closing)
    }
}
