import XCTest
@testable import SurfCore

/// Barrel anticipation (Jack 2026-12-12): the barrel is in the wave record before the ride, the phases come from where
/// the rider is against it, and a barrel can be made or missed by the line and speed the player chooses.
/// Driven through the phone's thumb reader. Prints FLOW| rows:
/// wave | script | outcome | forming at (s) with throw ETA (s) | approach at | entered | exited | missed reason | phases seen.
final class BarrelFlowTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))
    lazy var tuning = try! BarrelFlowTuning.load(Data(contentsOf: Self.repo.appendingPathComponent("data/barrel_flow.json")))

    struct Out {
        var outcome = "", entered = 0, exited = 0, fellTube = false, missed: [String] = [], phases: [String] = []
        var formingT: Double? = nil, formingEta: Double? = nil, approachT: Double? = nil, enteredT: Double? = nil
        var hollow = false, checksum: UInt32 = 0
    }

    static let rest = ThumbPoint(200, 600)

    /// Scripts read only what a player could see: the phase stands in for the player reading the water.
    func ride(_ wave: Wave, script: String, content c: SurfContent? = nil, options: FreeOptions = FreeOptions()) throws -> Out {
        let sim = try FreeSim(content: c ?? content, wave: wave, options: options)
        let t = PhoneThumb(sim)
        var flow = BarrelFlow(tuning: tuning)
        var o = Out()
        o.hollow = !sim.barrelZones.isEmpty
        t.touch(Self.rest)
        var cur = Self.rest
        func go(_ p: ThumbPoint, _ ticks: Int = 6) { if abs(p.x - cur.x) > 3 || abs(p.y - cur.y) > 3 { t.move(to: p, ticks: ticks); cur = p } }
        for _ in 0..<(60 * 150) where !t.done {
            let inTube = sim.st.inTube != 0, ph = flow.phase
            let off = Double(idiv(sim.st.hF, 64) - sim.tubeSweet)
            let balance = ThumbPoint(200 + max(-60, min(60, off * 0.6)), 600)
            let reading = ph == .forming || ph == .approach
            if t.queued.isEmpty {
                switch script {
                case "reader":      // sees it forming, sits back (brake) to let it come to them, then balances inside
                    go(inTube ? balance : reading ? ThumbPoint(200 - max(-40, min(40, off * 0.4)), 690) : Self.rest, 8)
                case "outrun":      // ignores it and races down the line (thumb down the face, pumping speed)
                    go(reading && !inTube ? ThumbPoint(sim.st.tick % 40 < 20 ? 170 : 230, 600) : inTube ? balance : Self.rest, 10)
                case "high":        // climbs to the top of the wall as it throws and keeps pushing up (wrong line)
                    go(reading || inTube ? ThumbPoint(130, 600) : Self.rest, 8)
                case "behind":      // turns back into the white water as it forms (falls behind it)
                    go(reading && !inTube ? ThumbPoint(120, 690) : inTube ? balance : Self.rest, 8)
                default: go(inTube ? balance : Self.rest)   // neutral thumb, balances once covered
                }
            }
            let ev = t.tick()
            flow.step(sim, ev)
            if ProcessInfo.processInfo.environment["FLOW_TRACE"] != nil && sim.st.tick % 15 == 0 && (flow.phase != .normal) {
                print("TRACE| \(script) t=\(String(format: "%.2f", Double(sim.st.tick) / 60)) \(flow.phase.name) gap=\(unitsToMm(sim.st.s - sim.st.foam)) cover=\(unitsToMm(sim.barrelLength)) h=\(idiv(sim.st.hF, 64)) sweet=\(sim.tubeSweet) v=\(sim.st.v) peel=\(sim.st.peelMmps) in=\(sim.st.inTube) pull=\(sim.barrelPullingIn) eta=\(flow.entryEtaTicks ?? -1)")
            }
            let tt = Double(sim.st.tick) / 60
            if o.phases.last != flow.phase.name { o.phases.append(flow.phase.name) }
            if flow.phase == .forming && o.formingT == nil { o.formingT = tt; o.formingEta = flow.throwEtaTicks.map { Double($0) / 60 } }
            if flow.phase == .approach && o.approachT == nil { o.approachT = tt }
            if flow.phase == .missed && flow.phaseTicks == 0 { o.missed.append(flow.missReason) }
            for e in ev {
                if e.type == "tube_entered" { o.entered += 1; if o.enteredT == nil { o.enteredT = tt } }
                if e.type == "tube_exited" { o.exited += 1 }
                if e.type == "tube_fall" { o.fellTube = true }
            }
        }
        o.outcome = sim.outcome
        o.checksum = sim.checksum()
        return o
    }

    func f(_ d: Double?) -> String { d.map { String(format: "%.1f", $0) } ?? "-" }

    func hollowWaves() throws -> [(String, Wave)] {
        var w: [(String, Wave)] = []
        for seed in [11, 12, 13, 14, 15, 16] {
            w.append(("R10 s\(seed)", try XCTUnwrap(WaveDesign.compose(design, seed: seed, heightMm: 3000, tier: "set", condition: "clean_overhead", personality: "lowers_right_hollow"))))
            w.append(("L9 s\(seed)", try XCTUnwrap(WaveDesign.compose(design, seed: seed, heightMm: 2700, tier: "set", condition: "clean_overhead", personality: "lowers_left_hollow"))))
        }
        return w
    }

    func testFlowTable() throws {
        var sum: [String: (rides: Int, in: Int, made: Int, fell: Int, missed: [String: Int], lead: Double, nLead: Int)] = [:]
        for (name, w) in try hollowWaves() {
            for s in ["neutral", "reader", "outrun", "high", "behind"] {
                let o = try ride(w, script: s)
                print("FLOW| \(name) | \(s) | \(o.outcome) | forming \(f(o.formingT)) eta \(f(o.formingEta)) | approach \(f(o.approachT)) | in \(f(o.enteredT)) \(o.entered)/\(o.exited) | missed \(o.missed.joined(separator: ",")) | \(o.phases.joined(separator: ">"))")
                guard o.hollow else { continue }
                var a = sum[s] ?? (0, 0, 0, 0, [:], 0, 0)
                a.rides += 1; a.in += o.entered > 0 ? 1 : 0; a.made += o.exited; a.fell += o.fellTube ? 1 : 0
                for m in o.missed { a.missed[m, default: 0] += 1 }
                if let ft = o.formingT, let et = o.enteredT, et > ft { a.lead += et - ft; a.nLead += 1 }
                sum[s] = a
            }
        }
        for (s, a) in sum.sorted(by: { $0.key < $1.key }) {
            print("FLOWSUM| \(s) | rides \(a.rides) | got in \(a.in) | made \(a.made) | thrown \(a.fell) | missed \(a.missed.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", ")) | mean forming->entry \(f(a.nLead > 0 ? a.lead / Double(a.nLead) : nil)) s")
        }
        let reader = try XCTUnwrap(sum["reader"]), outrun = try XCTUnwrap(sum["outrun"])
        XCTAssertEqual(reader.in, reader.rides, "a rider who reads the barrel forming and sits back for it gets in every time")
        XCTAssertGreaterThan(reader.made, reader.rides / 2, "and mostly rides it out")
        XCTAssertLessThan(outrun.in, outrun.rides, "racing down the line past a forming barrel can miss it")
        XCTAssertGreaterThan(outrun.missed["outran", default: 0], 0, "and the miss is reported as outrunning it")
        let high = try XCTUnwrap(sum["high"]), neutral = try XCTUnwrap(sum["neutral"])
        XCTAssertLessThan(high.made, high.rides / 2, "pushing up into the lip as it throws is mostly not ridden out")
        XCTAssertGreaterThan(high.missed["line", default: 0], 0, "and a miss from the top of the wall is reported as the line")
        XCTAssertLessThan(neutral.in, neutral.rides, "a thumb that does nothing is not pulled into every barrel")
        // Readable early: the barrel reads as forming well before the rider is in it (Jack: about 2-4 s).
        XCTAssertGreaterThanOrEqual(reader.lead / Double(max(1, reader.nLead)), 2.0, "forming shows at least 2 s before entry on average")
    }

    /// The phases never touch the rules: the same thumb gives the same checksum with or without the tracker.
    func testFlowIsReadOnly() throws {
        let (_, w) = try hollowWaves()[0]
        let a = try ride(w, script: "reader"), b = try ride(w, script: "reader")
        XCTAssertEqual(a.checksum, b.checksum)
        let sim = try FreeSim(content: content, wave: w, options: FreeOptions())
        var flow = BarrelFlow(tuning: tuning)
        let ref = try FreeSim(content: content, wave: w, options: FreeOptions())
        for _ in 0..<(60 * 20) where sim.st.mode != .done {
            let inp = FreeInput(steer: 0, thumb: 1)
            let ev = sim.step(inp); _ = ref.step(inp)
            flow.step(sim, ev)
        }
        XCTAssertEqual(sim.checksum(), ref.checksum())
    }

    /// The forecast agrees with the rules: the white water forecast `n` ticks ahead is where the rules put it.
    func testForecastMatchesRules() throws {
        let (_, w) = try hollowWaves()[1]
        let sim = try FreeSim(content: content, wave: w, options: FreeOptions())
        let at0 = sim.foamAfter(240)
        for _ in 0..<240 { sim.step(FreeInput(steer: 0, thumb: 1)) }
        if sim.st.mode != .done { XCTAssertEqual(at0, sim.st.foam) }
    }
}
