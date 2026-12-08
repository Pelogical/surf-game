// Wave catching: the Swift port must reproduce the reference model's golden fixtures exactly
// (tests/fixtures/wave-catching/, recorded by tools/wave-catching/make-fixtures.mjs and make-generator-fixture.mjs).
import XCTest
import Foundation
@testable import SurfCore

final class WaveCatchTests: XCTestCase {
    static let repo = FixtureTests.repo
    lazy var cfg: WaveCatchConfig = try! WaveCatchConfig.load(Self.repo.appendingPathComponent("data/wave_catching.json"))

    func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: Self.repo.appendingPathComponent(path))
        return try JSONSerialization.jsonObject(with: data) as! [String: Any]
    }
    func dbl(_ v: Any?) -> Double { (v as? NSNumber)?.doubleValue ?? 0 }
    func int(_ v: Any?) -> Int? { v is NSNull || v == nil ? nil : (v as? NSNumber)?.intValue }

    func wave(_ d: [String: Any]) -> CatchWave {
        CatchWave(kind: WaveKind(rawValue: d["kind"] as! String)!, set: d["set"] as! Bool, ft: dbl(d["ft"]), steep: dbl(d["steep"]),
                  reach: dbl(d["reach"]), taper: dbl(d["taper"]), peel: dbl(d["peel"]), rideMs: int(d["rideMs"])!,
                  closeout: d["closeout"] as! Bool, power: dbl(d["power"]), hollow: dbl(d["hollow"]))
    }

    func testConfigDecodes() {
        XCTAssertEqual(cfg.tickHz, 60)
        XCTAssertEqual(cfg.session.free.streakMultPermille.first, 1000)
        XCTAssertNotNil(cfg.camera.A.posMm)
    }

    func testGoldenAttempts() throws {
        let dir = Self.repo.appendingPathComponent("tests/fixtures/wave-catching")
        let files = try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { $0.hasSuffix(".json") && $0 != "generator.json" }.sorted()
        XCTAssertEqual(files.count, 13)
        for f in files {
            let fx = try json("tests/fixtures/wave-catching/\(f)")
            XCTAssertEqual(int(fx["configVersion"]), cfg.version, f)
            let t = fx["timeline"] as! [String: Any]
            let tl = CatchTimeline(arriveMs: int(t["arriveMs"])!, taps: (t["taps"] as! [NSNumber]).map(\.intValue),
                                   holdMs: int(t["holdMs"]), popDelayMs: int(t["popDelayMs"]))
            let r = attemptCatch(cfg, wave: wave(fx["wave"] as! [String: Any]), timeline: tl, stoke: int(fx["stoke"])!)
            let e = fx["expect"] as! [String: Any]
            XCTAssertEqual(r.result.rawValue, e["result"] as? String, f)
            XCTAssertEqual(r.taps, int(e["taps"]), "\(f) taps")
            XCTAssertEqual(r.catchMs, int(e["catchMs"]), "\(f) catchMs")
            XCTAssertEqual(r.popMs, int(e["popMs"]), "\(f) popMs")
            XCTAssertEqual(r.ms, int(e["ms"]), "\(f) ms")
            if let late = e["late"] as? NSNumber { XCTAssertEqual(r.late ?? -1, late.doubleValue, accuracy: 1e-9, "\(f) late") }
            else { XCTAssertNil(r.late, f) }
        }
    }

    func testGeneratorMatchesReference() throws {
        let fx = try json("tests/fixtures/wave-catching/generator.json")
        for c in fx["cases"] as! [[String: Any]] {
            var rng = CatchRng(seed: int(c["seed"])!)
            let kind = WaveKind(rawValue: c["kind"] as! String)!
            for (i, wd) in (c["waves"] as! [[String: Any]]).enumerated() {
                let got = generateCatchWave(cfg, kind: kind, swellFt: dbl(c["swellFt"]), rng: &rng, set: c["set"] as! Bool)
                let want = wave(wd)
                let tag = "\(kind) seed \(c["seed"]!) set \(c["set"]!) #\(i)"
                XCTAssertEqual(got.ft, want.ft, tag); XCTAssertEqual(got.rideMs, want.rideMs, tag); XCTAssertEqual(got.closeout, want.closeout, tag)
                for (a, b) in [(got.steep, want.steep), (got.reach, want.reach), (got.taper, want.taper), (got.peel, want.peel),
                               (got.power, want.power), (got.hollow, want.hollow)] { XCTAssertEqual(a, b, accuracy: 1e-12, tag) }
            }
        }
    }

    func testNoPaddleNeverCatches() {
        var rng = CatchRng(seed: 5)
        for _ in 0..<50 {
            let w = generateCatchWave(cfg, kind: .point, swellFt: 6, rng: &rng)
            XCTAssertNotEqual(attemptCatch(cfg, wave: w, timeline: CatchTimeline(arriveMs: 1200, taps: [])).result, .popped)
        }
    }

    func testStokeHelps() {
        var rng = CatchRng(seed: 9)
        var ms0 = 0, ms10 = 0, n = 0
        for _ in 0..<100 {
            let w = generateCatchWave(cfg, kind: .point, swellFt: 6, rng: &rng)
            let tl = CatchTimeline.steady(cfg, arriveMs: 1200, tapHz: 4)
            let a = attemptCatch(cfg, wave: w, timeline: tl, stoke: 0), b = attemptCatch(cfg, wave: w, timeline: tl, stoke: 10)
            if a.result == .popped && b.result == .popped { ms0 += a.ms; ms10 += b.ms; n += 1 }
        }
        XCTAssertGreaterThan(n, 50)
        XCTAssertLessThan(ms10, ms0, "Stoke 10 stands up sooner than Stoke 0")
    }

    func testSwellStreamIsDeterministicAndOrdered() {
        var a = SwellStream(cfg: cfg, kind: .point, swellFt: 6, seed: 77), b = SwellStream(cfg: cfg, kind: .point, swellFt: 6, seed: 77)
        _ = a.next(after: 60_000); _ = b.next(after: 60_000)
        XCTAssertEqual(a.waves.map(\.wave), b.waves.map(\.wave))
        XCTAssertGreaterThan(a.waves.count, 15)
        XCTAssertTrue(a.waves.contains { $0.wave.set }, "sets arrive")
        for (p, q) in zip(a.waves, a.waves.dropFirst()) { XCTAssertGreaterThan(q.arriveMs, p.arriveMs) }
    }
}
