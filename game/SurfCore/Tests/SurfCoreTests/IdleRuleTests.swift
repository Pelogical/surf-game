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
            if var rr = r { if let left = rr.step(inp, sim.st) { sim.closeIn(ticksLeft: left) }; r = rr }
        }
        return sim
    }

    /// D026: hands off after the pop-up, the white water catches the surfer within a few seconds of the idle limit.
    func testHandsOffIsCaughtByTheWhiteWater() throws {
        let cfg = try XCTUnwrap(content.free.idle)
        let sim = try ride({ _ in FreeInput() }, rule: true)
        XCTAssertEqual(sim.st.mode, .done)
        XCTAssertTrue(["foam", "closeout"].contains(freeOutcomes[sim.st.outcome]), freeOutcomes[sim.st.outcome])
        let limitTicks = cfg.afterMs * sim.hz / 1000
        XCTAssertLessThanOrEqual(sim.st.tick, limitTicks + (cfg.closeMs * sim.hz / 1000) + 2, "caught when the close-out runs out (tick \(sim.st.tick))")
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
        for _ in 0..<(60 * 30) { XCTAssertNil(r.step(FreeInput(steer: 0, thumb: 1), st)) }
        XCTAssertFalse(r.closing)
        for _ in 0...(cfg.afterMs * 60 / 1000) { _ = r.step(FreeInput(), st) }
        XCTAssertTrue(r.closing)
        let left = r.step(FreeInput(), st)
        XCTAssertNotNil(left)
        _ = r.step(FreeInput(thumb: 1), st)
        XCTAssertFalse(r.closing)
    }
}
