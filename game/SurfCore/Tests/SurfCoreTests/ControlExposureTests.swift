import XCTest
import Foundation
@testable import SurfCore

/// Targeted screen-point gestures, never commands injected into the simulation.
/// These are controlled exposures, not estimates of real players' behavior.
final class ControlExposureTests: XCTestCase {
    struct Record: Codable {
        var set: String, profile: String, scenario: String, flag: String, stance: String, wave: String
        var seed: Int, attempted = 0, swipes = 0, bottomTurns = 0, powerCarves = 0
        var pumps = 0, airs = 0, landed = 0, spinTicks = 0, spinUnits = 0, appliedTicks = 0, appliedUnits = 0
        var airRotationArea = 0, checksum: UInt32 = 0
    }

    func testGestureExposures() throws {
        guard ProcessInfo.processInfo.environment["LAB_EXPOSURE"] == "1" else { throw XCTSkip("Set LAB_EXPOSURE=1 to run gesture exposures") }
        let lab = GameplayLab(name: "exposure-helper", testClosure: { _ in })
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        for (set, seeds) in [("tuning", GameplayLab.tuningSeeds), ("held-out", GameplayLab.heldOutSeeds)] {
            for profile in ["first-time", "casual", "experienced"] {
                for scenario in ["held-turn", "pump", "air-drift"] {
                    if scenario == "air-drift" && profile == "experienced" { continue }
                    for seed in seeds { for right in [false, true] { for goofy in [false, true] {
                        for enabled in [false, true] {
                            let wave = try XCTUnwrap(lab.design.trestles(seed: seed, right: right))
                            let ridden = try lab.content.riding(lab.boards["shortboard"]!, wave: wave)
                            let options = FreeOptions(contextManeuvers: true, sustainedTurn: scenario == "air-drift" ? true : enabled, airRotate: scenario == "air-drift" && enabled)
                            let sim = try FreeSim(content: ridden, wave: wave, options: options)
                            var thumb = GameplayLab.Thumb(ridden.free.input, mirror: right)
                            var out = Record(set: set, profile: profile, scenario: scenario, flag: enabled ? "on" : "off", stance: goofy ? "goofy" : "regular", wave: right ? "right" : "left", seed: seed)
                            var actionTick = -1, airTick = -1
                            thumb.press()
                            while sim.st.mode != .done && sim.st.tick < 60 * 55 {
                                let v = lab.view(sim)
                                if scenario == "pump" {
                                    // Slow continuous S-turns with no lift; different player cadences.
                                    let half = profile == "first-time" ? 36 : profile == "casual" ? 28 : 20
                                    thumb.maxPtPerTick = profile == "first-time" ? 3 : profile == "casual" ? 5 : 8
                                    thumb.aim((v.t / half) % 2 == 0 ? -65 : 65)
                                } else if scenario == "held-turn" {
                                    if actionTick < 0 {
                                        if v.h < 330 && v.riding && !v.covered {
                                            thumb.lift(); thumb.press(at: ThumbPoint(75, 620)); actionTick = v.t; out.attempted += 1
                                            for i in 1...6 { thumb.script.append(ThumbPoint(75 + 45 * Double(i), 620)) }
                                            thumb.target = ThumbPoint(345, 620)
                                        } else { thumb.maxPtPerTick = 7; thumb.aim(80) }
                                    } else if v.t > actionTick + 35 { thumb.aim(0) }
                                } else {
                                    if actionTick < 0 {
                                        if v.h >= 760 && v.climbing && v.riding && !v.covered {
                                            thumb.lift(); thumb.press(at: ThumbPoint(175, 620)); actionTick = v.t; out.attempted += 1
                                            for i in 1...4 { thumb.script.append(ThumbPoint(175, 620 - 45 * Double(i))) }
                                            thumb.target = ThumbPoint(175, 440)
                                        } else { thumb.maxPtPerTick = 8; thumb.aim(-80) }
                                    } else if sim.st.mode == .air {
                                        if airTick < 0 { airTick = v.t }
                                        // Let the reader's post-flick follow finish, then a modest lateral drift.
                                        let drift = profile == "first-time" ? 65.0 : 48.0
                                        if v.t - airTick > 10 { thumb.aim(drift - 20, -180); thumb.maxPtPerTick = 5 }
                                    }
                                }
                                let inp = thumb.sample()
                                if inp.swipe != 0 { out.swipes += 1 }
                                if sim.st.mode == .air {
                                    let spin = ManeuverContext.airSpin(steer: inp.thumb != 0 ? inp.steer : nil)
                                    if spin != 0 {
                                        out.spinTicks += 1; out.spinUnits += spin
                                        if enabled && scenario == "air-drift" { out.appliedTicks += 1; out.appliedUnits += spin }
                                    }
                                }
                                let wasAir = sim.st.mode == .air
                                let events = sim.step(inp)
                                if wasAir && sim.st.mode == .air { out.airRotationArea += sim.st.rot }
                                for e in events {
                                    if e.type == "trick_started" && e.name == "bottom turn" { out.bottomTurns += 1 }
                                    if e.type == "trick_hit" && e.name == "power carve" { out.powerCarves += 1 }
                                    if e.type == "air_started" { out.airs += 1 }
                                    if e.type == "air_landed" { out.landed += 1 }
                                }
                            }
                            out.pumps = sim.st.nPumps; out.checksum = sim.checksum()
                            if scenario == "held-turn" {
                                XCTAssertGreaterThan(out.bottomTurns, 0, "held gesture must reach a bottom turn")
                                if enabled { XCTAssertGreaterThan(out.powerCarves, 0, "held gesture must exercise sustained turn") }
                            }
                            if scenario == "air-drift" {
                                XCTAssertGreaterThan(out.airs, 0, "up swipe must reach an air")
                                XCTAssertGreaterThan(out.spinTicks, 0, "airborne drift must cross the dead band")
                            }
                            print("CONTROL-EXPOSURE " + String(decoding: try encoder.encode(out), as: UTF8.self))
                        }
                    } } }
                }
            }
        }
    }
}
