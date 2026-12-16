import XCTest
@testable import SurfCore

/// Barrel under free movement (Jack 2026-12-11): super easy to pull in, the challenge is holding the board against
/// the water running up the wall. Driven through the phone's thumb reader.
/// Prints BAL| rows: wave | script | outcome | barrels entered/exited | longest covered s | tube points | fall reason.
final class BarrelBalanceTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))

    struct Out { var outcome = "", entered = 0, exited = 0, longest = 0, tubeMilli = 0, why = "", hollow = false, maxTrack = 0 }

    func ride(_ wave: Wave, script: String) throws -> Out {
        let sim = try FreeSim(content: content, wave: wave, options: FreeOptions())
        let t = PhoneThumb(sim)
        var o = Out()
        o.hollow = sim.sections.contains { $0.barrel > 0 }
        let rest = ThumbPoint(200, 600)
        t.touch(rest)
        var cur = rest
        func go(_ p: ThumbPoint, _ ticks: Int = 6) { if abs(p.x - cur.x) > 3 || abs(p.y - cur.y) > 3 { t.move(to: p, ticks: ticks); cur = p } }
        for _ in 0..<(60 * 150) where !t.done {
            let inTube = sim.st.inTube != 0
            if t.queued.isEmpty {
                let off = Double(idiv(sim.st.hF, 64) - sim.tubeSweet)
                switch script {
                case "balance": go(inTube ? ThumbPoint(200 + max(-60, min(60, off * 0.6)), 600) : rest)   // hold the line: thumb goes against the lift
                case "late": go(inTube && off > 90 ? ThumbPoint(250, 600) : rest, 10)                     // only reacts when it is nearly too late
                case "high-entry":                                                                        // rides a high line into the barrel, then balances
                    let ahead = sim.barrelLength > 0 || sim.hollowAhead().map { unitsToMm($0.distance) < 12000 } == true
                    go(inTube ? ThumbPoint(200 + max(-60, min(60, off * 0.6)), 600) : ahead && idiv(sim.st.hF, 64) < 800 ? ThumbPoint(150, 600) : rest)
                case "high-rest":                                                                         // high line in, then a resting thumb
                    let ahead = sim.barrelLength > 0 || sim.hollowAhead().map { unitsToMm($0.distance) < 12000 } == true
                    go(!inTube && ahead && idiv(sim.st.hF, 64) < 800 ? ThumbPoint(150, 600) : rest)
                case "hold-down": go(inTube ? ThumbPoint(250, 600) : rest)                                // leans down the whole way: runs out early
                case "hold-up": go(inTube ? ThumbPoint(150, 600) : rest)
                case "track":                                                                            // works the thumb side to side under the lip
                    go(inTube ? ThumbPoint((sim.st.tubeT / 15) % 2 == 0 ? 175 : 225, 600) : rest, 4)
                default: break                                                                            // neutral
                }
            }
            o.maxTrack = max(o.maxTrack, sim.st.tubeTrack)
            for e in t.tick() {
                if e.type == "tube_entered" { o.entered += 1 }
                if e.type == "tube_exited" { o.exited += 1; o.tubeMilli += e.pointsMilli ?? 0; o.longest = max(o.longest, e.values["ticks"] ?? 0) }
                if e.type == "tube_fall" { o.why = e.text ?? ""; o.longest = max(o.longest, sim.st.tubeT) }
            }
        }
        o.outcome = sim.outcome
        return o
    }

    func testBalanceTable() throws {
        var waves: [(String, Wave)] = []
        for seed in [11, 12, 13, 14, 15, 16] {
            waves.append(("hollowR s\(seed)", try XCTUnwrap(WaveDesign.compose(design, seed: seed, heightMm: 3000, tier: "set", condition: "clean_overhead", personality: "lowers_right_hollow"))))
            waves.append(("hollowL s\(seed)", try XCTUnwrap(WaveDesign.compose(design, seed: seed, heightMm: 2700, tier: "set", condition: "clean_overhead", personality: "lowers_left_hollow"))))
        }
        var n: [String: (rides: Int, entered: Int, made: Int, fell: Int, ticks: Int, pts: Int)] = [:]
        for (name, w) in waves {
            for s in ["neutral", "balance", "late", "high-entry", "high-rest", "hold-down", "hold-up", "track"] {
                let o = try ride(w, script: s)
                print("BAL| \(name) \(o.hollow ? "hollow" : "open") | \(s) | \(o.outcome) | \(o.entered)/\(o.exited) | \(String(format: "%.1f", Double(o.longest) / 60)) s | \(o.tubeMilli) | \(o.why)")
                // Nobody is thrown while still settling in: a fall takes at least 2 s covered unless the thumb leans up the wall.
                // Tracking (game-2.3.0): a resting thumb does no side-to-side work, so it gets no help against the lift.
                if s == "neutral" { XCTAssertEqual(o.maxTrack, 0, "\(name): a still thumb must not count as tracking") }
                if o.outcome == "fall_tube" && s != "hold-up" { XCTAssertGreaterThanOrEqual(o.longest, 120, "\(name) \(s): thrown after \(o.longest) ticks covered") }
                guard o.hollow else { continue }
                var a = n[s] ?? (0, 0, 0, 0, 0, 0)
                a.rides += 1; a.entered += o.entered > 0 ? 1 : 0; a.made += o.exited; a.fell += o.outcome == "fall_tube" ? 1 : 0; a.ticks += o.longest; a.pts += o.tubeMilli
                n[s] = a
            }
        }
        for (s, a) in n.sorted(by: { $0.key < $1.key }) {
            print("BALSUM| \(s) | rides \(a.rides) | pulled in \(a.entered) | barrels made \(a.made) | thrown \(a.fell) | mean longest \(String(format: "%.1f", Double(a.ticks) / 60 / Double(max(1, a.rides)))) s | pts \(a.pts / max(1, a.rides))")
        }
        let neutral = try XCTUnwrap(n["neutral"]), bal = try XCTUnwrap(n["balance"]), up = try XCTUnwrap(n["hold-up"])
        // Barrel anticipation (2026-12-12, game-2.2.0): the pull-in only takes a rider who is in the entry window (close to
        // the throwing lip, near the barrel's line), so barrels can be missed; a resting thumb still gets most of them.
        XCTAssertGreaterThanOrEqual(neutral.entered * 2, neutral.rides, "a resting thumb still gets at least half the barrels")
        XCTAssertEqual(bal.fell, 0, "holding the board against the lift rides every barrel out")
        let hiIn = try XCTUnwrap(n["high-entry"])
        XCTAssertEqual(hiIn.fell, 0, "coming in from a high line and then balancing is never thrown (no false wipeout at the pull-in)")
        XCTAssertGreaterThan(up.fell, up.rides / 2, "leaning up the wall is thrown over")
        XCTAssertGreaterThan(bal.pts, neutral.pts, "balancing pays more than a neutral thumb")
        let track = try XCTUnwrap(n["track"])
        XCTAssertLessThanOrEqual(track.fell, neutral.fell, "working the thumb side to side is never worse than a still thumb")
    }
}
