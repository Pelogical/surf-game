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
            ("surge-t300", ["surgeMinQ10": 400, "surgeMaxQ10": 1800, "surgeKnotMs": 600, "lowGraceMs": 700]),
            ("surge-t0", ["trimQ10": 0, "surgeMinQ10": 400, "surgeMaxQ10": 1800, "surgeKnotMs": 600, "lowGraceMs": 700]),
            ("surge-mild-t150", ["trimQ10": 150, "surgeMinQ10": 500, "surgeMaxQ10": 1500, "surgeKnotMs": 700, "lowGraceMs": 800]),
            ("surge-t0-wide", ["trimQ10": 0, "surgeMinQ10": 300, "surgeMaxQ10": 2000, "surgeKnotMs": 450, "lowGraceMs": 600]),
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
                let wiggle = { (amp: Double, period: Int, name: String) in
                    GameplayLab.Profile(name: name, boards: nil, reactTicks: 6) { v, th, r in
                        // A beginner who has been told to work the thumb side to side in the barrel, gently.
                        th.press(); th.maxPtPerTick = 4
                        if v.covered { th.aim((v.t / period) % 2 == 0 ? amp : -amp) }
                        else { GameplayLab.hold(v, &th, mid: 550, gain: 0.08, cap: 25) }
                    }
                }
                let balancer = { (react: Int, gain: Double, cap: Double, name: String) in
                    GameplayLab.Profile(name: name, boards: nil, reactTicks: react) { v, th, r in
                        // Pushes down the face against the pull, as hard as it is high: a player doing what Jack describes.
                        th.press(); th.maxPtPerTick = 6
                        if v.covered { th.aim(max(-cap, min(cap, Double(v.h - v.sweet) * gain + (r.unit() - 0.5) * 10))) }
                        else { GameplayLab.hold(v, &th, mid: 550, gain: 0.08, cap: 25) }
                    }
                }
                let extra = [balancer(18, 0.4, 40, "balance-beginner"), balancer(10, 0.7, 60, "balance-steady"), balancer(5, 0.9, 70, "balance-sharp"), wiggle(15, 30, "wiggle-gentle")]
                for p in GameplayLab.profiles.filter({ ["thumb-still", "first-time", "casual", "ripper", "barrel-specialist", "longboarder"].contains($0.name) }) + extra {
                    var tubes = 0, exits = 0, falls = 0, fallHi = 0, fallLo = 0, fallFoam = 0, lowTicks = 0, depthSum = 0, rides = 0, score = 0, covered = 0, roof = 0, trackSum = 0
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
                            if sim.st.inTube != 0 { covered += 1; roof += sim.st.tubeSide > 0 ? 1 : 0; lowTicks += sim.st.tubeSide < 0 ? 1 : 0; trackSum += sim.st.tubeTrack }
                            for e in sim.step(thumb.sample()) {
                                if e.type == "tube_entered" { tubes += 1 }
                                if e.type == "tube_exited" { exits += 1; depthSum += e.values["depthQ10"] ?? 0 }
                                if e.type == "tube_fall" { falls += 1; if e.text == "high" { fallHi += 1 } else if e.text == "low" { fallLo += 1 } else { fallFoam += 1 } }
                            }
                        }
                        rides += 1; score += sim.st.score
                    } }
                    print("TUBETUNE|\(vname)|\(set)|\(p.name)|rides=\(rides) tubes=\(tubes) exits=\(exits) falls=\(falls) depthAvg=\(exits > 0 ? depthSum / exits : 0) scoreAvg=\(rides > 0 ? score / rides : 0) covered=\(covered) roofTicks=\(roof) lowTicks=\(lowTicks) fallHi=\(fallHi) fallLo=\(fallLo) fallOther=\(fallFoam)")
                }
            }
            try? FileManager.default.removeItem(at: dir)
        }
    }
}
