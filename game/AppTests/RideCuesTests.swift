import XCTest
import SurfCore
@testable import SurfExe

final class RideCuesTests: XCTestCase {
    func manifest(_ path: String) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: RecordedRides.repo.appendingPathComponent(path))) as! [String: Any]
    }

    /// Every id the ride can ask for exists in the production audio and haptics manifests.
    func testCueIdsExist() throws {
        let audio = try manifest("art/production/audio/audio.json")
        // sfx is a map keyed by id (older manifests: a list of {id: ...}).
        let sfx: Set<String>
        if let m = audio["sfx"] as? [String: Any] { sfx = Set(m.keys) }
        else { sfx = Set(((audio["sfx"] as? [[String: Any]]) ?? []).compactMap { $0["id"] as? String }) }
        XCTAssertTrue(RideCues.allSfx.isSubset(of: sfx), "\(RideCues.allSfx.subtracting(sfx))")
        let haptics = try manifest("art/production/haptics/haptics.json")
        let patterns: Set<String> = (haptics["patterns"] as? [String]).map(Set.init) ?? Set(((haptics["patterns"] as? [String: Any]) ?? [:]).keys)
        XCTAssertTrue(RideCues.allHaptics.isSubset(of: patterns), "\(RideCues.allHaptics.subtracting(patterns))")
    }

    func testTurnsGetHeavierWithTier() {
        XCTAssertEqual(RideCues.cues(for: FreeEvent(type: "trick_scored", tick: 1, name: "big hack", tier: 2), air: false).last, .haptic("turn_end_t2"))
        XCTAssertEqual(RideCues.cues(for: FreeEvent(type: "trick_scored", tick: 1, name: "air", tier: 1), air: true).last, .haptic("air_land_clean"))
        XCTAssertEqual(RideCues.cues(for: .caught, stroke: 0), [.haptic("wave_catch")])
    }
}
