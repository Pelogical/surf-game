// Replays the golden fixtures recorded from the JavaScript rules (tools/make-free-fixtures.mjs).
// Every tick's checksum, every event and the final state must match.
import XCTest
import Foundation
@testable import SurfCore

final class FixtureTests: XCTestCase {
    // .../game/SurfCore/Tests/SurfCoreTests/FixtureTests.swift -> repo root
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repo.appendingPathComponent(path))
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }
    func int(_ v: Any?) -> Int { (v as? NSNumber)?.intValue ?? 0 }

    func testMathMatchesJavaScript() {
        XCTAssertEqual(idiv(-7, 2), -3)
        XCTAssertEqual(rdiv(7, 2), 4); XCTAssertEqual(rdiv(-7, 2), -4); XCTAssertEqual(rdiv(5, 4), 1)
        XCTAssertEqual(normAng(600), -424); XCTAssertEqual(normAng(-600), 424); XCTAssertEqual(normAng(512), -512)
        XCTAssertEqual(smoothQ(512), 512); XCTAssertEqual(smoothQ(2000), 1024)
        XCTAssertEqual(keysAt([[0, 0], [10, 100]], 5), 50)
        XCTAssertEqual(hashInt(hashInit(), 0), 0xC8E5_81FF as UInt32, "same value as the JavaScript hashInt(hashInit(), 0)")
    }

    func testReplaysMatchEveryChecksum() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let index = try json("tests/fixtures/free/index.json")
        XCTAssertEqual(index["rulesVersion"] as? String, content.free.rulesVersion, "fixtures were recorded with different rules data")
        let cases = index["cases"] as! [String]
        XCTAssertGreaterThan(cases.count, 10)
        for name in cases {
            let fx = try json("tests/fixtures/free/\(name).json")
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent(fx["wave"] as! String))
            var options = FreeOptions(rhythmPump: false, waveLife: false)   // the JS reference: flow pumping, no wave life
            let opts = fx["opts"] as? [String: Any] ?? [:]
            if let s = opts["surfer"] as? [String: Any] { options.surfer = SurferStats(skill: int(s["skill"]), speed: int(s["speed"]), style: int(s["style"])) }
            if let l = opts["loadout"] as? [String: Any] { options.turnLoadout = l["turn"] as? [String] }
            let sim = try FreeSim(content: content, wave: wave, options: options)
            let inputs = fx["inputs"] as! [[Any]]
            let sums = fx["checksums"] as! [NSNumber]
            var events: [String] = []
            var ok = true
            for (t, rec) in inputs.enumerated() {
                let steer: Int? = rec[1] is NSNull ? nil : int(rec[1])
                let inp = FreeInput(lean: int(rec[0]), steer: steer, tap: int(rec[2]), swipe: int(rec[3]), drag: int(rec[4]), hold: int(rec[5]), thumb: int(rec[6]))
                for e in sim.step(inp) { events.append("\(e.tick) \(e.type) \(e.pointsMilli ?? -1)") }
                if sim.checksum() != sums[t].uint32Value {
                    XCTFail("\(name): checksum differs after tick \(t). state: \(sim.st)")
                    ok = false
                    break
                }
            }
            guard ok else { continue }
            let want = (fx["events"] as! [[Any]]).map { "\(int($0[0])) \($0[1] as! String) \(int($0[2]))" }
            XCTAssertEqual(events, want, "\(name): events differ")
            let fin = fx["final"] as! [String: Any]
            XCTAssertEqual(sim.st.tick, int(fin["tick"]), name)
            XCTAssertEqual(sim.outcome, fin["outcome"] as? String, name)
            XCTAssertEqual(sim.st.score, int(fin["score"]), name)
            XCTAssertEqual(sim.st.nTricks, int(fin["nTricks"]), name)
            if fin["outcome"] as? String != "riding" { XCTAssertEqual(sim.st.mode, .done, name) }   // a recorded ride may just stop
        }
    }
}
