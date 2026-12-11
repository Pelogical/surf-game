// Founder playtest reports (SurfCore PlaytestReport): a recorded ride must replay tick for tick from the report alone,
// survive the JSON round trip, and keep every FreeOptions field. Then every report fixture in Reports/ (made with
// tools/founder-report/to-fixture.py from a report Jack exported on his phone) is replayed on today's rules and held to
// its `expect` block: that is how a reported problem becomes a regression test.
import XCTest
import Foundation
@testable import SurfCore

final class PlaytestReportTests: XCTestCase {
    static let repo = FixtureTests.repo
    static var dataDir: URL { repo.appendingPathComponent("data") }

    /// A ride recorded the way the app records one: inputs from a scripted thumb, events and samples every tick.
    static func record(_ kind: ScenarioKind, wave file: String = "newport_rep.json", options: FreeOptions = FreeOptions(),
                       stopAt: Int? = nil, camera: Bool = true) throws -> (PlaytestReport, FreeSim) {
        let content = try SurfContent(dataDir: dataDir)
        let wave = try SurfContent.loadWave(dataDir.appendingPathComponent("waves/" + file))
        let sim = try FreeSim(content: content, wave: wave, options: options)
        let build = PlaytestReport.Build(version: "test", build: "0", commit: "test", configuration: "Test", device: "linux", os: "linux")
        let ride = PlaytestReport.Ride(wave: wave, waveSource: "practice:" + file, options: .init(options), stance: "regular",
                                       direction: "left", side: "BS", boardClass: "shortboard", boardDesign: nil, mode: "practice")
        let rec = PlaytestRecorder(report: PlaytestReport(id: "test-\(kind.rawValue)", createdAt: "2026-12-10T00:00:00Z", build: build,
                                                          rules: PlaytestReport.rules(for: sim, dataDir: dataDir), ride: ride))
        let script = ScenarioScript(kind)
        var t = 0
        while sim.st.mode != .done && t < 20_000 && (stopAt.map { t < $0 } ?? true) {
            let input = script.input(at: t)
            let evs = sim.step(input)
            rec.observe(input, evs, sim: sim)
            if camera { rec.camera(.init(x: Double(t), y: 5.6, z: 2, yaw: 0.38, pitch: 0.31, focal: 160, inHollow: false,
                                         barrel: "none", barrelView: 0, slow: 1, zoom: 1)) }
            t += 1
        }
        return (rec.close(sim: sim, wipeout: sim.st.mode == .done && sim.outcome != "completed" ? "TEST" : nil), sim)
    }

    func testRecordedRidesReplayExactlyAfterJSONRoundTrip() throws {
        let content = try SurfContent(dataDir: Self.dataDir)
        for k in ScenarioKind.allCases {
            let (report, sim) = try Self.record(k)
            let back = try JSONDecoder().decode(PlaytestReport.self, from: report.encoded())
            XCTAssertEqual(back.inputs.count, sim.st.tick, k.rawValue)
            XCTAssertEqual(back.end.ticks, sim.st.tick)
            XCTAssertEqual(back.end.outcome, sim.outcome)
            XCTAssertTrue(back.end.finished)
            XCTAssertFalse(back.telemetry.isEmpty)
            XCTAssertNotNil(back.telemetry.last?.camera)
            let r = try back.replay(content: content, dataDir: Self.dataDir)
            XCTAssertTrue(r.sameData, k.rawValue)
            XCTAssertEqual(r.unapplied, [], k.rawValue)
            XCTAssertTrue(r.matches, "\(k.rawValue): \(r.firstDifference ?? "")")
            XCTAssertEqual(PlaytestReport.stateDump(r.sim.st), back.end.state, k.rawValue)
        }
    }

    /// The thumb brake is part of the ride: a report of a braked ride replays to the same place (Codex on PR 61: the
    /// brake was not recorded, so the replay rode 3.5 m further from the white water).
    func testABrakedRideReplaysExactly() throws {
        let content = try SurfContent(dataDir: Self.dataDir)
        let wave = try SurfContent.loadWave(Self.dataDir.appendingPathComponent("waves/newport_rep.json"))
        let sim = try FreeSim(content: content, wave: wave)
        let build = PlaytestReport.Build(version: "test", build: "0", commit: "test", configuration: "Test", device: "linux", os: "linux")
        let ride = PlaytestReport.Ride(wave: wave, waveSource: "practice:newport_rep.json", options: .init(FreeOptions()), stance: "regular",
                                       direction: "left", side: "BS", boardClass: "shortboard", boardDesign: nil, mode: "practice")
        let rec = PlaytestRecorder(report: PlaytestReport(id: "test-brake", createdAt: "2026-12-10T00:00:00Z", build: build,
                                                          rules: PlaytestReport.rules(for: sim, dataDir: Self.dataDir), ride: ride))
        for t in 0..<600 {
            let input = FreeInput(steer: 0, thumb: 1, brake: t > 120 ? 127 : 0)
            rec.observe(input, sim.step(input), sim: sim)
        }
        let report = try JSONDecoder().decode(PlaytestReport.self, from: rec.close(sim: sim, wipeout: nil).encoded())
        XCTAssertEqual(report.inputs[60].count, 7, "no brake: the seven-field row")
        XCTAssertEqual(report.inputs[300].count, 8)
        let r = try report.replay(content: content, dataDir: Self.dataDir)
        XCTAssertTrue(r.matches, r.firstDifference ?? "")
        XCTAssertEqual(r.sim.st.s - r.sim.st.foam, sim.st.s - sim.st.foam, "same distance from the white water")
    }

