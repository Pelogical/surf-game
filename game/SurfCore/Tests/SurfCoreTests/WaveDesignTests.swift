// Wave design: the Swift composer must reproduce tools/wavedesign/wavedesign.mjs seed for seed, every composed wave must
// load and ride in FreeSim, and the seeded harness prints how bots on every board ride the new waves by size.
import XCTest
import Foundation
@testable import SurfCore

final class WaveDesignTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var D = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))
    lazy var fx = try! JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/wavedesign/cases.json"))) as! [String: Any]

    func decodeWave(_ o: Any) throws -> Wave { try JSONDecoder().decode(Wave.self, from: JSONSerialization.data(withJSONObject: o)) }

    func same(_ got: Wave, _ want: Wave, _ tag: String) {
        XCTAssertEqual(got.heightMm, want.heightMm, tag)
        XCTAssertEqual(got.lengthMm, want.lengthMm, tag)
        XCTAssertEqual(got.seed, want.seed, tag)
        XCTAssertEqual(got.design, want.design, tag)
        XCTAssertEqual(got.sections.count, want.sections.count, tag)
        for (a, b) in zip(got.sections, want.sections) {
            XCTAssertEqual([a.type, a.design ?? "-"], [b.type, b.design ?? "-"], tag)
            XCTAssertEqual([a.startMm, a.lengthMm, a.peelMmps, a.barrelMm ?? 0, a.sweetMm ?? 0, a.liftQ10 ?? 0, a.powerQ10 ?? 0],
                           [b.startMm, b.lengthMm, b.peelMmps, b.barrelMm ?? 0, b.sweetMm ?? 0, b.liftQ10 ?? 0, b.powerQ10 ?? 0], tag)
            XCTAssertEqual(a.pace, b.pace, tag)
        }
    }

    func testGoldenCasesMatchJavaScript() throws {
        XCTAssertEqual(fx["version"] as? String, D.version)
        let ms = fx["sectionMs"] as! [[NSNumber]]
        for (i, c) in (fx["cases"] as! [[String: Any]]).enumerated() {
            let seed = (c["seed"] as! NSNumber).intValue, h = (c["heightMm"] as! NSNumber).intValue
            let tier = c["tier"] as! String, cond = c["condition"] as! String
            let got = WaveDesign.compose(D, seed: seed, heightMm: h, tier: tier, condition: cond,
                                         peelPermille: (c["peelPermille"] as? NSNumber)?.intValue, closeout: c["closeout"] as? Bool ?? false)
            let tag = "case \(i) seed \(seed) \(cond) \(tier) \(h)"
            same(got, try decodeWave(c["wave"]!), tag)
            XCTAssertEqual(got.sections.map(WaveDesign.sectionMs), ms[i].map(\.intValue), tag)
        }
    }

    func testCuratedWavesMatchJavaScript() throws {
        let cur = fx["curated"] as! [String: Any]
        XCTAssertEqual(Set(cur.keys), Set(D.curated.keys))
        for (id, w) in cur { same(WaveDesign.curated(D, id)!, try decodeWave(w), id) }
        XCTAssertNil(WaveDesign.curated(D, "nope"))
    }

    func testDirectorMatchesJavaScript() throws {
        for d in fx["director"] as! [[String: Any]] {
            let seed = (d["seed"] as! NSNumber).intValue
            var dir = WaveDirector(cfg: D, seed: seed)
            for (i, p) in (d["plans"] as! [[String: String]]).enumerated() {
                let n = i + 1
                XCTAssertEqual(dir.plan(isSet: n % 5 == 0, streakSet: n % 7 == 0), WavePlan(tier: p["tier"]!, condition: p["condition"]!), "seed \(seed) wave \(n)")
            }
        }
    }

    /// The takeoff cutscene reads the first section (a hollow first section throws the lip over the drop).
    func testFirstSectionIsExposed() throws {
        let w = WaveDesign.compose(D, seed: 5, heightMm: 2700, tier: "set", condition: "hollow_offshore", personality: "barrel_first")
        XCTAssertEqual(w.firstSection?.design, "hollow")
        XCTAssertEqual(w.firstSection?.barrel, true)
        let o = WaveDesign.curated(D, "first_wave")!
        XCTAssertEqual(o.firstSection?.design, "open_wall")
        XCTAssertEqual(o.firstSection?.barrel, false)
    }

    /// Older records (no design fields) still decode, and encoding a WaveGen wave adds nothing (replays unchanged).
    func testOlderRecordsUnchanged() throws {
        let old = try SurfContent.loadWave(Self.repo.appendingPathComponent("data/waves/newport_rep.json"))
        XCTAssertNil(old.design)
        XCTAssertTrue(old.sections.allSatisfy { $0.design == nil && $0.liftQ10 == nil })
        let json = String(data: try JSONEncoder().encode(old), encoding: .utf8)!
        XCTAssertFalse(json.contains("design") || json.contains("liftQ10"))
    }

    // MARK: - Seeded harness

    typealias Bot = (FreeSim, Int) -> FreeInput
    /// Ordinary inputs only (AGENTS.md). Copied from WaveLifeTests (gameplay/wave-life); the core thread is moving them
    /// into a shared RideBots helper.
    static let bots: [(String, Bot)] = [
        ("hands-off", { _, _ in FreeInput() }),
        ("beginner", { sim, _ in FreeInput(steer: max(-70, min(70, (sim.st.h - 600) / 4)), thumb: 1) }),
        ("carver", { sim, _ in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 750
            return FreeInput(steer: down ? 70 : -70, thumb: 1)
        }),
        ("ripper", { sim, t in
            let down = sim.st.ang < 0 ? sim.st.h > 250 : sim.st.h > 700
            let hit = !down && sim.st.h > 600 && sim.st.ang > 100 && t % 90 < 3
            return FreeInput(steer: down ? 70 : -100, swipe: hit ? 2 : 0, thumb: 1)
        }),
    ]

    struct Run { let outcome: String; let seconds: Double; let foamSection: String?; let tubes: Int }

    func ride(_ w: Wave, board: String, bot: Bot, maxSeconds: Int = 90) throws -> Run {
        let ridden = try content.riding(boards[board]!, wave: w)
        let sim = try FreeSim(content: ridden, wave: w, options: FreeOptions())
        var tubes = 0, wasIn = false
        for t in 0..<(maxSeconds * sim.hz) where sim.st.mode != .done {
            _ = sim.step(bot(sim, t))
            if sim.st.inTube != 0 && !wasIn { tubes += 1 }
            wasIn = sim.st.inTube != 0
        }
        let sec = w.sections[sim.sectionAt(sim.st.s, sim.st.fSec)]
        return Run(outcome: sim.outcome, seconds: Double(sim.st.tick) / Double(sim.hz), foamSection: sim.outcome == "foam" ? (sec.design ?? sec.type) : nil, tubes: tubes)
    }

    /// Every composed wave loads into FreeSim and every ride ends; prints outcomes by size, board and bot
    /// (HARNESS| lines in the swift-core log). Mechanical validation only, not proof of feel.
    func testHarnessRidesComposedWaves() throws {
        let sizes = [1300, 1800, 2400, 3000, 3600]      // about 4, 6, 8, 10, 12 ft faces
        let tiers = ["ordinary", "ordinary", "set", "exceptional"]
        let conds = ["clean_overhead", "hollow_offshore", "glassy_morning", "fast_runners"]
        var foamBy: [String: Int] = [:]
        print("HARNESS| size board     bot        rides completed closeout foam fall_lip fall_tube  mean_s  tubes")
        for h in sizes {
            var waves: [Wave] = []
            for i in 0..<8 { waves.append(WaveDesign.compose(D, seed: 500 + i, heightMm: h, tier: tiers[i % 4], condition: conds[i % 4])) }
            for b in boards.classes.map(\.id) {
                for (name, bot) in Self.bots {
                    var n: [String: Int] = [:], secs = 0.0, tubes = 0
                    for w in waves {
                        let r = try ride(w, board: b, bot: bot)
                        XCTAssertNotEqual(r.outcome, "riding", "\(h) \(b) \(name) seed \(w.seed ?? 0): the ride ends")
                        n[r.outcome, default: 0] += 1; secs += r.seconds; tubes += r.tubes
                        if let f = r.foamSection, name != "hands-off" { foamBy[f, default: 0] += 1 }
                    }
                    let cols = ["completed", "closeout", "foam", "fall_lip", "fall_tube"].map { String(n[$0] ?? 0).padding(toLength: 8, withPad: " ", startingAt: 0) }.joined(separator: " ")
                    print("HARNESS| \(String(format: "%4.1f", Double(h) / 304.8)) \(b.padding(toLength: 10, withPad: " ", startingAt: 0)) \(name.padding(toLength: 10, withPad: " ", startingAt: 0)) \(waves.count)     \(cols) \(String(format: "%6.1f", secs / Double(waves.count)))  \(tubes)")
                }
            }
        }
        print("HARNESS| caught by the white water (surfing bots) by section: \(foamBy.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))")
    }

    /// Curated onboarding waves ride on every board; prints how long a hands-off rider lasts (the onboarding thread
    /// wants no hands-off wipeout before about 15 s on first_wave once wave life is on).
    func testCuratedWavesRide() throws {
        for id in D.curated.keys.sorted() {
            let w = WaveDesign.curated(D, id)!
            var line = "CURATED| \(id.padding(toLength: 18, withPad: " ", startingAt: 0)) \(String(format: "%4.1f", Double(w.heightMm) / 304.8)) ft"
            for b in ["shortboard", "fish", "longboard"] {
                let off = try ride(w, board: b, bot: Self.bots[0].1), beg = try ride(w, board: b, bot: Self.bots[1].1)
                XCTAssertNotEqual(beg.outcome, "riding", id)
                line += "  \(b): hands-off \(off.outcome) \(String(format: "%.1f", off.seconds))s beginner \(beg.outcome) \(String(format: "%.1f", beg.seconds))s"
            }
            print(line)
        }
    }
}
