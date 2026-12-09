// Board classes: each class rides recorded bot inputs and must match the reference checksums tick for tick
// (tests/fixtures/boards/, tools/boards/make-fixtures.mjs), and the classes must really differ.
import XCTest
import Foundation
@testable import SurfCore

final class BoardClassTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var catchCfg = try! WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))

    func json(_ path: String) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent(path))) as! [String: Any]
    }
    func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }
    func ints(_ v: Any?) -> [[Int]] { (v as! [[NSNumber]]).map { $0.map(\.intValue) } }

    func testFiveClasses() {
        XCTAssertEqual(boards.classes.map(\.id), ["shortboard", "fish", "midlength", "longboard", "gun"])
    }

    func testShortboardIsTheBaseTuning() throws {
        let sb = boards["shortboard"]!
        for h in [600, 1400, 4600] {
            let a = try JSONEncoder().encode(content.free.riding(sb, waveHeightMm: h)), b = try JSONEncoder().encode(content.free)
            XCTAssertEqual(try JSONSerialization.jsonObject(with: a) as! NSDictionary, try JSONSerialization.jsonObject(with: b) as! NSDictionary)
        }
        XCTAssertEqual(try catchCfg.riding(sb), catchCfg)
    }

    func testRidesMatchReference() throws {
        let index = try json("tests/fixtures/boards/index.json")
        XCTAssertEqual(int(index["boardsVersion"]), boards.version)
        XCTAssertEqual(index["rulesVersion"] as? String, content.free.rulesVersion)
        let cases = index["cases"] as! [String]
        XCTAssertEqual(cases.count, 15)
        for name in cases {
            let fx = try json("tests/fixtures/boards/\(name).json")
            let b = boards[fx["board"] as! String]!
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
            let ridden = try content.riding(b, wave: wave)
            let F = ridden.free, ap = fx["applied"] as! [String: Any]
            XCTAssertEqual(F.turnRate, int(ap["turnRate"]), name)
            XCTAssertEqual(F.steer.gainQ10, int(ap["steerGainQ10"]), name)
            XCTAssertEqual(F.dragK, int(ap["dragK"]), name)
            XCTAssertEqual(F.vCapMmps, int(ap["vCapMmps"]), name)
            XCTAssertEqual(F.pushByFoamDistanceMm, ints(ap["push"]), name)
            XCTAssertEqual(F.flow.gainBySwing, ints(ap["pump"]), name)
            XCTAssertEqual(F.air.vzQ10, int(ap["airVzQ10"]), name)
            XCTAssertEqual(F.lipFallQ10, int(ap["lipFallQ10"]), name)
            XCTAssertEqual(F.animations.turn.map { [$0.distanceMm, $0.reachMm, $0.speedKeepQ10, $0.boostMmps] }, ints(ap["turn"]), name)

            let sim = try FreeSim(content: ridden, wave: wave, options: FreeOptions(rhythmPump: false, waveLife: false))   // JS reference replay
            let inputs = fx["inputs"] as! [[Any]], sums = fx["checksums"] as! [NSNumber]
            var events: [String] = []
            for (t, rec) in inputs.enumerated() {
                let steer: Int? = rec[1] is NSNull ? nil : int(rec[1])
                let inp = FreeInput(lean: int(rec[0]), steer: steer, tap: int(rec[2]), swipe: int(rec[3]), drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
                for e in sim.step(inp) { events.append("\(e.tick) \(e.type) \(e.pointsMilli ?? -1)") }
                guard sim.checksum() == sums[t].uint32Value else { XCTFail("\(name): checksum differs after tick \(t)"); break }
            }
            let want = (fx["events"] as! [[Any]]).map { "\(int($0[0])) \($0[1] as! String) \(int($0[2]))" }
            XCTAssertEqual(events, want, "\(name): events differ")
            let fin = fx["final"] as! [String: Any]
            XCTAssertEqual(sim.st.score, int(fin["score"]), name)
            XCTAssertEqual(sim.st.outcome, int(fin["outcome"]), name)
        }
    }

    func testCatchMatchesReference() throws {
        let index = try json("tests/fixtures/boards/index.json")
        for c in index["catches"] as! [[String: Any]] {
            let b = boards[c["board"] as! String]!, w = c["wave"] as! [String: Any], t = c["timeline"] as! [String: Any]
            let wave = CatchWave(kind: WaveKind(rawValue: w["kind"] as! String)!, set: false, ft: (w["ft"] as! NSNumber).doubleValue,
                                 steep: (w["steep"] as! NSNumber).doubleValue, reach: (w["reach"] as! NSNumber).doubleValue,
                                 taper: (w["taper"] as! NSNumber).doubleValue, peel: (w["peel"] as! NSNumber).doubleValue,
                                 rideMs: int(w["rideMs"]), closeout: false, power: (w["power"] as! NSNumber).doubleValue,
                                 hollow: (w["hollow"] as! NSNumber).doubleValue)
            let tl = CatchTimeline(arriveMs: int(t["arriveMs"]), taps: (t["taps"] as! [NSNumber]).map(\.intValue), holdMs: nil, popDelayMs: int(t["popDelayMs"]))
            let r = attemptCatch(try catchCfg.riding(b), wave: wave, timeline: tl)
            let e = c["expect"] as! [String: Any], tag = "\(b.id) \(c["case"]!)"
            XCTAssertEqual(r.result.rawValue, e["result"] as? String, tag)
            XCTAssertEqual(r.ms, int(e["ms"]), tag)
            XCTAssertEqual(r.taps, int(e["taps"]), tag)
        }
    }

    /// No class is best at everything: across paddling, small/mid/big-wave drive, turning, air and glide,
    /// every class leads somewhere and none leads everywhere.
    func testNoClassIsBestEverywhere() throws {
        let small = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        let big = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/big_wave_test.json"))
        var leads: [String: Set<String>] = [:]
        func lead(_ metric: String, _ value: (BoardClass) throws -> Int) rethrows {
            var best = Int.min, who: [String] = []
            for b in boards.classes { let v = try value(b); if v > best { best = v; who = [b.id] } else if v == best { who.append(b.id) } }
            for id in who { leads[id, default: []].insert(metric) }
        }
        try lead("paddle") { b in let c = try catchCfg.riding(b); return q10(c.paddle.strokeGainPermille, c.paddle.vmaxPermille) }
        try lead("smallDrive") { b in try content.free.riding(b, waveHeightMm: small.heightMm).pushByFoamDistanceMm[1][1] }
        try lead("midDrive") { b in try content.free.riding(b, waveHeightMm: 2200).pushByFoamDistanceMm[1][1] }
        try lead("bigDrive") { b in try content.free.riding(b, waveHeightMm: big.heightMm).pushByFoamDistanceMm[1][1] }
        try lead("turn") { b in try content.free.riding(b, waveHeightMm: small.heightMm).turnRate * 1000 - b.ride.radiusQ10 }
        try lead("air") { b in try content.free.riding(b, waveHeightMm: small.heightMm).air.vzQ10 }
        try lead("glide") { b in -(try content.free.riding(b, waveHeightMm: small.heightMm).dragK) }
        try lead("pump") { b in try content.free.riding(b, waveHeightMm: small.heightMm).flow.gainBySwing.last![1] }
        try lead("topSpeed") { b in try content.free.riding(b, waveHeightMm: big.heightMm).vCapMmps }
        for b in boards.classes {
            XCTAssertFalse(leads[b.id, default: []].isEmpty, "\(b.id) leads nowhere")
            XCTAssertLessThan(leads[b.id, default: []].count, 9, "\(b.id) leads everywhere")
        }
    }
}
