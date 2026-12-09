// The scripted capture tapes that ride with rhythm pumping (game/capture/tapes, made by tools/capture/make-tapes.mjs):
// replayed through the Swift rules on the same wave the app films them on. Prints each ride's end for
// tools/capture/expect-rhythm.json, and checks the file once it is filled in.
import XCTest
import Foundation
@testable import SurfCore

final class CaptureTapeRulesTests: XCTestCase {
    static let repo = FixtureTests.repo

    func testScriptedTapesRideAsExpected() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let dir = Self.repo.appendingPathComponent("game/capture/tapes")
        let expect = (try? JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tools/capture/expect-rhythm.json")))) as? [String: [String: Any]] ?? [:]
        var out: [String] = []
        for f in try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() where f.hasSuffix(".json") && f != "index.json" {
            let tape = try JSONSerialization.jsonObject(with: Data(contentsOf: dir.appendingPathComponent(f))) as! [String: Any]
            guard (tape["source"] as? String)?.contains("scripted") == true else { continue }
            let name = tape["name"] as! String
            let wave = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/\(tape["waveFile"] as! String)"))
            let sim = try FreeSim(content: content, wave: wave, options: FreeOptions(rhythmPump: tape["pumping"] as? String != "flow", waveLife: false))   // as the app replays tapes
            let rows = tape["inputs"] as! [[Any]]
            func int(_ v: Any) -> Int { (v as? NSNumber)?.intValue ?? 0 }
            var t = 0, notes: [String] = []
            while sim.st.mode != .done && t < 20_000 {
                let r = t < rows.count ? rows[t] : []
                let inp = r.isEmpty ? FreeInput() : FreeInput(lean: int(r[0]), steer: r[1] is NSNull ? nil : int(r[1]), tap: int(r[2]), swipe: int(r[3]),
                                                              drag: int(r[4]), hold: int(r[5]), thumb: int(r[6]))
                for e in sim.step(inp) where ["pump_on", "pump_off", "trick_started", "trick_scored", "swipe_missed", "momentum_lost", "wave_finished", "flow"].contains(e.type) {
                    if e.type == "flow" && notes.last?.hasPrefix("flow") == true { continue }
                    notes.append("\(e.type)(\(e.text.isEmpty ? e.name : e.text))@\(e.tick)")
                }
                t += 1
            }
            print("tape \(name): ticks \(sim.st.tick) outcome \(sim.outcome) score \(sim.st.score) mom \(sim.st.mom)  " + notes.joined(separator: " "))
            out.append("\"\(name)\": {\"ticks\": \(sim.st.tick), \"outcome\": \"\(sim.outcome)\", \"scoreMilli\": \(sim.st.score)}")
            if let e = expect[name] {
                XCTAssertEqual(sim.st.tick, (e["ticks"] as! NSNumber).intValue, name)
                XCTAssertEqual(sim.outcome, e["outcome"] as? String, name)
                XCTAssertEqual(sim.st.score, (e["scoreMilli"] as! NSNumber).intValue, name)
            }
        }
        print("expect-rhythm.json: {" + out.joined(separator: ", ") + "}")
    }
}
