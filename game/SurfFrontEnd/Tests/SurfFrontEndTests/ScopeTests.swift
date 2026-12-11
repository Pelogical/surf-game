// Product scope 2026-12-11: the shipped scope file, its fallbacks, and the free-surf personal records.
import XCTest
@testable import SurfFrontEnd

final class ScopeTests: XCTestCase {
    static var repo: URL {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }     // Tests/SurfFrontEndTests/x.swift -> repo
        return url
    }

    func testTheShippedScopeIsFreeSurfAtLowerTrestles() throws {
        let data = try Data(contentsOf: Self.repo.appendingPathComponent("data/product_scope.json"))
        let s = ProductScope.load(data)
        XCTAssertEqual(s, .freeSurfBeta, "data/product_scope.json and ProductScope.freeSurfBeta agree")
        XCTAssertTrue(s.isFreeSurfOnly)
        XCTAssertFalse(s.showsProgression)
        XCTAssertTrue(s.allContentFree)
        XCTAssertEqual(s.playBreak, "lower_trestles")
        XCTAssertTrue(s.hiddenBreaks.contains("newport"), "Newport stays for regression tests, never offered to players")
        XCTAssertEqual(s.surferTabs, [.character, .quiver, .style], "SKILLS is hidden while attributes are paused")
    }

    func testAMissingOrBrokenFileMeansTheFullGame() {
        XCTAssertEqual(ProductScope.load(nil), .fullGame)
        XCTAssertEqual(ProductScope.load(Data("{".utf8)), .fullGame)
        XCTAssertEqual(ProductScope.fullGame.surferTabs, SurferTab.allCases)
        XCTAssertTrue(ProductScope.fullGame.showsProgression)
    }

    func testPlayNowFallsBackUntilThePlayBreakHasWaves() {
        let s = ProductScope.freeSurfBeta
        XCTAssertEqual(s.surfBreak(playable: ["newport"]), "newport", "no Trestles wave data yet: surf Newport under its own name")
        XCTAssertEqual(s.surfBreak(playable: ["newport", "lower_trestles"]), "lower_trestles")
    }

    private func ledger(_ scores: [Int], streaks: [Int]? = nil) -> SessionLedger {
        var l = SessionLedger()
        for (i, s) in scores.enumerated() {
            l.record(WaveReport(scoreMilli: s, xp: 0, coins: 0, streak: streaks?[i] ?? 1, outcome: .kickedOut))
        }
        return l
    }

    func testPersonalBestsAreKeptPerBreakAndFlaggedWhenBeaten() {
        var prefs = FrontEndPrefs()
        // First session: sets the records; only the best wave is called out.
        let first = ledger([4_000, 6_500], streaks: [1, 2])
        let before1 = prefs.recordSession(first, at: "lower_trestles")
        XCTAssertEqual(before1, PersonalBests())
        let lines1 = before1.lines(after: first)
        XCTAssertEqual(lines1.map(\.value), ["6.5", "\(Format.points(first.sessionScoreMilli))", "2", "2"])
        XCTAssertEqual(lines1.filter(\.isNew).map(\.label), ["BEST WAVE"])

        // A shorter session with a better wave: only BEST WAVE is new.
        let second = ledger([8_200])
        let before2 = prefs.recordSession(second, at: "lower_trestles")
        let lines2 = before2.lines(after: second)
        XCTAssertEqual(lines2.filter(\.isNew).map(\.label), ["BEST WAVE"])
        XCTAssertEqual(lines2.first?.value, "8.2")
        XCTAssertEqual(prefs.personalBests["lower_trestles"]?.mostWaves, 2, "records never go down")
        XCTAssertNil(prefs.personalBests["newport"], "records are per break")

        // An empty session changes nothing.
        let saved = prefs
        prefs.recordSession(SessionLedger(), at: "lower_trestles")
        XCTAssertEqual(prefs, saved)
    }

    func testRecordsSurviveSavingAndOlderPrefsStillLoad() throws {
        var prefs = FrontEndPrefs()
        prefs.recordSession(ledger([7_000]), at: "lower_trestles")
        let round = try JSONDecoder().decode(FrontEndPrefs.self, from: JSONEncoder().encode(prefs))
        XCTAssertEqual(round.personalBests, prefs.personalBests)
        let old = try JSONDecoder().decode(FrontEndPrefs.self, from: Data(#"{"breakId":"newport","music":4}"#.utf8))
        XCTAssertEqual(old.personalBests, [:])
        XCTAssertEqual(old.music, 4)
    }
}
