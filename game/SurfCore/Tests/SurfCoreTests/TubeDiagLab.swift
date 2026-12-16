import XCTest
import Foundation
@testable import SurfCore

// SCRATCH (claude/scratch-barrel): why first-time and casual lab players fall in held-out barrels. TUBE_DIAG=1.
final class TubeDiagLab: XCTestCase {
    func testTubeDiag() throws {
        guard ProcessInfo.processInfo.environment["TUBE_DIAG"] == "1" else { throw XCTSkip("TUBE_DIAG=1") }
        let lab = GameplayLab(name: "tube-diag", testClosure: { _ in })
        let names = ["first-time", "casual", "thumb-still", "intermediate", "barrel-specialist"]
        for (set, seeds) in [("tuning", GameplayLab.tuningSeeds), ("held-out", GameplayLab.heldOutSeeds)] {
            for p in GameplayLab.profiles where names.contains(p.name) {
                for seed in seeds { for right in [false, true] {
                    let w = try XCTUnwrap(lab.design.trestles(seed: seed, right: right))
                    let content = try lab.content.riding(lab.boards["shortboard"]!, wave: w)
                    let sim = try FreeSim(content: content, wave: w, options: FreeOptions(contextManeuvers: true, sustainedTurn: true))
                    var thumb = GameplayLab.Thumb(content.free.input, mirror: right)
                    let profileSeed = p.name.utf8.reduce(UInt64(w.heightMm * 10 / 3048)) { $0 &* 31 &+ UInt64($1) }
                    var rng = LabRand(UInt64(abs(seed)) &* 6364136223846793005 &+ profileSeed)
                    thumb.press()
                    var log: [String] = []
                    var tubes = 0, exits = 0, fall = ""
                    while sim.st.mode != .done && sim.st.tick < 120 * sim.hz {
                        let view = lab.view(sim)
                        if view.t % p.reactTicks == 0 { p.act(view, &thumb, &rng) }
                        let input = thumb.sample()
                        let tv = sim.tubeView
                        if sim.st.inTube != 0 && sim.st.tubeT % 6 == 0 {
                            log.append("t\(sim.st.tick) tT\(sim.st.tubeT) h\(tv.lineHQ10) sw\(tv.sweetHQ10) roof\(tv.roofHQ10) floor\(tv.floorHQ10) side\(sim.st.tubeSide) gr\(sim.st.tubeGrace) act\(sim.st.tubeActive) th\(input.thumb) st\(input.steer ?? -999) br\(sim.st.brakeW) ball\(tv.toFoamBallMm) dep\(tv.depthMm) bar\(tv.barrelMm) dng\(tv.dangerQ10)")
                        }
                        for e in sim.step(input) {
                            if e.type == "tube_entered" { tubes += 1; log.append("ENTER t\(e.tick) h\(idiv(sim.st.hF, 64)) sweet\(sim.tubeSweet) wave\(w.heightMm)mm") }
                            if e.type == "tube_exited" { exits += 1; log.append("EXIT t\(e.tick)") }
                            if e.type == "tube_fall" { fall = e.text; log.append("FALL t\(e.tick) \(e.text)") }
                        }
                    }
                    print("TUBEDIAG|\(set)|\(p.name)|seed\(seed)|\(right ? "R" : "L")|tubes=\(tubes) exits=\(exits) fall=\(fall) outcome=\(sim.outcome)")
                    if tubes > 0 { for l in log.suffix(40) { print("TUBEDIAG|  \(l)") } }
                } }
            }
        }
    }
}
