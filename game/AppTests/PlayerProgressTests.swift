// The app's side of progression: rewards on the results screen, the surfer stats a ride starts with, and the title
// buttons. The numbers themselves are tested in game/SurfMeta.
import XCTest
import SpriteKit
import SurfMeta
@testable import SurfExe

final class PlayerProgressTests: XCTestCase {
    private func progress() throws -> PlayerProgress {
        let url = try XCTUnwrap(Bundle.main.url(forResource: "progression", withExtension: "json"), "data/progression.json is bundled")
        return PlayerProgress(rules: try ProgressionRules.load(url), store: nil)
    }

    func testANewPlayerRidesAtTheCurrentTuning() throws {
        let s = try XCTUnwrap(try progress().rideOptions.surfer)
        XCTAssertEqual([s.skill, s.speed, s.style], [5, 5, 5])
    }

    func testAFinishedRidePaysAndSaysSo() throws {
        let p = try progress()
        p.finish(RideResult(outcome: "completed", scoreMilli: 9_000, tricks: [], ticks: 1_800))
        let a = try XCTUnwrap(p.lastAward)
        XCTAssertGreaterThan(a.xp, 0)
        XCTAssertTrue(p.awardLine(a).hasPrefix("+\(a.xp) XP"))
        XCTAssertEqual(p.profile.rides, 1)
        XCTAssertTrue(p.levelLine.hasPrefix("LVL "))
    }

    func testSpentTokensReachTheNextRide() throws {
        let p = try progress()
        for _ in 0..<300 { p.finish(RideResult(outcome: "completed", scoreMilli: 20_000, tricks: [], ticks: 1_800)) }
        XCTAssertGreaterThan(p.profile.unspentTokens, 2)
        p.spendToken(on: "technique"); p.spendToken(on: "technique")
        XCTAssertEqual(p.rideOptions.surfer?.skill, p.rules.rankToSim[2])
    }

    func testTitleButtonsSitBetweenTheMiddleAndThePrompt() throws {
        let p = try progress()
        let menus = MenuScreens()
        let size = CGSize(width: 390, height: 844)
        menus.layout(size: size)
        var settings = Settings()
        settings.practice = true
        menus.show(.title, breakName: "NEWPORT", settings: settings, progress: p)
        XCTAssertNil(menus.hit(CGPoint(x: 195, y: 422)), "the middle of the screen starts the ride")
        XCTAssertNil(menus.hit(CGPoint(x: 195, y: 844 * 0.55)), "where the lineup UI test taps")
        var found: [MenuScreens.Button] = []
        for y in stride(from: 60.0, through: 420.0, by: 2) { if let b = menus.hit(CGPoint(x: 195, y: y)), found.last != b { found.append(b) } }
        XCTAssertEqual(found, [.surfer, .board, .spot, .practice, .wave, .stance], "bottom to top")

        menus.page = .surfer
        menus.show(.title, breakName: "NEWPORT", settings: settings, progress: p)
        found = []
        for y in stride(from: 60.0, through: 420.0, by: 2) { if let b = menus.hit(CGPoint(x: 195, y: y)), found.last != b { found.append(b) } }
        XCTAssertEqual(found, [.back, .reset, .stat(2), .stat(1), .stat(0)])
    }
}
