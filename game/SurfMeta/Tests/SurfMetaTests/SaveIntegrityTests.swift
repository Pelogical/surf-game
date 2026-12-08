// Save integrity: the player's progress survives crashes, corrupt files, old saves and saves from newer builds.
// Owned by the QA / native-engineering workstream (WS06). Uses a temporary folder, never the real save.
import XCTest
import Foundation
@testable import SurfMeta

final class SaveIntegrityTests: XCTestCase {
    var rules: ProgressionRules!
    var dir: URL!
    var store: ProfileStore!

    override func setUpWithError() throws {
        rules = try ProgressionRules.load(ProfileTests.repo.appendingPathComponent("data/progression.json"))
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("save-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        store = ProfileStore(url: dir.appendingPathComponent("profile.json"))
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    private func player(coins: Int = 0) -> PlayerProfile {
        var n = 0
        var p = PlayerProfile.new(rules: rules, now: Date(timeIntervalSince1970: 0), seed: 42) { n += 1; return "item-\(n)" }
        p.coins = coins
        return p
    }

    func testNoSaveStartsANewPlayer() {
        let (p, source) = store.loadWithSource(rules: rules)
        XCTAssertEqual(source, .new)
        XCTAssertEqual(p.level, 1)
    }

    func testASavedProfileComesBackExactly() throws {
        var p = player(coins: 1234)
        _ = p.award(outcome: "completed", scoreMilli: 8_400, rules: rules)
        try store.save(p)
        let (back, source) = store.loadWithSource(rules: rules)
        XCTAssertEqual(source, .saved)
        XCTAssertEqual(try JSONEncoder.iso.encode(back), try JSONEncoder.iso.encode(p), "dates are kept to the second")
    }

    func testEverySaveKeepsThePreviousGoodSaveAsABackup() throws {
        try store.save(player(coins: 10))
        XCTAssertFalse(FileManager.default.fileExists(atPath: store.backupURL.path), "nothing to back up on the first save")
        try store.save(player(coins: 20))
        let backup = try JSONDecoder.iso.decode(PlayerProfile.self, from: Data(contentsOf: store.backupURL))
        XCTAssertEqual(backup.coins, 10)
    }

    func testACorruptSaveFallsBackToTheBackupAndIsKeptAside() throws {
        try store.save(player(coins: 10))
        try store.save(player(coins: 20))
        try Data("{\"version\": 1, \"level\": ".utf8).write(to: store.url)        // cut short mid-write
        let (p, source) = store.loadWithSource(rules: rules)
        XCTAssertEqual(source, .backup)
        XCTAssertEqual(p.coins, 10, "at most one ride is lost")
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.unreadableURL.path), "the broken file is never deleted")
        XCTAssertEqual(try store.load()?.coins, 10, "the backup is restored as the save")
    }

    func testACorruptSaveWithNoBackupStartsOverWithoutCrashing() throws {
        try Data([0xFF, 0x00, 0x13]).write(to: store.url)
        let (p, source) = store.loadWithSource(rules: rules)
        XCTAssertEqual(source, .new)
        XCTAssertEqual(p.level, 1)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.unreadableURL.path))
    }

    func testACorruptFileIsNeverCopiedOverTheBackup() throws {
        try store.save(player(coins: 10))
        try store.save(player(coins: 20))                                       // backup = 10
        try Data("garbage".utf8).write(to: store.url)
        try store.save(player(coins: 30))                                       // must not back up "garbage"
        let backup = try JSONDecoder.iso.decode(PlayerProfile.self, from: Data(contentsOf: store.backupURL))
        XCTAssertEqual(backup.coins, 10)
    }

    func testASaveFromANewerBuildIsNotUsedOrOverwritten() throws {
        var future = player(coins: 999)
        future.version = PlayerProfile.currentVersion + 1
        try JSONEncoder.iso.encode(future).write(to: store.url)
        XCTAssertThrowsError(try store.load())
        let (_, source) = store.loadWithSource(rules: rules)
        XCTAssertNotEqual(source, .saved)
        let kept = try JSONDecoder.iso.decode(PlayerProfile.self, from: Data(contentsOf: store.unreadableURL))
        XCTAssertEqual(kept.coins, 999, "the newer save is kept aside intact")
    }

    /// A save written before packs, loadouts, perfects, Career/Free Surf progress and the economy existed.
    func testASaveFromBeforeTheOptionalSectionsStillLoads() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.iso.encode(player(coins: 77))) as! [String: Any]
        for key in ["packs", "turnLoadout", "perfects", "progress", "economy"] { json.removeValue(forKey: key) }
        try JSONSerialization.data(withJSONObject: json).write(to: store.url)
        let (p, source) = store.loadWithSource(rules: rules)
        XCTAssertEqual(source, .saved)
        XCTAssertEqual(p.coins, 77)
        XCTAssertNil(p.progress)
        XCTAssertNil(p.economy)
        try store.save(p)                                                       // and it saves again cleanly
        XCTAssertEqual(try store.load(), p)
    }

    func testUnknownFieldsFromALaterSchemaAreIgnored() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder.iso.encode(player(coins: 5))) as! [String: Any]
        json["somethingNew"] = ["a": 1]
        try JSONSerialization.data(withJSONObject: json).write(to: store.url)
        XCTAssertEqual(try store.load()?.coins, 5)
    }

    func testAHundredSavesInARowStayReadable() throws {
        var p = player()
        for i in 0..<100 {
            _ = p.award(outcome: i % 7 == 0 ? "wipeout" : "completed", scoreMilli: 3_000 + i * 50, rules: rules)
            try store.save(p)
        }
        // Dates are saved to the second (ISO 8601), so compare what is on disk, not the in-memory sub-second dates.
        XCTAssertEqual(try JSONEncoder.iso.encode(XCTUnwrap(store.load())), try JSONEncoder.iso.encode(p))
        XCTAssertNotNil(try JSONDecoder.iso.decode(PlayerProfile.self, from: Data(contentsOf: store.backupURL)))
    }
}

private extension JSONDecoder {
    static var iso: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
private extension JSONEncoder {
    static var iso: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; e.outputFormatting = [.sortedKeys]; return e }
}
