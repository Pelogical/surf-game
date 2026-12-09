// The ride judge on the recorded rides, plus each rule the library's unscored moves needed.
import XCTest
import Foundation
@testable import SurfCore

final class RideJudgeTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var data: JudgeData = try! JudgeData.load(Self.repo.appendingPathComponent("data/trick_scoring.json"))
    lazy var content: SurfContent = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))

    func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }

    func replay(_ name: String, board: String = "shortboard") throws -> RideJudge {
        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/\(name).json"))) as! [String: Any]
        let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
        var options = FreeOptions(rhythmPump: false, waveLife: false)   // replays the JS reference fixtures
        let opts = fx["opts"] as? [String: Any] ?? [:]
        if let s = opts["surfer"] as? [String: Any] { options.surfer = SurferStats(skill: int(s["skill"]), speed: int(s["speed"]), style: int(s["style"])) }
        if let l = opts["loadout"] as? [String: Any] { options.turnLoadout = l["turn"] as? [String] }
        let sim = try FreeSim(content: content, wave: wave, options: options)
        let judge = RideJudge(data: data, wave: wave, boardClass: board, tierSpeeds: content.free.tierSpeedMmps)
        for rec in fx["inputs"] as! [[Any]] {
            let inp = FreeInput(lean: int(rec[0]), steer: rec[1] is NSNull ? nil : int(rec[1]), tap: int(rec[2]), swipe: int(rec[3]),
                                drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
            judge.observe(sim.st, sim.step(inp))
        }
        return judge
    }

    func testEveryRecordedRideScoresOnTheTenPointScale() throws {
        let index = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/free/index.json"))) as! [String: Any]
        for name in index["cases"] as! [String] {
            let j = try replay(name)
            XCTAssertTrue((0...10_000).contains(j.scoreMilli), name)
            for m in j.moves { XCTAssertNotNil(data.moves[m.id], "\(name): \(m.id)") }
            print(String(format: "judge %-24@ %5.2f  %@", name as NSString, Double(j.scoreMilli) / 1000, j.names.joined(separator: ",")))
        }
        XCTAssertEqual(try replay("idle").scoreMilli, 0)
    }

    func testRecordedRidesNameTheirMoves() throws {
        XCTAssertTrue(try replay("cutback_carve").names.contains { data.moves[$0]?.family == "cutback" || data.moves[$0]?.family == "carve" })
        XCTAssertTrue(try replay("thumb_airs").names.contains { data.moves[$0]?.family == "air" })
        let barrel = try replay("barrel_clean")
        XCTAssertTrue(barrel.names.contains { data.moves[$0]?.family == "tube" }, barrel.names.joined(separator: ","))
        XCTAssertTrue(try replay("barrel_fall_high").fell)
    }

    func testTheLibraryHasAValueForEveryMove() throws {
        guard let raw = try? Data(contentsOf: Self.repo.appendingPathComponent("data/trick_library.json")) else { throw XCTSkip("trick_library.json not on this branch") }
        let lib = try JSONSerialization.jsonObject(with: raw) as? [String: Any]
        guard let tricks = lib?["tricks"] as? [[String: Any]] else { throw XCTSkip("trick_library.json not on this branch") }
        let skip: Set<String> = ["bail", "wipeout_over_top", "wipeout_whitewater", "sketchy_landing"]
        for t in tricks { let id = t["id"] as! String; if !skip.contains(id) { XCTAssertNotNil(data.moves[id], id) } }
    }

    // MARK: synthetic states, one rule at a time

    var wave: Wave { try! SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json")) }
    func state(tick: Int, ang: Int = 0, hQ10: Int = 600, pocketMm: Int = 3000, mode: Mode = .ride, v: Int = 9000) -> FreeState {
        var st = FreeState(); st.tick = tick; st.ang = ang; st.hF = hQ10 * 64; st.foam = 0; st.s = mmToUnits(pocketMm); st.mode = mode; st.v = v
        st.armed = 0
        return st
    }

    func testCarve360() {
        let j = RideJudge(data: data, wave: wave)
        for t in 0..<120 { j.observe(state(tick: t, ang: t * 10), []) }
        XCTAssertEqual(j.names, ["carve_360"])
    }

    func testAirsByLaunch() {
        func air(_ ang0: Int, spins: Int, tier: Int = 2, hQ10: Int = 900) -> String? {
            let j = RideJudge(data: data, wave: wave)
            var st = state(tick: 10, ang: ang0, mode: .air); st.airAng0 = ang0
            j.observe(st, [FreeEvent(type: "air_started", tick: 10, tier: tier, values: ["hQ10": hQ10])])
            j.observe(state(tick: 40, ang: -170), [FreeEvent(type: "air_landed", tick: 40, text: "clean", values: ["spins": spins])])
            return j.names.last
        }
        XCTAssertEqual(air(150, spins: 1), "full_rotation")
        XCTAssertEqual(air(260, spins: 1), "air_reverse")
        XCTAssertEqual(air(400, spins: 1), "alley_oop")
        XCTAssertEqual(air(200, spins: 0, tier: 1, hQ10: 900), "grab_air")
        XCTAssertEqual(air(200, spins: 0, tier: 0, hQ10: 300), "straight_air")
    }

    func testDeepBarrelSpitsAndScoresHigh() {
        let j = RideJudge(data: data, wave: wave)
        j.observe(state(tick: 1), [FreeEvent(type: "tube_entered", tick: 1)])
        j.observe(state(tick: 220), [FreeEvent(type: "tube_exited", tick: 220, pointsMilli: 0, values: ["clean": 1, "ticks": 210])])
        XCTAssertEqual(j.names, ["deep_tube_spit"])
        XCTAssertTrue((7500...9000).contains(j.scoreMilli), "a deep 3.5 s barrel: \(j.scoreMilli)")
        let short = RideJudge(data: data, wave: wave, backside: true)
        short.observe(state(tick: 1), [FreeEvent(type: "tube_entered", tick: 1)])
        short.observe(state(tick: 121), [FreeEvent(type: "tube_exited", tick: 121, pointsMilli: 0, values: ["clean": 1, "ticks": 120])])
        XCTAssertEqual(short.names, ["rail_grab"])
        XCTAssertTrue((5500...7000).contains(short.scoreMilli), "a clean 2 s barrel: \(short.scoreMilli)")
    }

    func testLongboardWalksToTheNose() {
        let j = RideJudge(data: data, wave: wave, boardClass: "longboard")
        for t in 0..<200 { j.observe(state(tick: t, pocketMm: 4000), []) }
        XCTAssertEqual(j.names, ["cross_step", "hang_five", "hang_ten"])
        let c = RideJudge(data: data, wave: wave, boardClass: "longboard")
        for t in 0..<100 { c.observe(state(tick: t, pocketMm: 1500), []) }
        XCTAssertEqual(c.names, ["cross_step", "cheater_five"])
        let s = RideJudge(data: data, wave: wave, boardClass: "shortboard")
        for t in 0..<200 { s.observe(state(tick: t, pocketMm: 4000), []) }
        XCTAssertFalse(s.names.contains("hang_five"))
    }

    /// The same snap over and over is worth less than a varied, linked ride; one big turn sits around 4 to 5.
    func testVarietyBeatsSpam() {
        func ride(_ names: [String]) -> Int {
            let j = RideJudge(data: data, wave: wave)
            for (i, n) in names.enumerated() {
                let t = 20 + i * 100
                var st = state(tick: t); st.armed = 1
                j.observe(st, [])   // a bottom turn sets each one up
                j.observe(state(tick: t + 40), [FreeEvent(type: "trick_scored", tick: t + 40, name: n, tier: 1, pointsMilli: 900)])
            }
            return j.scoreMilli
        }
        let spam = ride(Array(repeating: "snap", count: 8))
        let varied = ride(["snap", "roundhouse", "big hack", "power carve"])
        XCTAssertGreaterThan(varied, spam)
        let one = ride(["big hack"])
        XCTAssertTrue((4000...5800).contains(one), "\(one)")
        let three = ride(["snap", "big hack", "roundhouse"])
        XCTAssertTrue((6000...8000).contains(three), "\(three)")
    }

    func testLateDropCounts() {
        XCTAssertEqual(RideJudge(data: data, wave: wave, lateDrop: 0.8).names, ["late_drop"])
        XCTAssertEqual(RideJudge(data: data, wave: wave, lateDrop: 0.1).names, [])
    }

    func testTubePreviewIsOnTheZeroToTenScale() {
        let j = RideJudge(data: data, wave: wave)
        XCTAssertEqual(j.tubePreviewMilli(ticks: 0), j.data.tube.baseX10 * 100)
        XCTAssertEqual(j.tubePreviewMilli(ticks: 60 * 60), j.data.tube.capX10 * 100)
        XCTAssertLessThanOrEqual(j.tubePreviewMilli(ticks: 600), 10_000)
    }
}
