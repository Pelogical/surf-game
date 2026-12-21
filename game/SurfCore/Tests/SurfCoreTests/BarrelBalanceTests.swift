import XCTest
@testable import SurfCore

/// Barrel under free movement (Jack 2026-12-11): super easy to pull in, the challenge is holding the board against
/// the water running up the wall. Driven through the phone's thumb reader. game-2.3.0 (Jack 2026-12-16): the pull only
/// ever goes up, at a random strength that changes while covered, and the rider falls if too high or too low.
/// Prints BAL| rows: wave | script | outcome | barrels entered/exited | longest covered s | tube points | fall reason.
final class BarrelBalanceTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))

    struct Out { var outcome = "", entered = 0, exited = 0, longest = 0, tubeMilli = 0, why = "", hollow = false }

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
                case "hold-down": go(inTube ? ThumbPoint(250, 600) : rest)                                // leans part way down the whole way
                case "hold-up": go(inTube ? ThumbPoint(150, 600) : rest)
                case "slam-down": go(inTube ? ThumbPoint(305, 600) : rest)                                // full down the whole way: too low, the lip lands on you
                case "balance-full":                                                                      // holds the line using the thumb's whole range
                    go(inTube ? ThumbPoint(200 + max(-100, min(100, off * 1.2)), 600) : rest, 4)
                default: break                                                                            // neutral
                }
            }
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
        var lowFell: [String: Int] = [:]
        for (name, w) in waves {
            for s in ["neutral", "balance", "balance-full", "late", "high-entry", "high-rest", "hold-down", "slam-down", "hold-up"] {
                let o = try ride(w, script: s)
                print("BAL| \(name) \(o.hollow ? "hollow" : "open") | \(s) | \(o.outcome) | \(o.entered)/\(o.exited) | \(String(format: "%.1f", Double(o.longest) / 60)) s | \(o.tubeMilli) | \(o.why)")
                // Nobody is thrown while still settling in: a fall takes at least 2 s covered unless the thumb is pinned to one side.
                if o.outcome == "fall_tube" && s != "hold-up" && s != "slam-down" { XCTAssertGreaterThanOrEqual(o.longest, 120, "\(name) \(s): thrown after \(o.longest) ticks covered") }
                guard o.hollow else { continue }
                var a = n[s] ?? (0, 0, 0, 0, 0, 0)
                if o.outcome == "fall_tube" && o.why == "low" { lowFell[s, default: 0] += 1 }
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
        // game-2.3.0: the pull's strongest surges need more than a light thumb; using the thumb's range rides every barrel out.
        let full = try XCTUnwrap(n["balance-full"])
        XCTAssertEqual(full.fell, 0, "holding the board against the pull with the whole thumb rides every barrel out")
        XCTAssertLessThan(bal.fell, neutral.fell, "even a light hold against the pull beats a still thumb")
        let hiIn = try XCTUnwrap(n["high-entry"])
        XCTAssertEqual(hiIn.fell, 0, "coming in from a high line and then balancing is never thrown (no false wipeout at the pull-in)")
        XCTAssertGreaterThan(up.fell, up.rides / 2, "leaning up the wall is thrown over")
        XCTAssertGreaterThan(bal.pts, neutral.pts, "balancing pays more than a neutral thumb")
        // game-2.3.0: the pull only goes up, so a still thumb is carried up and thrown; and pushing too far down falls too.
        XCTAssertGreaterThan(neutral.fell, 0, "a still thumb gets no help against the pull")
        XCTAssertGreaterThan(lowFell["slam-down"] ?? 0, 0, "pushing all the way down the face falls low")
        XCTAssertEqual((lowFell["balance"] ?? 0) + (lowFell["balance-full"] ?? 0), 0, "balancing against the pull never falls low")
    }

    /// The pull's strength is random while covered (Jack 2026-12-16), stays inside the data's range, and is the same
    /// on a replay of the same ride.
    func testSurgesAreRandomBoundedAndReplayable() throws {
        let w = try XCTUnwrap(WaveDesign.compose(design, seed: 12, heightMm: 2700, tier: "set", condition: "clean_overhead", personality: "lowers_left_hollow"))
        func surges() throws -> [Int] {
            let sim = try FreeSim(content: content, wave: w, options: FreeOptions())
            let t = PhoneThumb(sim)
            t.touch(ThumbPoint(200, 600))
            var out: [Int] = []
            for _ in 0..<(60 * 150) where !t.done {
                if sim.st.inTube != 0 { out.append(sim.barrelSurgeQ10) }
                _ = t.tick()
            }
            return out
        }
        let a = try surges(), b = try surges()
        let B = try XCTUnwrap(try FreeSim(content: content, wave: w, options: FreeOptions()).bal, "balance barrel on by default")
        let lo = try XCTUnwrap(B.surgeMinQ10), hi = try XCTUnwrap(B.surgeMaxQ10)
        XCTAssertGreaterThan(a.count, 60, "covered for over a second")
        XCTAssertGreaterThanOrEqual(Set(a.map { $0 / 100 }).count, 3, "the pull changes strength while covered")
        XCTAssertTrue(a.allSatisfy { $0 >= lo && $0 <= hi }, "surges stay in \(lo)...\(hi)")
        XCTAssertEqual(a, b, "the same ride rides the same surges")
    }
}
