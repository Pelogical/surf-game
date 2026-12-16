import XCTest
import Foundation
@testable import SurfCore

// SCRATCH (claude/scratch-barrel): candidate barrel-balance tunings on the lab players. TUBE_TUNE=1.
final class TubeTuneLab: XCTestCase {
    func testTubeTune() throws {
        guard ProcessInfo.processInfo.environment["TUBE_TUNE"] == "1" else { throw XCTSkip("TUBE_TUNE=1") }
        let lab = GameplayLab(name: "tube-tune", testClosure: { _ in })
        let variants: [(String, [String: Int])] = [
            ("base", [:]),
            ("grace1200", ["graceMs": 1200]),
            ("updraftHalf", ["updraftRampHQ10PerS2": 22, "updraftMaxHQ10PerS": 140]),
            ("updraftHalf+gust", ["updraftHQ10PerS": 30, "updraftRampHQ10PerS2": 22, "updraftMaxHQ10PerS": 140, "gustHQ10PerS": 35]),
            ("trim600", ["trimQ10": 600]),
            ("trim600+grace900", ["trimQ10": 600, "graceMs": 900]),
        ]
        let src = GameplayLab.repo.appendingPathComponent("data")
        for (vname, patch) in variants {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tune-\(vname)-\(UUID().uuidString)")
            try FileManager.default.copyItem(at: src, to: dir)
            let fu = dir.appendingPathComponent("free.json")
            var json = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: fu)) as? [String: Any])
            var fm = try XCTUnwrap(json["freeMovement"] as? [String: Any]), b = try XCTUnwrap(fm["barrel"] as? [String: Any])
            for (k, v) in patch { b[k] = v }
            fm["barrel"] = b; json["freeMovement"] = fm
            try JSONSerialization.data(withJSONObject: json).write(to: fu)
            let content0 = try SurfContent(dataDir: dir)
            for (set, seeds) in [("tuning", GameplayLab.tuningSeeds), ("held-out", GameplayLab.heldOutSeeds), ("extra", [80_001, 80_002, 80_003, 80_004, 80_005, 80_006])] {
                for p in GameplayLab.profiles {
                    var tubes = 0, exits = 0, falls = 0, depthSum = 0, rides = 0, score = 0
                    for seed in seeds { for right in [false, true] {
                        guard let w = lab.design.trestles(seed: seed, right: right) else { continue }
                        let content = try content0.riding(lab.boards["shortboard"]!, wave: w)
                        let sim = try FreeSim(content: content, wave: w, options: FreeOptions(contextManeuvers: true, sustainedTurn: true))
                        var thumb = GameplayLab.Thumb(content.free.input, mirror: right)
                        let profileSeed = p.name.utf8.reduce(UInt64(w.heightMm * 10 / 3048)) { $0 &* 31 &+ UInt64($1) }
                        var rng = LabRand(UInt64(abs(seed)) &* 6364136223846793005 &+ profileSeed)
                        thumb.press()
                        while sim.st.mode != .done && sim.st.tick < 120 * sim.hz {
                            let view = lab.view(sim)
                            if view.t % p.reactTicks == 0 { p.act(view, &thumb, &rng) }
                            for e in sim.step(thumb.sample()) {
                                if e.type == "tube_entered" { tubes += 1 }
                                if e.type == "tube_exited" { exits += 1; depthSum += e.values["depthQ10"] ?? 0 }
                                if e.type == "tube_fall" { falls += 1 }
                            }
                        }
                        rides += 1; score += sim.st.score
                    } }
                    print("TUBETUNE|\(vname)|\(set)|\(p.name)|rides=\(rides) tubes=\(tubes) exits=\(exits) falls=\(falls) depthAvg=\(exits > 0 ? depthSum / exits : 0) scoreAvg=\(rides > 0 ? score / rides : 0)")
                }
            }
            try? FileManager.default.removeItem(at: dir)
        }
    }
}