    func testMidRideReportReplaysToTheSameTick() throws {
        let content = try SurfContent(dataDir: Self.dataDir)
        let (report, sim) = try Self.record(.pumpRhythm, stopAt: 400)
        XCTAssertFalse(report.end.finished)
        XCTAssertEqual(report.end.outcome, "riding")
        let r = try report.replay(content: content, dataDir: Self.dataDir)
        XCTAssertEqual(r.sim.st.tick, 400)
        XCTAssertTrue(r.matches, r.firstDifference ?? "")
        XCTAssertEqual(r.sim.st.s, sim.st.s)
        XCTAssertEqual(r.sim.st.mom, sim.st.mom)
    }

    func testEveryOptionIsRecordedAndApplied() throws {
        var o = FreeOptions(surfer: SurferStats(skill: 3, speed: 8, style: 6), turnLoadout: ["snap", "carve"], rhythmPump: false,
                            waveLife: true, pocketDrive: false, assistQ10: 1400, startMmps: 5200)
        o.waveLife = false
        let rec = PlaytestReport.Options(o)
        // Reflection finds every stored property, so an option added later is recorded without editing PlaytestReport.
        let fields = Mirror(reflecting: o).children.compactMap(\.label)
        for f in fields where !["surfer", "turnLoadout"].contains(f) {
            XCTAssertTrue(rec.flags[f] != nil || rec.ints[f] != nil || rec.other[f] != nil, "option \(f) not recorded")
        }
        let (back, unapplied) = try JSONDecoder().decode(PlaytestReport.Options.self, from: JSONEncoder().encode(rec)).freeOptions()
        XCTAssertEqual(unapplied, [], "options this build records but cannot replay: add them to Options.freeOptions()")
        XCTAssertEqual(PlaytestReport.Options(back), rec)
        // A recorded option the build does not know (an older or newer build) is reported, not silently dropped.
        var future = rec
        future.flags["someFutureSwitch"] = true
        XCTAssertEqual(future.freeOptions().unapplied, ["someFutureSwitch"])
    }

    func testReplayNoticesADifferentRide() throws {
        let content = try SurfContent(dataDir: Self.dataDir)
        var (report, _) = try Self.record(.pumpAndFlick)
        report.inputs = report.inputs.map { r in var r = r; if r.count > 1, let s = r[1] { r[1] = -s }; return r }   // the thumb mirrored
        let r = try report.replay(content: content, dataDir: Self.dataDir)
        XCTAssertFalse(r.matches)
        XCTAssertNotNil(r.firstDifference)
        report.expect = PlaytestReport.Expect()
        report.expect?.sameAsReported = true
        XCTAssertFalse(report.check(r).isEmpty)
    }

    /// PLAYTEST_REPORT_OUT=dir writes a sample report there (a scripted ride, as the app would export it), to try
    /// tools/founder-report/report.py without a phone.
    func testWriteSampleReport() throws {
        guard let out = ProcessInfo.processInfo.environment["PLAYTEST_REPORT_OUT"] else { return }
        var (report, _) = try Self.record(.turnsBig, wave: "generated/newport-s1001.json")
        report.note = "sample: scripted big turns on newport-s1001"
        let dir = URL(fileURLWithPath: out).appendingPathComponent(report.id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try report.encoded().write(to: dir.appendingPathComponent("report.json"))
        print("wrote \(dir.path)/report.json")
    }

    /// Every exported report kept as a regression fixture (tools/founder-report/to-fixture.py). A fixture whose rules data
    /// differs from today's is re-ridden on today's rules and held to its `expect`; with the same data it must also replay
    /// exactly as reported. The printed lines go to the swift-core log.
    func testReportFixtures() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Reports")
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted()
        let content = try SurfContent(dataDir: Self.dataDir)
        let boards = try? BoardClasses.load(Self.dataDir.appendingPathComponent("board_classes.json"))
        print("REPORT-FIXTURES \(names.count)")
        for n in names {
            let report = try PlaytestReport.load(dir.appendingPathComponent(n))
            XCTAssertEqual(report.kind, PlaytestReport.kind, n)
            let r = try report.replay(content: content, dataDir: Self.dataDir, boards: boards)
            let outcome = r.sim.st.mode == .done ? r.sim.outcome : "riding"
            print("REPORT \(n): reported \(report.end.ticks)/\(report.end.outcome)/\(report.end.scoreMilli) on \(report.rules.stamp); "
                  + "today \(r.sim.st.tick)/\(outcome)/\(r.sim.st.score) on \(r.sim.rulesStamp); sameData=\(r.sameData) matches=\(r.matches)"
                  + (r.firstDifference.map { " first difference: \($0)" } ?? ""))
            XCTAssertEqual(r.unapplied, [], "\(n): recorded options this build cannot apply")
            if r.sameData && r.unapplied.isEmpty {
                XCTAssertTrue(r.matches, "\(n): same rules data but the replay differs (non-determinism?): \(r.firstDifference ?? "")")
            }
            for failure in report.check(r) { XCTFail("\(n): \(failure)\(report.expect?.why.map { " (\($0))" } ?? "")") }
        }
    }
}
