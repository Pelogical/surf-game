// Scratch bench (not for merge): wave pacing on composed waves (wave_design.json, PR 43 numbers) with and without
// FreeOptions.pacing. PACEC| lines.
import XCTest
import Foundation
@testable import SurfCore

final class PacingComposedTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var D = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))

    struct R { var outcome = ""; var seconds = 0.0; var react = 0.0; var minGapFast = 1e9; var maxPeel = 0; var vMin = 99.0; var n = 0 }

    func ride(_ w: Wave, board: String, options: FreeOptions, bot: RideBots.Bot) throws -> R {
        let sim = try FreeSim(content: try content.riding(boards[board]!, wave: w), wave: w, options: options)
        var r = R()
        for t in 0..<(90 * sim.hz) where sim.st.mode != .done {
            _ = sim.step(bot(sim, t))
            if sim.st.mode != .done && t > 2 * sim.hz {
                let gap = Double(unitsToMm(sim.st.s - sim.st.foam)) / 1000, peel = Double(sim.st.peelMmps) / 1000
                r.react += gap / max(0.5, peel); r.n += 1
                r.maxPeel = max(r.maxPeel, sim.st.peelMmps)
                if sim.st.peelMmps > 10000 { r.minGapFast = min(r.minGapFast, gap) }
                if sim.st.inTube == 0 && sim.st.mode == .ride { r.vMin = min(r.vMin, Double(sim.st.v) / 1000) }
            }
        }
        r.react /= Double(max(1, r.n)); r.outcome = sim.outcome; r.seconds = Double(sim.st.tick) / Double(sim.hz)
        return r
    }

    func testPrintComposedPacing() throws {
        print("PACEC| ft | condition | tier | board | player | outcomes drive -> paced | react s | max peel m/s | min gap at peel>10 m/s | min trim v")
        for ft in [4, 6, 8, 10, 12] {
            let mm = ft * 3048 / 10
            for (cond, tier) in [("clean_overhead", "ordinary"), ("glassy_morning", "ordinary"), ("fast_runners", "set"), ("dream_barrels", "exceptional")] {
                for b in ["shortboard", "longboard", "gun"] {
                    for bn in ["thumb-still", "beginner", "releaser", "carver", "ripper"] {
                        var a: [R] = [], p: [R] = []
                        for seed in [7001, 7002, 7003, 7004] {
                            let w = WaveDesign.compose(D, seed: seed, heightMm: mm, tier: tier, condition: cond)
                            a.append(try ride(w, board: b, options: FreeOptions(), bot: RideBots.named(bn)))
                            p.append(try ride(w, board: b, options: FreeOptions(pacing: true), bot: RideBots.named(bn)))
                        }
                        func oc(_ x: [R]) -> String { x.map { String($0.outcome.prefix(4)) }.joined(separator: ",") }
                        let react = p.map(\.react).reduce(0, +) / Double(p.count)
                        let gap = p.map(\.minGapFast).min()!, peel = p.map(\.maxPeel).max()!, vmin = p.map(\.vMin).min()!
                        print(String(format: "PACEC| %d | %@ | %@ | %@ | %@ | %@ -> %@ | %.2f | %.1f | %@ | %.1f", ft, cond, tier, b, bn, oc(a), oc(p), react,
                                     Double(peel) / 1000, gap > 1e8 ? "-" : String(format: "%.1f", gap), vmin))
                    }
                }
            }
        }
    }
}
