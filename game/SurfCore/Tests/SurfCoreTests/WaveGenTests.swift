// The Swift WaveRecord generator must reproduce tools/wavegen/wavegen.mjs seed for seed.
import XCTest
import Foundation
@testable import SurfCore

final class WaveGenTests: XCTestCase {
    static let repo = FixtureTests.repo

    func testPrngMatchesFixture() throws {
        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/prng.json"))) as! [String: Any]
        for c in fx["cases"] as! [[String: Any]] {
            var r = Prng(seed: UInt32(truncatingIfNeeded: (c["seed"] as! NSNumber).intValue))
            XCTAssertEqual((c["next"] as! [NSNumber]).map(\.uint32Value), (0..<8).map { _ in r.next() })
        }
    }

    func testGoldenWaves() throws {
        let content = try SurfContent(dataDir: Self.repo.appendingPathComponent("data"))
        let brk = try WaveGen.loadBreaks(Self.repo.appendingPathComponent("data/breaks.json")).first { $0.id == "newport" }!
        // The weighted pick walks typeWeights in section_types.json order; JavaScript walks the JSON key order.
        let raw = try String(contentsOf: Self.repo.appendingPathComponent("data/breaks.json"), encoding: .utf8)
        let keys = content.sectionTypes.map(\.id).filter { brk.generator.typeWeights[$0] != nil }
        let at = keys.map { raw.range(of: "\"\($0)\":")!.lowerBound }
        XCTAssertEqual(at, at.sorted(), "breaks.json typeWeights must list types in section_types.json order")

        let fx = try JSONSerialization.jsonObject(with: Data(contentsOf: Self.repo.appendingPathComponent("tests/fixtures/wavegen/cases.json"))) as! [String: Any]
        XCTAssertEqual(fx["generatorVersion"] as? String, WaveGen.version)
        let ticks = (fx["sweetGapTicks"] as! NSNumber).intValue
        for c in fx["cases"] as! [[String: Any]] {
            let seed = (c["seed"] as! NSNumber).intValue
            let h = (c["heightMm"] as? NSNumber)?.intValue
            let want = try JSONDecoder().decode(Wave.self, from: JSONSerialization.data(withJSONObject: c["wave"]!))
            let got = WaveGen.generate(breakId: "newport", gen: brk.generator, sectionTypes: content.sectionTypes, seed: seed,
                                       heightMm: h, sweetGapTicks: ticks)
            XCTAssertEqual(got.heightMm, want.heightMm, "seed \(seed)")
            XCTAssertEqual(got.lengthMm, want.lengthMm, "seed \(seed)")
            XCTAssertEqual(got.sections.count, want.sections.count, "seed \(seed)")
            for (a, b) in zip(got.sections, want.sections) {
                XCTAssertEqual([a.type], [b.type], "seed \(seed)")
                XCTAssertEqual([a.startMm, a.lengthMm, a.peelMmps, a.barrelMm ?? 0, a.sweetMm ?? 0],
                               [b.startMm, b.lengthMm, b.peelMmps, b.barrelMm ?? 0, b.sweetMm ?? 0], "seed \(seed) \(a.type)")
                XCTAssertEqual(a.pace, b.pace, "seed \(seed)")
            }
        }
    }
}
