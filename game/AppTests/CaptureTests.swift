// Capture tapes (game/App/Capture): every bundled tape replays to the ride it promises, through the same rules the
// game runs, on the wave the app carries. If the rules change, these fail and the tapes are rebuilt
// (node tools/capture/make-tapes.mjs after the fixtures are regenerated).
import XCTest
import SurfCore
@testable import SurfExe

final class CaptureTests: XCTestCase {
    func testEveryBundledTapeReplaysToItsExpectedRide() throws {
        let content = try GameContent(bundle: .main)
        let names = CaptureTape.bundledNames()
        XCTAssertGreaterThanOrEqual(names.count, 9, "the tapes folder is bundled")
        for name in names {
            let tape = try XCTUnwrap(CaptureTape.bundled(name), name)
            if tape.script != nil || tape.waveRecord != nil {
                // Scenario tapes and founder-report tapes (their own WaveRecord, tools/founder-report) ride whatever the
                // rules do now: they only have to finish. The capture run warns when a report tape no longer rides as reported.
                // Scenario tapes ride whatever the rules do now: they only have to finish on a wave the app carries.
                let c = try XCTUnwrap(content.riding(tape: tape), "\(name): the app carries its wave")
                let sim = try FreeSim(content: c.surf, wave: c.wave, options: tape.options)
                var t = 0
                while sim.st.mode != .done && t < 20_000 { _ = sim.step(tape.input(at: t)); t += 1 }
                XCTAssertEqual(sim.st.mode, .done, "\(name) finishes")
                continue
            }
            XCTAssertEqual(tape.rulesVersion, content.surf.free.rulesVersion, "\(name) was made with other rules")
            let c = try XCTUnwrap(content.riding(tape: tape), "\(name): the app carries its wave")
            let sim = try FreeSim(content: c.surf, wave: c.wave, options: tape.options)
            var t = 0
            while sim.st.mode != .done && t < 20_000 { _ = sim.step(tape.input(at: t)); t += 1 }
            guard let e = tape.expect else {
                XCTAssertNotEqual(tape.pumping, "flow", "\(name): a tape from the recorded rides says how it ends")
                continue                                   // scripted rhythm tapes: SurfCore CaptureTapeRulesTests checks them
            }
            XCTAssertEqual(sim.st.tick, e.ticks, name)
            XCTAssertEqual(sim.outcome, e.outcome, name)
            XCTAssertEqual(sim.st.score, e.scoreMilli, name)
        }
    }

    func testARecordedTapeReplaysTheSameRide() throws {
        // Record a ride the way the scene does (observe each tick's input), write it, read it back, replay it.
        let content = try GameContent(bundle: .main).riding(practice: "newport_rep.json")
        let a = try FreeSim(content: content.surf, wave: content.wave, options: FreeOptions(waveLife: false))   // tapes replay the reference rules
        var rows: [[Int?]] = []
        var t = 0
        while a.st.mode != .done && t < 5_000 {
            let steer = Int(100 * sin(Double(t) / 25))
            let i = FreeInput(steer: steer, swipe: t % 240 == 120 ? 1 : 0, thumb: 1)
            rows.append(CaptureTape.row(i))
            _ = a.step(i)
            t += 1
        }
        var tape = CaptureTape(name: "unit", rulesVersion: content.surf.free.rulesVersion, waveFile: "newport_rep.json", waveId: content.waveId,
                               stance: "regular", direction: "left", surfer: nil, turnLoadout: nil, tailSeconds: 1,
                               expect: .init(ticks: a.st.tick, outcome: a.outcome, scoreMilli: a.st.score), inputs: rows)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("capture-unit.json")
        try tape.write(to: url)
        tape = try CaptureTape.load(url)
        let b = try FreeSim(content: content.surf, wave: content.wave, options: tape.options)
        var k = 0
        while b.st.mode != .done && k < 5_000 { _ = b.step(tape.input(at: k)); k += 1 }
        XCTAssertEqual(b.st.tick, tape.expect?.ticks)
        XCTAssertEqual(b.st.score, tape.expect?.scoreMilli)
        XCTAssertEqual(b.outcome, tape.expect?.outcome)
    }

    func testTheDirectorFeedsTheTapeAtAFixedStepAndNeverWhenOff() throws {
        let tape = try XCTUnwrap(CaptureTape.bundled("smooth-air"))
        let d = CaptureDirector(mode: .replay, tapes: [tape])
        XCTAssertTrue(d.wantsRide)
        XCTAssertEqual(d.frameStep(0.033), 1.0 / 60.0, "one rules tick per frame while replaying")
        XCTAssertNil(d.nextInput(), "nothing is fed before the ride starts")
        XCTAssertNotNil(d.rideStarting(rulesVersion: tape.rulesVersion))
        XCTAssertEqual(d.nextInput().map(CaptureTape.row), tape.inputs[0])
        let off = CaptureDirector(mode: .off, tapes: [])
        XCTAssertEqual(off.frameStep(0.033), 0.033)
        XCTAssertNil(off.nextInput())
        XCTAssertFalse(off.wantsRide)
    }
}
