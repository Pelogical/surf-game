import XCTest
import Foundation
@testable import SurfCore

// Paired, reproducible phone-thumb experiments. LAB_CONTROLS=1 emits one JSON record per ride.
final class ControlDecisionLab: XCTestCase {
    struct Result: Codable {
        var set: String, profile: String, flag: String, stance: String, wave: String
        var seed: Int, pumps = 0, powerCarves = 0, airs = 0, airLands = 0, spinTicks = 0
        var tubes = 0, tubeExits = 0, tubeFalls = 0, depthSum = 0, depthSamples = 0, falls = 0
        var checksum: UInt32 = 0
    }

    func testControlMatrix() throws {
        guard ProcessInfo.processInfo.environment["LAB_CONTROLS"] == "1" else { throw XCTSkip("Set LAB_CONTROLS=1 for the control experiment") }
        let lab = GameplayLab(name: "control-helper", testClosure: { _ in })
        let names = ["first-time", "casual", "intermediate", "ripper", "barrel-specialist"]
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        for (set, seeds) in [("tuning", GameplayLab.tuningSeeds), ("held-out", GameplayLab.heldOutSeeds)] {
            for p in GameplayLab.profiles where names.contains(p.name) {
                for seed in seeds { for right in [false, true] { for goofy in [false, true] {
                    for flag in ["default", "no-sustained", "air-rotate", "barrel-drag"] {
                        let w = try XCTUnwrap(lab.design.trestles(seed: seed, right: right))
                        let content = try lab.content.riding(lab.boards["shortboard"]!, wave: w)
                        let options = FreeOptions(contextManeuvers: true, sustainedTurn: flag != "no-sustained", airRotate: flag == "air-rotate", barrelDrag: flag == "barrel-drag")
                        let sim = try FreeSim(content: content, wave: w, options: options)
                        var thumb = GameplayLab.Thumb(content.free.input, mirror: right)
                        let profileSeed = p.name.utf8.reduce(UInt64(w.heightMm * 10 / 3048)) { $0 &* 31 &+ UInt64($1) }
                        var rng = LabRand(UInt64(abs(seed)) &* 6364136223846793005 &+ profileSeed)
                        var result = Result(set: set, profile: p.name, flag: flag, stance: goofy ? "goofy" : "regular", wave: right ? "right" : "left", seed: seed)
                        thumb.press()
                        while sim.st.mode != .done && sim.st.tick < 120 * sim.hz {
                            let view = lab.view(sim)
                            if view.t % p.reactTicks == 0 { p.act(view, &thumb, &rng) }
                            let input = thumb.sample()
                            if sim.st.mode == .air && ManeuverContext.airSpin(steer: input.thumb != 0 ? input.steer : nil) != 0 { result.spinTicks += 1 }
                            let events = sim.step(input)
                            for event in events {
                                switch event.type {
                                case "trick_hit": if event.name == "power carve" { result.powerCarves += 1 }
                                case "air_started": result.airs += 1
                                case "air_landed": result.airLands += 1
                                case "tube_entered": result.tubes += 1
                                case "tube_exited": result.tubeExits += 1; if let depth = event.values["depthQ10"] { result.depthSum += depth; result.depthSamples += 1 }
                                case "tube_fall": result.tubeFalls += 1
                                case "fell": result.falls += 1
                                default: break
                                }
                            }
                        }
                        XCTAssertEqual(sim.st.mode, .done, "ride exceeded 120 seconds")
                        result.pumps = sim.st.nPumps; result.checksum = sim.checksum()
                        print("CONTROL-LAB " + String(decoding: try encoder.encode(result), as: UTF8.self))
                    }
                } } }
            }
        }
    }
}
