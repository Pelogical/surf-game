// The Swift garment patterns reproduce WS05's patterns.mjs on its fixture grid (snapshot in
// tests/fixtures/ride/pattern_fixtures.json; the live file is art/cosmetics/pattern_fixtures.json).
import XCTest
@testable import SurfRide

final class PatternTests: XCTestCase {
    static let repo: URL = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return u
    }()

    func testFixtures() throws {
        var url = Self.repo.appendingPathComponent("art/cosmetics/pattern_fixtures.json")
        if !FileManager.default.fileExists(atPath: url.path) { url = Self.repo.appendingPathComponent("tests/fixtures/ride/pattern_fixtures.json") }
        let d = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        XCTAssertEqual(Set(d["absolute"] as! [String]), GarmentPattern.absolute)
        var bad = 0
        for c in d["cases"] as! [[String: Any]] {
            let id = c["id"] as! String, kind = c["kind"] as! String, ph = (c["phase"] as! NSNumber).doubleValue
            for (i, row) in (c["rows"] as! [String]).enumerated() {
                var got = ""
                for j in 0..<row.count {
                    let o = GarmentPattern.at(id, kind, Double(i) / 16, -1 + Double(j) / 8, phase: ph, x: j, y: i)
                    got += o.map { o in String(Array(o.paint == .base ? "012" : o.paint == .acc ? "abc" : "xyz")[o.tone]) } ?? "."
                }
                if got != row { bad += 1; if bad < 12 { XCTFail("\(id) \(kind) phase \(ph) row \(i): got \(got) want \(row)") } }
            }
        }
        XCTAssertEqual(bad, 0)
    }
}
