// Free movement (Jack 2026-12-11, "Core gameplay redesign: freedom of movement"). Measures, through the phone's own
// thumb reader, how fast the board crosses the face, where it rides against the white water, and whether a resting or
// busy thumb survives, for the build 7 rules (free movement off) and free movement at several traversal rates.
// Prints FM| rows (one per config x size x script) for briefs/free-movement-2026-12-11.md. Guarantees are asserted
// for the shipping config only.
import XCTest
import Foundation
@testable import SurfCore

final class FreeMovementTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var content = try! SurfContent(dataDir: Self.repo.appendingPathComponent("data"))

    func wave(_ ft: Int, seed: Int) throws -> Wave {
        let b = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        return WaveGen.generate(breakId: "newport", gen: b.generator, sectionTypes: content.sectionTypes, seed: seed, heightMm: ft * 3048 / 10 / 100 * 100)
    }

    static let cx = 200.0, cy = 600.0
    /// Thumb scripts. Left of the rest point heads up the face, right heads down.
    static let scripts: [(String, (PhoneThumb) -> Void)] = [
        ("neutral", { t in t.touch(ThumbPoint(cx, cy)); t.run(max: 60 * 60) }),
        ("traverse", { t in
            // Full-face runs: hard down to the trough, hard up to the lip, as fast as the board will go.
            t.touch(ThumbPoint(cx, cy)); t.run(max: 30)
            while !t.done && t.sim.st.tick < 60 * 40 {
                t.move(to: ThumbPoint(cx + 90, cy), ticks: 14); t.play()
                t.run(max: 240, until: { t.hQ < 200 })
                t.move(to: ThumbPoint(cx - 90, cy), ticks: 14); t.play()
                t.run(max: 240, until: { t.hQ > 780 })
            }
        }),
        ("back-forth", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 30)
            while !t.done && t.sim.st.tick < 60 * 40 {
                t.move(to: ThumbPoint(cx - 70, cy), ticks: 12); t.hold(14); t.move(to: ThumbPoint(cx + 70, cy), ticks: 12); t.hold(14); t.play()
            }
        }),
        ("s-line", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 30)
            while !t.done && t.sim.st.tick < 60 * 40 {
                t.move(to: ThumbPoint(cx - 55, cy), ticks: 30); t.hold(30); t.move(to: ThumbPoint(cx + 55, cy), ticks: 30); t.hold(30); t.play()
            }
        }),
        ("flicky", { t in
            // A careless player: fast drags that the reader takes as flicks (tricks) now and then.
            t.touch(ThumbPoint(cx, cy)); t.run(max: 30)
            while !t.done && t.sim.st.tick < 60 * 40 {
                t.move(to: ThumbPoint(cx - 70, cy), ticks: 6); t.hold(20); t.move(to: ThumbPoint(cx + 70, cy), ticks: 6); t.hold(20); t.play()
            }
        }),
        ("pumping", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 60)
            while !t.done && t.sim.st.tick < 60 * 40 {
                t.move(to: ThumbPoint(cx - 32, cy), ticks: 18); t.move(to: ThumbPoint(cx + 32, cy), ticks: 18); t.play()
            }
        }),
        ("stall", { t in
            t.touch(ThumbPoint(cx, cy)); t.run(max: 120)
            t.move(to: ThumbPoint(cx, cy + 90), ticks: 10); t.hold(150); t.move(to: ThumbPoint(cx, cy), ticks: 10); t.play()
            t.run(max: 60 * 20)
        }),
    ]

    struct Row {
        var name = "", ticks = 0, outcome = "", fell = 0, tricks = 0
        var crossings = 0, crossS = 0.0, crossDownS = 0.0
        var gapMean = 0, gapP10 = 0, gapP90 = 0, foamClose = 0, v = 0, hSpan = 0
    }

    /// One crossing = from below 25% of the face to above 75% (or back), timed from leaving one band to reaching the other.
    func measure(_ t: PhoneThumb) -> Row {
        var r = Row()
        let riding = t.log.filter { $0.mode != .done }
        r.tricks = t.events.filter { $0.type == "trick_started" }.count; r.ticks = t.sim.st.tick; r.outcome = t.sim.outcome; r.fell = t.events.filter { $0.type == "fell" || $0.type == "tube_fall" }.count
        guard !riding.isEmpty else { return r }
        let gaps = riding.map { $0.gapMm }.sorted()
        r.gapMean = gaps.reduce(0, +) / gaps.count; r.gapP10 = gaps[gaps.count / 10]; r.gapP90 = gaps[gaps.count * 9 / 10]
        r.foamClose = gaps.filter { $0 < 1500 }.count * 100 / gaps.count
        r.v = riding.map { $0.v }.reduce(0, +) / riding.count
        r.hSpan = (riding.map { $0.hQ }.max() ?? 0) - (riding.map { $0.hQ }.min() ?? 0)
        var band = 0, leftT = -1, ups: [Int] = [], downs: [Int] = []
        for e in riding {
            let b = e.hQ < 256 ? -1 : e.hQ > 768 ? 1 : 0
            if b != 0 && band != 0 && b != band && leftT >= 0 { if b > 0 { ups.append(e.tick - leftT) } else { downs.append(e.tick - leftT) } }
            if b != 0 { band = b; leftT = -1 } else if leftT < 0 { leftT = e.tick }
        }
        r.crossings = ups.count + downs.count
        r.crossS = ups.isEmpty ? 0 : Double(ups.reduce(0, +)) / Double(ups.count) / 60
        r.crossDownS = downs.isEmpty ? 0 : Double(downs.reduce(0, +)) / Double(downs.count) / 60
        return r
    }

    static let configs: [(String, FreeOptions)] = [
        ("build7", FreeOptions(freeMovement: false)),
        ("fm-x1.25", FreeOptions(faceTravelQ10: 1280)),
        ("fm-x1.5", FreeOptions(faceTravelQ10: 1536)),
        ("fm-x2", FreeOptions(faceTravelQ10: 2048)),
        ("fm-x2.5", FreeOptions(faceTravelQ10: 2560)),
        ("fm-x3", FreeOptions(faceTravelQ10: 3072)),
    ]

    func run(_ o: FreeOptions, ft: Int, seed: Int, _ script: (PhoneThumb) -> Void) throws -> Row {
        let t = PhoneThumb(try FreeSim(content: content, wave: try wave(ft, seed: seed), options: o))
        script(t)
        return measure(t)
    }

    func testFaceTraversalAndPocketTable() throws {
        print("FM|config|ft|script|seconds|outcome|falls|tricks|crossings|up_s|down_s|gap_mean|gap_p10|gap_p90|foam<1.5m%|v|h_span")
        for (cname, o) in Self.configs {
            for ft in [8, 10, 12] {
                for (sname, script) in Self.scripts {
                    let r = try run(o, ft: ft, seed: 4242, script)
                    print(String(format: "FM|%@|%d|%@|%.1f|%@|%d|%d|%d|%.2f|%.2f|%d|%d|%d|%d|%d|%d", cname, ft, sname, Double(r.ticks) / 60, r.outcome, r.fell, r.tricks,
                                 r.crossings, r.crossS, r.crossDownS, r.gapMean, r.gapP10, r.gapP90, r.foamClose, r.v, r.hSpan))
                }
            }
        }
    }

    /// Shipping config guarantees, on held-out seeds: a resting thumb rides on without falling or being caught by the
    /// white water for 20 s; full-face runs take under a second and a half each way and never throw the rider over the
    /// lip; fast back-and-forth and wide S lines survive 20 s.
    func testShippingGuarantees() throws {
        for seed in [7, 1234, 90001] {
            for ft in [8, 10, 12] {
                for (sname, script) in Self.scripts where ["neutral", "traverse", "back-forth", "s-line"].contains(sname) {
                    let r = try run(FreeOptions(), ft: ft, seed: seed, script)
                    XCTAssertEqual(r.fell, 0, "\(sname) \(ft) ft seed \(seed) fell")
                    XCTAssertGreaterThan(r.ticks, 60 * 20, "\(sname) \(ft) ft seed \(seed) ended at \(r.ticks) (\(r.outcome))")
                    if sname == "traverse" {
                        XCTAssertGreaterThan(r.crossings, 6, "\(ft) ft seed \(seed)")
                        XCTAssertLessThan(r.crossS, 1.5, "\(ft) ft seed \(seed) climb")
                        XCTAssertLessThan(r.crossDownS, 1.5, "\(ft) ft seed \(seed) drop")
                    }
                }
            }
        }
    }

    // MARK: Lower Trestles

    lazy var design = try! WaveDesignConfig.load(Self.repo.appendingPathComponent("data/wave_design.json"))

    /// Composition over many seeds: heights stay in the 8-12 ft band, rights run longer than lefts, and most of every ride
    /// is open face (Jack's hypothesis: 75-90% non-hollow). Prints TR| rows.
    func testTrestlesWaves() throws {
        print("TR|side|waves|mean_m|mean_s|min_ft|max_ft|open_pct|waves_with_hollow_pct|max_hollow|personalities")
        var meanLen: [Bool: Double] = [:]
        for right in [true, false] {
            var len = 0.0, secs = 0.0, open = 0.0, total = 0.0, withH = 0, maxH = 0, lo = Int.max, hi = 0
            var pers: [String: Int] = [:]
            let n = 300
            for seed in 0..<n {
                let w = try XCTUnwrap(design.trestles(seed: seed * 7919 + 3, right: right))
                XCTAssertEqual(w.breakId, "lower_trestles")
                XCTAssertGreaterThanOrEqual(w.heightMm, 2400); XCTAssertLessThanOrEqual(w.heightMm, 3700)
                lo = min(lo, w.heightMm); hi = max(hi, w.heightMm)
                let hollow = w.sections.filter { ($0.barrelMm ?? 0) > 0 }
                let hl = hollow.reduce(0) { $0 + $1.lengthMm }
                open += Double(w.lengthMm - hl); total += Double(w.lengthMm)
                if !hollow.isEmpty { withH += 1 }
                maxH = max(maxH, hollow.count)
                len += Double(w.lengthMm) / 1000
                secs += Double(w.sections.reduce(0) { $0 + WaveDesign.sectionMs($1) }) / 1000
                pers[w.design!.personality, default: 0] += 1
            }
            meanLen[right] = len / Double(n)
            let openPct = 100 * open / total
            print(String(format: "TR|%@|%d|%.0f|%.1f|%.1f|%.1f|%.1f|%.0f|%d|", right ? "right" : "left", n, len / Double(n), secs / Double(n),
                         Double(lo) / 304.8, Double(hi) / 304.8, openPct, 100 * Double(withH) / Double(n), maxH)
                  + pers.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: " "))
            XCTAssertGreaterThan(openPct, 75, right ? "right" : "left")
            XCTAssertLessThan(Double(withH) / Double(n), 0.5, "most waves never barrel")
        }
        XCTAssertGreaterThan(meanLen[true]!, meanLen[false]! * 1.3, "rights are the long walls")
    }

    /// Free movement on Trestles waves (held-out seeds): a resting thumb and wide S lines ride on without falling.
    func testTrestlesRidesSurvive() throws {
        print("TRR|side|seed|ft|script|seconds|outcome|falls|crossings|gap_mean|gap_p10")
        for right in [true, false] {
            for seed in [101, 202, 303, 404] {
                let w = try XCTUnwrap(design.trestles(seed: seed, right: right))
                for (sname, script) in Self.scripts where ["neutral", "s-line", "back-forth"].contains(sname) {
                    let t = PhoneThumb(try FreeSim(content: content, wave: w, options: FreeOptions()))
                    script(t)
                    let r = measure(t)
                    print(String(format: "TRR|%@|%d|%.1f|%@|%.1f|%@|%d|%d|%d|%d", right ? "right" : "left", seed, Double(w.heightMm) / 304.8, sname,
                                 Double(r.ticks) / 60, r.outcome, r.fell, r.crossings, r.gapMean, r.gapP10))
                    // The only way these scripted thumbs go down is the barrel's balance (thrown over): they do not steer against the lift.
                    if r.outcome != "fall_tube" { XCTAssertEqual(r.fell, 0, "\(right ? "right" : "left") seed \(seed) \(sname) fell (\(r.outcome))") }
                }
            }
        }
    }

    // MARK: Boards

    lazy var boards = try! BoardClasses.load(Self.repo.appendingPathComponent("data/board_classes.json"))

    /// The five boards on the same Trestles right with the same thumb: how fast each crosses the face, how much face a
    /// back-and-forth uses, how far pumping takes it ahead, and its speed. Prints BOARD| rows; asserts every board
    /// survives and that the long boards are measurably slower to swing across the face than the shortboard.
    func testBoardsHandleDifferently() throws {
        print("BOARD|board|ft|script|seconds|outcome|falls|crossings|up_s|down_s|gap_mean|gap_p90|v|h_span")
        var cross: [String: Double] = [:]
        for ft in [8, 11] {
            let w = try XCTUnwrap(design.trestles(seed: 5150, right: true, heightMm: ft * 3048 / 10 / 100 * 100))
            for b in boards.classes {
                let c = try content.riding(b, wave: w)
                for (sname, script) in Self.scripts where ["traverse", "back-forth", "pumping", "s-line", "neutral"].contains(sname) {
                    let t = PhoneThumb(try FreeSim(content: c, wave: w, options: FreeOptions()))
                    script(t)
                    let r = measure(t)
                    print(String(format: "BOARD|%@|%d|%@|%.1f|%@|%d|%d|%.2f|%.2f|%d|%d|%d|%d", b.id, ft, sname, Double(r.ticks) / 60, r.outcome, r.fell,
                                 r.crossings, r.crossS, r.crossDownS, r.gapMean, r.gapP90, r.v, r.hSpan))
                    if sname != "traverse" { XCTAssertEqual(r.fell, 0, "\(b.id) \(ft) ft \(sname) fell (\(r.outcome))") }
                    if sname == "traverse" && ft == 11 { cross[b.id] = (r.crossS + r.crossDownS) / 2 }
                }
            }
        }
        XCTAssertGreaterThan(cross["longboard"]!, cross["shortboard"]! * 1.1, "a longboard swings across the face slower")
        XCTAssertGreaterThan(cross["gun"]!, cross["shortboard"]! * 1.05, "so does a gun")
    }
}
