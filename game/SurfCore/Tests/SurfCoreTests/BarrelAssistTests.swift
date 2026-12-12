import XCTest
@testable import SurfCore

/// Barrel experience overhaul (Jack 2026-12-10): every case is driven through the phone's thumb reader.
/// Prints BARREL| rows: wave | script | rules | outcome | barrels entered / exited scored / spat unscored |
/// longest covered s | deepest m behind the mouth | tube points | judged score | fall reason.
final class BarrelAssistTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var judgeData = try! JudgeData.load(Self.repo.appendingPathComponent("data/trick_scoring.json"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var newport = try! WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
    static let waves: [(String, Int)] = [("newport", 6), ("newport", 8), ("barrel_first", 8), ("double_barrel", 11), ("showcase_barrels", 11)]

    func wave(shape: String, ft: Int, seed: Int) -> Wave {
        let mm = ft * 3048 / 10 / 100 * 100
        if shape == "newport" { return WaveGen.generate(breakId: "newport", gen: newport.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: mm) }
        return WaveDesign.compose(design, seed: seed, heightMm: mm, tier: "set", condition: "clean_overhead", personality: shape)
    }

    struct Out { var outcome = "", entered = 0, scored = 0, spat = 0, longest = 0, deepestMm = 0, tubeMilli = 0, judged = 0, why = "" }

    func ride(_ path: String, ft: Int, seed: Int, script: String, _ opt: FreeOptions) throws -> Out {
        let wave = wave(shape: path, ft: ft, seed: seed)
        let sim = try FreeSim(content: content, wave: wave, options: opt)
        let judge = RideJudge(data: judgeData, wave: wave, tierSpeeds: content.free.tierSpeedMmps, assisted: sim.pocketDriveOn)
        let t = PhoneThumb(sim)
        var o = Out()
        let rest = ThumbPoint(200, 600)
        if script != "hands-off" { t.touch(rest) }
        var cur = rest
        func go(_ p: ThumbPoint) { if p != cur { t.move(to: p, ticks: 8); cur = p } }
        for _ in 0..<(60 * 120) where !t.done {
            let inTube = sim.st.inTube != 0
            let barrel = unitsToMm(sim.barrelLength), gap = t.gapMm
            let ahead = barrel > 0 && gap > barrel && gap < barrel + 6000
            if t.queued.isEmpty {
                switch script {
                case "stall-in": go(ahead ? ThumbPoint(200, 690) : rest)                       // brake ahead of the section, neutral inside
                case "deep": go(ahead || inTube ? ThumbPoint(200, inTube ? 660 : 690) : rest)  // hold some brake inside
                case "full-brake": go(ahead || inTube ? ThumbPoint(200, 720) : rest)
                case "run-out": go(ahead ? ThumbPoint(200, 690) : inTube && sim.st.tubeT > 60 ? ThumbPoint(260, 600) : rest)
                case "high-line": go(ahead ? ThumbPoint(200, 690) : inTube ? ThumbPoint(140, 600) : rest)           // a carving amount of up-steer
                case "push-roof": go(ahead ? ThumbPoint(200, 690) : inTube ? ThumbPoint(70, 600) : rest)            // hard up into the roof
                case "carver": go(ThumbPoint(200 + (sim.st.tick / 45 % 2 == 0 ? 56.0 : -56.0), 600))
                case "flick-inside":                                                              // a right flick under the lip, then back to rest
                    if inTube && sim.st.tubeT == 30 { t.move(to: ThumbPoint(350, 600), ticks: 4); t.hold(10); t.move(to: rest, ticks: 8) }
                default: break                                                                 // neutral, hands-off
                }
            }
            let ev = t.tick()
            judge.observe(sim.st, ev)
            for e in ev {
                if e.type == "tube_entered" { o.entered += 1 }
                if e.type == "tube_exited" { if (e.values["passive"] ?? 0) != 0 { o.spat += 1 } else { o.scored += 1; o.tubeMilli += e.pointsMilli ?? 0 }; o.longest = max(o.longest, e.values["ticks"] ?? 0) }
                if e.type == "tube_fall" { o.why = e.text ?? ""; o.longest = max(o.longest, sim.st.tubeT) }
            }
            if sim.st.inTube != 0 { o.deepestMm = max(o.deepestMm, unitsToMm(sim.st.foam + sim.barrelLength - sim.st.s)) }
        }
        o.outcome = sim.outcome; o.judged = judge.scoreMilli
        return o
    }

    func testBarrelTable() throws {
        let scripts = ["hands-off", "neutral", "stall-in", "deep", "full-brake", "run-out", "high-line", "push-roof", "flick-inside", "carver"]
        var falls: [String: Int] = [:]
        for (path, ft) in Self.waves {
            for seed in [10, 11, 70001] {
                for s in scripts {
                    for (name, opt) in [("build5", FreeOptions(assistedBarrel: false)), ("assist", FreeOptions(freeMovement: false))] {
                        let o = try ride(path, ft: ft, seed: seed, script: s, opt)
                        print("BARREL| \(path) \(ft)ft s\(seed) | \(s) | \(name) | \(o.outcome) | \(o.entered)/\(o.scored)/\(o.spat) | \(String(format: "%.1f", Double(o.longest) / 60)) s | \(String(format: "%.1f", Double(o.deepestMm) / 1000)) m | \(o.tubeMilli) | \(String(format: "%.2f", Double(o.judged) / 1000)) | \(o.why)")
                        if name == "assist" && o.outcome == "fall_tube" { falls[s + ":" + o.why, default: 0] += 1 }
                        if name == "assist" && ["neutral", "stall-in", "run-out", "hands-off", "high-line", "carver"].contains(s) {
                            XCTAssertNotEqual(o.outcome, "fall_tube", "\(path) \(ft)ft s\(seed) \(s): an ordinary barrel does not end the ride (\(o.why))")
                        }
                        if name == "assist" { XCTAssertNotEqual(o.why, "low", "nothing lands on a rider low in the trough") }
                    }
                }
            }
        }
        print("BARRELFALLS| \(falls.sorted { $0.key < $1.key })")
    }
}
